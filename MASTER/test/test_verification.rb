# frozen_string_literal: true

require_relative "helper"

class TestVerification < Minitest::Test
  include TestHelpers

  def test_optional_workflow_delegates_to_canonical_off_host_checks
    root = File.expand_path("../..", __dir__)
    workflow = YAML.safe_load_file(File.join(root, ".github/workflows/master.yml"))
    assert_equal ["workflow_dispatch"], workflow.fetch("on").keys
    assert_equal({ "contents" => "read" }, workflow.fetch("permissions"))
    job = workflow.fetch("jobs").fetch("verify")
    assert_equal "ubuntu-24.04", job.fetch("runs-on")
    steps = job.fetch("steps")
    assert_equal false, steps.first.fetch("with").fetch("persist-credentials")
    assert_match(/@[a-f0-9]{40}\z/, steps.first.fetch("uses"))
    commands = steps.filter_map { |step| step["run"] }.join("\n")
    assert_includes commands, '"rake", "verify"'
    assert_includes commands, '"node", "--test"'
    assert_includes commands, '"rake", "rails_lint"'

    # RAILS reports a measured tree, so it is gated; only the trees the check
    # still cannot measure stay advisory.
    gated = steps.find { |step| step["name"].to_s.start_with?("Constitutional gates, measured") }
    assert_includes gated.fetch("run"), "%w[MASTER RAILS OPENBSD]"
    assert_nil gated["continue-on-error"]
    advisory = steps.find { |step| step["name"].to_s.include?("advisory") }
    assert_equal true, advisory.fetch("continue-on-error")
    assert_includes advisory.fetch("run"), "%w[BIZ STUDIO]"
  end

  def test_mixed_product_scope_uses_each_owner_and_never_short_circuits
    Dir.mktmpdir do |dir|
      markers = %w[MASTER/Rakefile RAILS/test/run_all.rb RAILS/brgen/bin/rails
                   STUDIO/repligen/Rakefile BIZ/verify.rb
                   MASTER/tools/design_tokens.rb]
      markers.each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        directory != "MASTER"
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      refute verifier.run(%w[MASTER/a.rb RAILS/brgen/a.rb OPENBSD/a.conf STUDIO/a.rb BIZ/a.html])
      expected = [
        ["MASTER", %w[rake test]], [".", %w[ruby RAILS/test/run_all.rb]],
        ["STUDIO/repligen", %w[rake check test]],
        [".", %w[ruby BIZ/verify.rb]],
        [".", %w[ruby MASTER/tools/design_tokens.rb --check]], ["RAILS/brgen", %w[bin/rails test]]
      ]
      assert_equal expected.sort, calls.sort
    end
  end

  def test_verification_names_the_failures_a_run_inherited_and_introduced
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER", "Rakefile"), "")
      outputs = ["  1) Failure:\nTestA#test_one [a.rb:1]:\n",
                 "  1) Failure:\nTestA#test_one [a.rb:1]:\n\n  2) Failure:\nTestB#test_two [b.rb:2]:\n"]
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| outputs.first }
      tools.define_singleton_method(:run_verification) { |_argv, directory:| outputs.shift; true }
      lines = []
      log = Object.new
      log.define_singleton_method(:out) { |_kind, text| lines << text }

      Master::Verification.new(root: dir, tools: tools, log: log).run(%w[MASTER/a.rb])

      assert(lines.any? { |line| line.include?("1 inherited, 1 new") }, lines.inspect)
      assert(lines.any? { |line| line.include?("TestB#test_two") }, lines.inspect)
    end
  end

  def test_product_suite_cannot_certify_unowned_paths
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER/Rakefile"), "")
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |argv, directory:| calls << [directory, argv]; true }
      log = quiet_log
      verifier = Master::Verification.new(root: dir, tools: tools, log: log)
      refute verifier.run(%w[MASTER/a.rb orphan/a.rb])
      assert_equal [["MASTER", %w[rake test]]], calls
      assert_includes log.lines, "fix0: verify orphan/a.rb: no applicable test owner"

      FileUtils.mkdir_p(File.join(dir, "other"))
      File.write(File.join(dir, "other/Rakefile"), "")
      calls.clear
      assert verifier.run(%w[MASTER/a.rb other/a.rb])
      assert_equal [["MASTER", %w[rake test]], ["other", %w[rake test]]].sort, calls.sort
    end
  end

  def test_native_suite_cannot_certify_unowned_paths
    Dir.mktmpdir do |dir|
      zone = "OPENBSD/mirror/var/nsd/zones/master/example.org.zone"
      write_native_config_fixtures(dir, { zone: zone })
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |_, directory:| true }
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      assert verifier.run([zone])
      refute verifier.run([zone, "orphan/a.rb"])
    end
  end

  def test_standalone_projects_verify_nearest_owner_not_root
    Dir.mktmpdir do |dir|
      markers = %w[Rakefile alpha/Rakefile beta/bin/rails beta/Rakefile]
      markers.each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        directory != "alpha"
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      refute verifier.run(%w[alpha/lib/a.rb alpha/lib/b.rb beta/app/x.rb])
      assert_equal [["alpha", %w[rake test]], ["beta", %w[bin/rails test]]].sort, calls.sort
      calls.clear
      File.unlink(File.join(dir, "Rakefile"))
      refute verifier.run(%w[beta/app/x.rb orphan/file.rb])
      assert_equal [["beta", %w[bin/rails test]]], calls
    end
  end

  def test_standalone_owner_does_not_execute_arbitrary_hook
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "app", ".master"))
      File.write(File.join(dir, "app", ".master", "verify"), "#!/bin/sh\nexit 0\n")
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |*| flunk("arbitrary hook invoked") }
      refute Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(["app/a.rb"])
    end
  end

  def test_product_markers_exist_in_this_checkout
    root = File.expand_path("../..", __dir__)
    Master::Verification::PRODUCT.each do |owner, entries|
      entries.each do |directory, _argv, marker|
        path = directory == "." ? File.join(root, marker) : File.join(root, directory, marker)
        assert File.file?(path), "#{owner} product marker missing: #{path}"
      end
    end
  end

  def test_openbsd_source_without_a_product_suite_is_not_substituted
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "Rakefile"), "")
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |_argv, directory:| flunk("ran #{directory}") }
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      refute verifier.run(%w[OPENBSD/README.md])
    end
  end

  def test_mixed_scope_cannot_certify_unverified_openbsd_prose
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER/Rakefile"), "")
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |_, directory:| directory == "MASTER" }
      refute Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(%w[MASTER/a.rb OPENBSD/README.md])
    end
  end

  def test_openbsd_mirror_uses_native_checks_without_a_product_runner
    Dir.mktmpdir do |dir|
      zone = "OPENBSD/mirror/var/nsd/zones/master/example.org.zone"
      write_native_config_fixtures(dir, { zone: zone })
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        true
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      verifier.stub(:openbsd?, true) { assert verifier.run([zone]) }
      assert_equal [
        [".", %w[ruby MASTER/tools/openbsd/static_dns.rb --check]],
        [".", ["nsd-checkzone", "example.org", zone]]
      ], calls
    end
  end

  def test_dns_success_does_not_certify_unrelated_openbsd_files
    Dir.mktmpdir do |dir|
      zone = "OPENBSD/mirror/var/nsd/zones/master/example.org.zone"
      write_native_config_fixtures(dir, { zone: zone })
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        true
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      verifier.stub(:openbsd?, true) do
        refute verifier.run([zone, "OPENBSD/mirror/etc/rc.d/brgen"])
        assert calls.any? { |_, argv| argv.first == "nsd-checkzone" }
        calls.clear
        refute verifier.run([zone, "OPENBSD/README.md"])
        assert calls.any? { |_, argv| argv.first == "nsd-checkzone" }
        calls.clear
        refute verifier.run(["OPENBSD/mirror/etc/rc.d/brgen"])
        assert_equal [[".", %w[ruby MASTER/tools/openbsd/static_dns.rb --check]]], calls
      end
    end
  end

  def test_native_config_checks_are_runtime_owned_and_all_must_pass
    Dir.mktmpdir do |dir|
      paths = native_config_paths
      write_native_config_fixtures(dir, paths)
      calls = []
      verifier = native_config_verifier(dir, calls)
      assert_native_config_checks(dir, verifier, calls, paths)
    end
  end

  def native_config_paths
    {
      zone: "OPENBSD/mirror/var/nsd/zones/master/example.org.zone",
      nsd: "OPENBSD/mirror/var/nsd/etc/nsd.conf",
      pf: "OPENBSD/mirror/etc/pf.conf",
      acme: "OPENBSD/mirror/etc/acme-client.conf",
      rc: "OPENBSD/mirror/etc/rc.d/master"
    }
  end

  def write_native_config_fixtures(dir, paths)
    (["MASTER/tools/openbsd/static_dns.rb"] + paths.values).each do |path|
      full = File.join(dir, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, path == paths[:acme] ? acme_fixture : "")
    end
  end

  def acme_fixture
    "domain \"example.org\" {\n  domain key \"/etc/ssl/private/example.org.key\"\n}\ndomain \"other.org\" {\n}\n"
  end

  def native_config_verifier(dir, calls)
    tools = Object.new
    tools.define_singleton_method(:last_test_output) { |_| nil }
    tools.define_singleton_method(:run_verification) do |argv, directory:|
      calls << [directory, argv]
      argv.first != "nsd-checkzone"
    end
    Master::Verification.new(root: dir, tools: tools, log: quiet_log)
  end

  def assert_native_config_checks(dir, verifier, calls, paths)
    verifier.stub(:openbsd?, true) { refute verifier.run(paths.values) }
    assert_equal native_config_calls(paths).sort, calls.sort
    calls.clear
    verifier.stub(:openbsd?, false) { refute verifier.run([paths[:zone], paths[:pf]]) }
    assert calls.any? { |_, argv| argv.first == "nsd-checkzone" }
    refute calls.any? { |_, argv| argv.first == "pfctl" }
    calls.clear
    File.write(File.join(dir, paths[:acme]), "domain \"example.org\" {\n}\ndomain \"example.org\" {\n}\n")
    verifier.stub(:openbsd?, true) { refute verifier.run([paths[:acme]]) }
    refute calls.any? { |_, argv| argv.first == "acme-client" }
  end

  def native_config_calls(paths)
    [
      [".", %w[ruby MASTER/tools/openbsd/static_dns.rb --check]],
      [".", ["nsd-checkzone", "example.org", paths[:zone]]],
      [".", ["nsd-checkconf", paths[:nsd]]],
      [".", ["pfctl", "-n", "-f", paths[:pf]]],
      [".", ["acme-client", "-n", "-f", paths[:acme], "example.org"]],
      [".", ["acme-client", "-n", "-f", paths[:acme], "other.org"]],
      [".", ["ksh", "-n", paths[:rc]]]
    ]
  end

  def test_verification_refuses_production_before_running_any_command
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    tools = Object.new
    tools.define_singleton_method(:last_test_output) { |_| nil }
    tools.define_singleton_method(:run_verification) { |*| raise "production verification ran" }
    refute Master::Verification.new(root: "/nonexistent", tools: tools, log: quiet_log).run(["OPENBSD/mirror/etc/pf.conf"])
  ensure
    ENV["MASTER_PRODUCTION"] = old
  end

  def test_ui_changes_dispatch_affected_system_suites
    with_system_verifier do |verifier, calls|
      assert verifier.run(["RAILS/brgen/app/javascript/controllers/menu_controller.js"])
      build = ["RAILS/brgen", Master::Verification::RAILS_ASSET_BUILD]
      assert_operator calls.index(build), :<, calls.index(["RAILS/brgen", %w[bin/rails test]])
      assert_equal [["RAILS/brgen", %w[env RAILS_ENV=test RACK_ENV=test bin/rails test:system]]],
                   calls.select { |_, argv| argv.include?("test:system") }
      calls.clear
      assert verifier.run(["RAILS/__shared/frontend/menu_controller.js"])
      assert_equal %w[RAILS/amber RAILS/brgen], calls.select { |_, argv| argv.include?("test:system") }.map(&:first)
      calls.clear
      assert verifier.run(["RAILS/brgen/app/models/user.rb"])
      refute calls.any? { |_, argv| argv.include?("test:system") }
    end
  end

  def test_master_rails_routes_use_its_own_tests_without_dartsass
    Dir.mktmpdir do |dir|
      %w[RAILS/master/bin/rails RAILS/test/run_all.rb MASTER/tools/design_tokens.rb].each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:, **_options|
        calls << [directory, argv]
        true
      end
      assert Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(["RAILS/master/config/routes.rb"])
      assert_includes calls, ["RAILS/master", %w[bin/rails test]]
      refute calls.any? { |_, argv| argv.include?("dartsass:build") || argv.include?("test:system") }
    end
  end

  def test_system_tests_require_isolation
    with_system_verifier do |verifier, calls|
      ENV.delete("MASTER_BROWSER_ISOLATED")
      refute verifier.run(["RAILS/brgen/app/views/home/index.html.erb"])
      refute calls.any? { |_, argv| argv.include?("test:system") }
    end
  end

  def with_system_verifier
    Dir.mktmpdir do |dir|
      old = ENV["MASTER_BROWSER_ISOLATED"]
      markers = %w[RAILS/test/run_all.rb MASTER/tools/design_tokens.rb
                   RAILS/brgen/bin/rails RAILS/amber/bin/rails
                   RAILS/brgen/test/system/navigation_test.rb RAILS/amber/test/system/navigation_test.rb]
      markers.each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:, **_options|
        calls << [directory, argv]
        true
      end
      ENV["MASTER_BROWSER_ISOLATED"] = "1"
      yield Master::Verification.new(root: dir, tools: tools, log: quiet_log), calls
    ensure
      old ? ENV["MASTER_BROWSER_ISOLATED"] = old : ENV.delete("MASTER_BROWSER_ISOLATED")
    end
  end

  def test_missing_product_runner_cannot_borrow_master_tests
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER", "Rakefile"), "")
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |*| raise "wrong verification owner" }
      refute Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(["RAILS/a.rb"])
    end
  end

  def test_parallel_suites_overlap_and_keep_every_result
    Dir.mktmpdir do |dir|
      %w[MASTER/Rakefile other/Rakefile].each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "")
      end
      lock = Mutex.new
      state = { in_flight: 0, max: 0 }
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        lock.synchronize do
          state[:in_flight] += 1
          state[:max] = [state[:max], state[:in_flight]].max
        end
        sleep 0.05
        lock.synchronize { state[:in_flight] -= 1 }
        true
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      with_concurrency(2) do
        assert verifier.run(%w[MASTER/a.rb other/a.rb])
        assert_equal 0, state[:in_flight]
        assert_operator state[:max], :>, 1, "independent suites should overlap"
      end
    end
  end

  def test_failing_suite_does_not_stop_an_independent_suite
    Dir.mktmpdir do |dir|
      %w[MASTER/Rakefile other/Rakefile].each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "")
      end
      lock = Mutex.new
      state = { peers: 0, ran: [] }
      probe = method(:failing_suite_probe)
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        probe.call(lock, state, directory)
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      with_concurrency(2) do
        refute verifier.run(%w[MASTER/a.rb other/a.rb])
      end
      assert_equal %w[MASTER other], state[:ran].sort
      assert_operator state[:peers], :>, 0, "the failing suite must not stop its peers"
    end
  end

  # Hold the failing suite open until the independent one has started, so the
  # test proves both ran instead of one after the other gave up.
  def failing_suite_probe(lock, state, directory)
    lock.synchronize { state[:ran] << directory }
    if directory == "MASTER"
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
      sleep 0.005 while lock.synchronize { state[:peers].zero? } && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
      false
    else
      lock.synchronize { state[:peers] += 1 }
      sleep 0.05
      true
    end
  end

  def test_same_app_asset_build_precedes_its_own_test_in_the_parallel_pool
    Dir.mktmpdir do |dir|
      %w[RAILS/test/run_all.rb RAILS/brgen/bin/rails MASTER/tools/design_tokens.rb].each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "")
      end
      lock = Mutex.new
      events = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        lock.synchronize { events << [directory, argv, Thread.current.object_id] }
        sleep 0.01
        true
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      with_concurrency(4) { verifier.run(["RAILS/brgen/app/assets/stylesheets/theme.css"]) }
      build = events.index { |_, argv, _| argv == Master::Verification::RAILS_ASSET_BUILD }
      suite = events.index { |_, argv, _| argv == %w[bin/rails test] }
      refute_nil build
      refute_nil suite
      assert_operator build, :<, suite
      assert_equal events[build][2], events[suite][2], "one worker owns an app's build and its test"
    end
  end

  def with_concurrency(limit)
    old = ENV["MASTER_CONCURRENCY"]
    ENV["MASTER_CONCURRENCY"] = String(limit)
    yield
  ensure
    old ? ENV["MASTER_CONCURRENCY"] = old : ENV.delete("MASTER_CONCURRENCY")
  end

  def test_a_repair_inside_one_studio_tree_runs_only_that_trees_tests
    plan = lambda do |files|
      calls = []
      tools = Object.new
      tools.define_singleton_method(:last_test_output) { |_| nil }
      tools.define_singleton_method(:run_verification) { |argv, directory:| calls << [directory, argv]; true }
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, "STUDIO/repligen"))
        File.write(File.join(dir, "STUDIO/repligen/Rakefile"), "")
        assert Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(files)
      end
      calls
    end
    assert_equal [["STUDIO/repligen", %w[env STUDIO_TEST_SCOPE=dilla rake check test]]], plan.call(%w[STUDIO/dilla/dilla.rb])
    assert_equal [["STUDIO/repligen", %w[env STUDIO_TEST_SCOPE=photo/selfie rake check test]]],
                 plan.call(%w[STUDIO/photo/constitution.yml])
    assert_equal [["STUDIO/repligen", %w[rake check test]]], plan.call(%w[STUDIO/repligen/client.rb])
  end
end
