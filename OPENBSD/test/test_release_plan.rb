# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "../lib/release_plan"

class TestReleasePlan < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_unknown_target_is_refused
    skip "production" if Master::ProductionHost.detected?
    plan = Deploy::ReleasePlan.new(root: ROOT, io: StringIO.new)
    assert_raises(ArgumentError) { plan.run("../outside") }
  end

  def test_production_refusal_precedes_inventory_and_git
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    plan = Deploy::ReleasePlan.new(root: "/nonexistent", io: StringIO.new)
    error = assert_raises(ArgumentError) { plan.run("all") }
    assert_includes error.message, "production host"
  ensure
    ENV["MASTER_PRODUCTION"] = old
  end
end
