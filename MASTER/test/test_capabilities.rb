# frozen_string_literal: true

require_relative "helper"

# The host probe behind every named skip, and the contract that lets
# verification accept a declared skip while still rejecting a bare one.
class TestCapabilities < Minitest::Test
  include TestHelpers

  def setup
    Master::Capabilities.reset!
    @skips = Master::Capabilities.skips.dup
  end

  def teardown
    Master::Capabilities.restore_skips(@skips)
    Master::Capabilities.reset!
  end

  def test_the_probe_names_what_it_can_observe_and_refuses_the_rest
    assert_equal %w[case_sensitive_fs ksh unprivileged_user vips zsh], Master::Capabilities.names.sort
    assert_raises(ArgumentError) { Master::Capabilities.available?("curses") }
  end

  def test_each_probe_runs_once_per_process
    calls = []
    Master::Sandbox.stub(:executable?, ->(name) { calls << name; true }) do
      assert Master::Capabilities.available?("zsh")
      assert Master::Capabilities.available?("zsh")
    end
    assert_equal ["zsh"], calls
  end

  def test_missing_reports_only_absent_capabilities
    Master::Sandbox.stub(:executable?, ->(name) { name == "zsh" }) do
      assert_equal ["ksh"], Master::Capabilities.missing(%w[zsh ksh])
    end
  end

  def test_an_absent_capability_skips_by_name_and_reaches_the_receipt
    Master::Capabilities.stub(:available?, false) do
      error = assert_raises(Minitest::Skip) { requires("vips") }
      assert_match(/\Acapability: vips unavailable\z/, error.message)
    end
    assert_equal @skips.fetch("vips", 0) + 1, Master::Capabilities.skips.fetch("vips")
    line = Master::Capabilities.skip_line
    assert_equal Master::Capabilities.skips.values.sum, line.split.fetch(1).to_i
    assert_equal "vips", line.split.fetch(2).split(",").last
  end

  def test_a_present_capability_does_not_skip
    Master::Capabilities.stub(:available?, true) do
      requires("vips")
    end
    assert_equal @skips.fetch("vips", 0), Master::Capabilities.skips.fetch("vips", 0)
  end

  def test_declared_skips_satisfy_core_verification_and_bare_skips_do_not
    partial = "10 runs, 42 assertions, 0 failures, 0 errors, 2 skips\n"
    declared = "#{partial}capability-skips: 2 vips,zsh\n"
    undercounted = "#{partial}capability-skips: 1 vips\n"
    refute Master::Tools.completed_tests?(partial, allow_skips: false)
    assert Master::Tools.completed_tests?(declared, allow_skips: false)
    refute Master::Tools.completed_tests?(undercounted, allow_skips: false)
  end
end
