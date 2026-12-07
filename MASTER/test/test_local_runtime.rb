# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/local_runtime"
require "minitest/mock"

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

  def test_missing_executable_is_not_silently_installed_without_auto
    instance = runtime(ready: -> { false }, executable: ->(_) { nil }, install: -> { flunk })
    assert_raises(ArgumentError) { instance.send(:with_service, auto: false) { flunk } }
  end

  def test_existing_daemon_is_reused_without_installing_or_stopping_it
    instance = runtime(ready: -> { true }, executable: ->(_) { flunk }, install: -> { flunk })
    assert_equal :prepared, instance.send(:with_service, auto: true) { :prepared }
    assert_includes @io.string, "existing daemon"
  end

  def test_missing_runtime_auto_install_still_requires_executable
    attempts = 0
    instance = runtime(ready: -> { false }, executable: ->(_) { nil }, install: -> { attempts += 1 })
    assert_raises(ArgumentError) { instance.send(:with_service, auto: true) { flunk } }
    assert_equal 1, attempts
  end
end
