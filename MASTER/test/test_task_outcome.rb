# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/task_outcome"
require "tmpdir"
require "json"

class TestTaskOutcome < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @ledger = Master::Ledger.new(dir: @dir)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def record(tool:, target:, ok: true, exit: nil, output: nil, before: nil, after: nil)
    @ledger.record(tool: tool, target: target, ok: ok, exit: exit, output: output, before: before, after: after)
  end

  def test_empty_ledger_returns_unknown
    prediction, reason, confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "unknown", prediction
    assert_includes reason, "no prior receipts"
    assert_equal 0.0, confidence
  end

  def test_no_relevant_receipts_returns_unknown
    record(tool: "write", target: "RAILS/brgen/app/models/user.rb", ok: true)
    prediction, reason, confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "unknown", prediction
    assert_includes reason, "no prior receipts touch"
    assert_equal 0.0, confidence
  end

  def test_all_succeeds_is_likely
    5.times { |i| record(tool: "write", target: "MASTER/lib/foo.rb", ok: true) }
    prediction, reason, confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "likely", prediction
    assert_includes reason, "5/5 relevant receipts succeeded"
    assert confidence > 0.0
  end

  def test_all_fail_is_unlikely
    5.times { |i| record(tool: "write", target: "MASTER/lib/foo.rb", ok: false) }
    prediction, reason, confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "unlikely", prediction
    assert_includes reason, "0/5 relevant receipts succeeded"
  end

  def test_recent_interruptions_weight_more
    # 4 successes, 6 failures (interruption_ratio = 0.6 >= 0.5 -> unlikely)
    4.times { record(tool: "write", target: "MASTER/lib/foo.rb", ok: true) }
    6.times { record(tool: "provider_error", target: "MASTER/lib/foo.rb", ok: false, output: "timeout") }
    prediction, _reason, confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "unlikely", prediction
    assert confidence > 0.0
  end

  def test_summary_returns_dmesg_line
    record(tool: "write", target: "MASTER/lib/foo.rb", ok: true)
    summary = Master::TaskOutcome.summary(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_includes summary, "predict1: /fix MASTER/lib/foo.rb likely"
  end

  def test_mixed_outcome_is_unknown
    record(tool: "write", target: "MASTER/lib/foo.rb", ok: true)
    record(tool: "write", target: "MASTER/lib/foo.rb", ok: false)
    prediction, _reason, _confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "unknown", prediction
  end
end
