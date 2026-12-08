# frozen_string_literal: true

require_relative "helper"

class TestVerification < Minitest::Test
  include TestHelpers

  def test_mixed_product_scope_uses_each_owner_and_never_short_circuits
    Dir.mktmpdir do |dir|
      markers = %w[MASTER/Rakefile RAILS/test/run_all.rb RAILS/brgen/bin/rails
                   STUDIO/repligen/Rakefile MASTER/tools/biz_verify.rb
                   MASTER/tools/design_tokens.rb]
      markers.each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        directory != "MASTER"
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      refute verifier.run(%w[MASTER/a.rb RAILS/brgen/a.rb OPENBSD/a.conf STUDIO/a.rb BIZ/a.html])
      assert_equal [
        ["MASTER", %w[rake test]], [".", %w[ruby RAILS/test/run_all.rb]],
        ["STUDIO/repligen", %w[rake check test]],
        [".", %w[ruby MASTER/tools/biz_verify.rb]],
        [".", %w[ruby MASTER/tools/design_tokens.rb --check]], ["RAILS/brgen", %w[bin/rails test]]
      ], calls
    end
  end

  def test_native_config_checks_are_runtime_owned_and_all_must_pass
    Dir.mktmpdir do |dir|
      zone = "OPENBSD/mirror/var/nsd/zones/master/example.org.zone"
      nsd = "OPENBSD/mirror/var/nsd/etc/nsd.conf"
      pf = "OPENBSD/mirror/etc/pf.conf"
      acme = "OPENBSD/mirror/etc/acme-client.conf"
      markers = ["MASTER/tools/openbsd_dns.rb", zone, nsd, pf, acme]
      markers.each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, path == acme ? "domain \"example.org\" {\n  domain key \"/etc/ssl/private/example.org.key\"\n}\ndomain \"other.org\" {\n}\n" : "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        argv.first != "nsd-checkzone"
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      verifier.stub(:openbsd?, true) do
        refute verifier.run([zone, nsd, pf, acme])
      end
      assert_equal [
        [".", %w[ruby MASTER/tools/openbsd_dns.rb --check]],
        [".", ["nsd-checkzone", "example.org", zone]],
        [".", ["nsd-checkconf", nsd]],
        [".", ["pfctl", "-n", "-f", pf]],
        [".", ["acme-client", "-n", "-f", acme, "example.org"]],
        [".", ["acme-client", "-n", "-f", acme, "other.org"]]
      ], calls
      calls.clear
      verifier.stub(:openbsd?, false) do
        refute verifier.run([zone, pf])
      end
      assert calls.any? { |_, argv| argv.first == "nsd-checkzone" }
      refute calls.any? { |_, argv| argv.first == "pfctl" }
      calls.clear
      File.write(File.join(dir, acme), "domain \"example.org\" {\n}\ndomain \"example.org\" {\n}\n")
      verifier.stub(:openbsd?, true) { refute verifier.run([acme]) }
      refute calls.any? { |_, argv| argv.first == "acme-client" }
    end
  end

  def test_verification_refuses_production_before_running_any_command
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    tools = Object.new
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

  def test_openbsd_mirror_scope_verifies_without_a_product_runner
    Dir.mktmpdir do |dir|
      zone = "OPENBSD/mirror/var/nsd/zones/master/example.org.zone"
      dns = "MASTER/tools/openbsd_dns.rb"
      [zone, dns].each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, path == zone ? "@ IN SOA ns.example.org. host.example.org. 1 2 3 4 5 6\n" : "")
      end
      calls = []
      tools = Object.new
      tools.define_singleton_method(:run_verification) do |argv, directory:|
        calls << [directory, argv]
        true
      end
      verifier = Master::Verification.new(root: dir, tools: tools, log: quiet_log)
      verifier.stub(:openbsd?, true) do
        assert verifier.run([zone])
      end
      assert_equal [[".", %w[ruby MASTER/tools/openbsd_dns.rb --check]],
                    [".", ["nsd-checkzone", "example.org", zone]]], calls
    end
  end

  def test_openbsd_scope_without_a_verifiable_file_runs_nothing
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "OPENBSD"))
      File.write(File.join(dir, "OPENBSD", "README.md"), "")
      tools = Object.new
      tools.define_singleton_method(:run_verification) { |*| raise "no runner exists for prose" }
      refute Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(["OPENBSD/README.md"])
    end
  end

  def test_missing_product_runner_cannot_borrow_master_tests
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER", "Rakefile"), "")
      tools = Object.new
      tools.define_singleton_method(:run_verification) { |*| raise "wrong verification owner" }
      refute Master::Verification.new(root: dir, tools: tools, log: quiet_log).run(["RAILS/a.rb"])
    end
  end
end
