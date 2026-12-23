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

  # A bare /fix admits hundreds of files; naming each one twice buried the verdict.
  def test_a_wide_scope_is_counted_not_listed
    files = Array.new(300) { |index| "MASTER/lib/file#{index}.rb" }
    summary = Master::TaskOutcome.summary(files, ledger: @ledger, root: Dir.pwd)

    assert_equal "predict300: /fix 300 files unknown (no prior receipts to learn from, confidence 0%)", summary
    record(tool: "write", target: "RAILS/other.rb")
    assert_includes Master::TaskOutcome.summary(files, ledger: @ledger, root: Dir.pwd), "no prior receipts touch 300 files"
  end

  def test_mixed_outcome_is_unknown
    record(tool: "write", target: "MASTER/lib/foo.rb", ok: true)
    record(tool: "write", target: "MASTER/lib/foo.rb", ok: false)
    prediction, _reason, _confidence = Master::TaskOutcome.predict(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal "unknown", prediction
  end

  def test_score_is_prequential_with_hashed_identities
    3.times { record(tool: "write", target: "MASTER/lib/foo.rb", ok: true) }
    record(tool: "write", target: "MASTER/lib/foo.rb", ok: false)
    result = Master::TaskOutcome.score(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal 4, result[:n]
    assert_operator result[:score], :>=, 0.0
    assert_operator result[:score], :<=, 1.0
    assert_equal 4, result[:rows].size
    result[:rows].each do |row|
      assert_match(/\A[0-9a-f]{64}\z/, row[:receipt])
      assert_includes %w[likely unlikely unknown], row[:predicted]
      assert_includes %w[likely unlikely], row[:actual]
      assert_equal(row[:predicted] == row[:actual], row[:correct])
    end
    # The first receipt has no priors, so it is scored unknown.
    assert_equal "unknown", result[:rows].first[:predicted]
  end

  def test_score_baseline_is_constant_majority
    2.times { record(tool: "write", target: "MASTER/lib/foo.rb", ok: true) }
    2.times { record(tool: "write", target: "MASTER/lib/foo.rb", ok: false) }
    result = Master::TaskOutcome.score(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_operator result[:baseline], :>=, 0.0
    assert_operator result[:baseline], :<=, 1.0
    assert_equal result[:n], result[:rows].size
  end

  def test_score_empty_ledger_returns_zeros
    result = Master::TaskOutcome.score(["MASTER/lib/foo.rb"], ledger: @ledger, root: Dir.pwd)
    assert_equal 0, result[:n]
    assert_equal 0.0, result[:score]
    assert_empty result[:rows]
  end
end
