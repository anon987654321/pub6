# frozen_string_literal: true

require_relative "helper"

class TestVerification < Minitest::Test
  include TestHelpers

  def test_mixed_product_scope_uses_each_owner_and_never_short_circuits
    Dir.mktmpdir do |dir|
      markers = %w[MASTER/Rakefile RAILS/test/run_all.rb RAILS/brgen/bin/rails
                   OPENBSD/test/run_all.rb STUDIO/replicate/Rakefile BIZ/tools/bp_verify.rb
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
        [".", %w[ruby OPENBSD/test/run_all.rb]], ["STUDIO/replicate", %w[rake check test]],
        [".", %w[ruby BIZ/tools/bp_verify.rb]],
        [".", %w[ruby MASTER/tools/design_tokens.rb --check]], ["RAILS/brgen", %w[bin/rails test]]
      ], calls
    end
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
