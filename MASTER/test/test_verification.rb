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
