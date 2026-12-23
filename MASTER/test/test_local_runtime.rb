# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/local_runtime"

class TestLocalRuntime < Minitest::Test
  GIB = Master::LocalRuntime::GIB

  def setup
    @io = StringIO.new
  end

  def runtime(ram: 8 * GIB, disk: 30 * GIB, env: {}, **options)
    Master::LocalRuntime.new(env: env, io: @io, memory: -> { ram },
      disk: -> { disk }, **options)
  end

  def test_8_gib_profile_uses_three_distinct_vision_capable_model_names
    Master::Provider.stub(:installed_local_models, []) do
      assert_equal "PASS", runtime.plan.status
    end
    assert_includes @io.string, "MASTER_MODEL=ollama:qwen3.5:2b"
    assert_includes @io.string, "MASTER_VISION_MODEL=ollama:qwen3-vl:2b"
    assert_includes @io.string, "MASTER_COUNCIL_MODELS=ollama:qwen3.5:2b,ollama:qwen3-vl:2b,ollama:gemma3:4b"
    assert_includes @io.string, "context fit unproved"
  end

  def test_interactive_lead_only_reuses_installed_weights_without_a_council
    Master::Provider.stub(:installed_local_models, %w[already:latest qwen3.5:2b]) do
      config = runtime(disk: 0).send(:automatic_configuration, lead_only: true)
      assert_equal({ "MASTER_MODEL" => "ollama:qwen3.5:2b" }, config)
    end
    Master::Provider.stub(:installed_local_models, %w[already:latest other:2b]) do
      assert_equal({ "MASTER_MODEL" => "ollama:already:latest" },
                   runtime(disk: 0).send(:automatic_configuration, lead_only: true))
    end
    Master::Provider.stub(:installed_local_models, []) do
      assert_equal({ "MASTER_MODEL" => "ollama:qwen3.5:2b" },
                   runtime(disk: 6 * GIB).send(:automatic_configuration, lead_only: true))
      assert_raises(ArgumentError) { runtime(disk: GIB).send(:automatic_configuration, lead_only: true) }
    end
  end

  def test_repair_capacity_recovery_prefers_installed_then_smaller_model
    Master::Provider.stub(:installed_local_models, %w[qwen3.5:2b]) do
      config = runtime(disk: 0).send(:automatic_configuration, allow_partial: true)
      assert_equal({ "MASTER_MODEL" => "ollama:qwen3.5:2b" }, config)
    end
    Master::Provider.stub(:installed_local_models, []) do
      config = runtime(disk: 4 * GIB).send(:automatic_configuration, allow_partial: true)
      assert_equal({ "MASTER_MODEL" => "ollama:qwen3-vl:2b" }, config)
      config = runtime(disk: 3.5 * GIB).send(:automatic_configuration, allow_partial: true)
      assert_equal({ "MASTER_MODEL" => "ollama:qwen3.5:0.8b" }, config)
      assert_raises(ArgumentError) { runtime(disk: GIB).send(:automatic_configuration, allow_partial: true) }
      assert_raises(ArgumentError) { runtime(disk: nil).send(:automatic_configuration, allow_partial: true) }
    end
  end

  def test_small_host_does_not_simulate_a_council
    Master::Provider.stub(:installed_local_models, []) do
      assert_equal "PASS", runtime(ram: 4 * GIB).plan.status
      assert_includes @io.string, "MASTER_MODEL=ollama:qwen3.5:0.8b"
      refute_includes @io.string, "MASTER_COUNCIL_MODELS"
      assert_equal "INCONCLUSIVE", runtime(ram: 2 * GIB).plan.status
    end
  end

  def test_disk_headroom_and_installed_reuse
    Master::Provider.stub(:installed_local_models, []) do
      assert_equal "INCONCLUSIVE", runtime(disk: GIB).plan.status
    end
    Master::Provider.stub(:installed_local_models, Master::LocalRuntime::PROFILE.keys) do
      assert_equal "PASS", runtime(disk: GIB).plan.status
    end
  end

  def test_production_never_probes_or_provisions
    no = -> { flunk "unexpected host probe" }
    instance = Master::LocalRuntime.new(env: { "MASTER_PRODUCTION" => "1" },
      memory: no, disk: no, ready: no, io: @io)
    assert_equal "REFUSED", instance.plan.status
    assert_equal "REFUSED", instance.prepare(auto: true) { flunk }.status
  end

  def test_explicit_preparation_does_not_choose_weights
    result = runtime(ready: -> { flunk "daemon must not be contacted" }).prepare(auto: false) { flunk }
    assert_equal "REFUSED", result.status
  end

  def test_repair_consumer_errors_propagate_after_preparation
    env = { "MASTER_MODEL" => "ollama:qwen3.5:2b" }
    instance = runtime(env: env, ready: -> { true })
    prepared = Master::Result.new(status: "PASS", reason: "fixture prepared", reply: "")
    models = Object.new
    def models.configured_names = ["qwen3.5:2b"]
    models.define_singleton_method(:prepare) { prepared }
    Process.stub(:euid, 1000) do
      Master::LocalModels.stub(:new, models) do
        assert_raises(Interrupt) do
          instance.prepare(auto: true, propagate_consumer_errors: true) { raise Interrupt }
        end
        assert_raises(IOError) do
          instance.prepare(auto: true, propagate_consumer_errors: true) { raise IOError }
        end
        assert_equal "INCONCLUSIVE", instance.prepare(auto: true) { raise IOError }.status
      end
    end
  end

  def test_automatic_repair_recovers_installed_lead_after_optional_pull_failure
    instance = runtime(ready: -> { true })
    configs = []
    constructor = pull_failure_models_stub(configs)
    Process.stub(:euid, 1000) do
      Master::Provider.stub(:installed_local_models, %w[qwen3.5:2b]) do
        Master::LocalModels.stub(:new, constructor) do
          outcome = instance.prepare(auto: true, allow_partial: true) do |configured, prepared|
            assert_equal "ollama:qwen3.5:2b", configured.fetch("MASTER_MODEL")
            refute configured.key?("MASTER_COUNCIL_MODELS")
            refute configured.key?("MASTER_VISION_MODEL")
            prepared
          end
          assert_equal "PASS", outcome.status
          assert_equal 2, configs.size
        end
      end
    end
  end

  def pull_failure_models_stub(configs)
    lambda do |env:, io:|
      configs << env.dup
      models = Object.new
      models.define_singleton_method(:prepare) do
        if env.key?("MASTER_COUNCIL_MODELS")
          Master::Result.new(status: "INCONCLUSIVE", reason: "optional pull failed", reply: "")
        else
          Master::Result.new(status: "PASS", reason: "installed lead", reply: "")
        end
      end
      models
    end
  end

  def test_automatic_repair_does_not_recover_after_interrupt_or_refusal
    %w[INCONCLUSIVE REFUSED].each do |status|
      instance = runtime(ready: -> { true })
      calls = 0
      constructor = lambda do |env:, io:|
        calls += 1
        models = Object.new
        models.define_singleton_method(:prepare) do
          Master::Result.new(status: status, reason: "model preparation interrupted", reply: "")
        end
        models
      end
      Process.stub(:euid, 1000) do
        Master::Provider.stub(:installed_local_models, %w[qwen3.5:2b]) do
          Master::LocalModels.stub(:new, constructor) do
            assert_equal status, instance.prepare(auto: true, allow_partial: true) { flunk }.status
          end
        end
      end
      assert_equal 1, calls
    end
  end

  def test_missing_executable_is_not_silently_installed_without_auto
    instance = runtime(ready: -> { false }, executable: ->(_) { nil }, install: -> { flunk })
    assert_raises(ArgumentError) { instance.send(:with_service, auto: false) { flunk } }
  end

  def test_existing_daemon_is_reused_without_installing_or_stopping_it
    instance = runtime(ready: -> { true }, executable: ->(_) { flunk }, install: -> { flunk })
    assert_equal :prepared, instance.send(:with_service, auto: true) { :prepared }
    assert_includes @io.string, "existing daemon"
  end

  def test_supervised_daemon_receives_local_only_configuration_and_stops
    # A real child process, with a fixture daemon instead of Ollama weights.
    Dir.mktmpdir("master-daemon-fixture-") do |dir|
      marker = File.join(dir, "ready")
      executable = File.join(dir, "ollama")
      write_daemon_fixture(executable, marker)
      instance = runtime(ready: -> { File.file?(marker) }, executable: ->(_) { executable })
      pid = nil
      # The fixture does not bind a port; don't depend on the user's daemon.
      result = TCPServer.stub(:open, ->(*) { nil }) do
        instance.send(:with_service, auto: false) do
          observed = JSON.parse(File.read(marker))
          pid = observed.fetch("pid")
          assert_equal "127.0.0.1:11434", observed.fetch("host")
          assert_equal "1", observed.fetch("cloud")
          assert_equal "1", observed.fetch("parallel")
          assert_equal "1", observed.fetch("loaded")
          assert_equal 1, Process.kill(0, pid)
          :prepared
        end
      end
      assert_equal :prepared, result
      assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
    end
  end

  def test_a_daemon_that_died_is_restarted_once_and_released
    Dir.mktmpdir("master-daemon-fixture-") do |dir|
      marker = File.join(dir, "ready")
      executable = File.join(dir, "ollama")
      write_daemon_fixture(executable, marker)
      instance = runtime(ready: -> { File.size?(marker) ? true : false }, executable: ->(_) { executable })
      assert instance.revive
      pid = JSON.parse(File.read(marker)).fetch("pid")
      refute instance.revive, "a live server is not restarted"
      instance.release
      assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
    end
    refute runtime(ready: -> { false }, executable: ->(_) {}).revive, "nothing is installed to restart a server"
  end

  def write_daemon_fixture(executable, marker)
    File.write(executable, <<~RUBY)
      #!#{RbConfig.ruby}
      require "json"
      File.write(#{marker.inspect}, JSON.generate({
        host: ENV["OLLAMA_HOST"], cloud: ENV["OLLAMA_NO_CLOUD"],
        parallel: ENV["OLLAMA_NUM_PARALLEL"], loaded: ENV["OLLAMA_MAX_LOADED_MODELS"],
        pid: Process.pid
      }))
      trap("TERM") { exit }
      sleep
    RUBY
    File.chmod(0o700, executable)
  end

  def test_stalled_installer_returns_with_diagnostics
    Dir.mktmpdir do |dir|
      brew = File.join(dir, "brew")
      File.write(brew, "#!#{RbConfig.ruby}\nSTDOUT.sync = true\nputs 'install started'\nsleep 60\n")
      File.chmod(0o700, brew)
      instance = runtime(env: { "MASTER_INSTALL_TIMEOUT" => "1" }, executable: ->(_) { brew })
      error = assert_raises(ArgumentError) { instance.send(:install_runtime) }
      assert_includes error.message, "timed out after 1s"
      assert_includes @io.string, "install started"
    end
  end

  def test_repair_installer_uses_guardian_and_retains_diagnostics
    Dir.mktmpdir do |dir|
      File.open(File.join(dir, "lease"), File::RDWR | File::CREAT, 0o600) do |lease|
        lease.flock(File::LOCK_EX)
        instance = runtime(env: { "MASTER_INSTALL_TIMEOUT" => "1" },
                           executable: ->(_) { "/fixture/brew" }, lease: lease)
        guarded = lambda do |argv, cwd:, timeout:, lease:, &output|
          assert_equal ["/fixture/brew", "install", "ollama"], argv
          assert_equal Dir.pwd, cwd
          assert_equal 1, timeout
          assert_equal File.join(dir, "lease"), lease.path
          output.call("install started\n")
          ["install started\n", 124]
        end
        Master::ProcessRunner.stub(:capture, ->(*) { flunk "repair installer escaped guardian" }) do
          Master::ProcessRunner.stub(:guarded_capture, guarded) do
            error = assert_raises(ArgumentError) { instance.send(:install_runtime) }
            assert_includes error.message, "timed out after 1s"
            assert_includes @io.string, "install started"
          end
        end
      end
    end
  end

  def test_missing_runtime_auto_install_still_requires_executable
    attempts = 0
    instance = runtime(ready: -> { false }, executable: ->(_) { nil }, install: -> { attempts += 1 })
    assert_raises(ArgumentError) { instance.send(:with_service, auto: true) { flunk } }
    assert_equal 1, attempts
  end
end
