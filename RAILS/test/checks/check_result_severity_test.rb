# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../OPENBSD/lib/check_result"

class CheckResultSeverityTest < Minitest::Test
  def test_hard_fail_blocks
    r = Deploy::CheckResult.new
    r.fail("boom", severity: :hard)
    refute r.ok?
    assert_equal ["boom"], r.failures
  end

  def test_soft_fail_is_warning_by_default
    r = Deploy::CheckResult.new
    r.fail("taste", severity: :soft)
    assert r.ok?
    assert_includes r.soft_failures, "taste"
    assert r.warnings.any? { |w| w.include?("[soft]") && w.include?("taste") }
  end

  # Absent and empty are different environment states, so the restore deletes a
  # variable this test created rather than leaving "" behind for the next file.
  def test_strict_soft_promotes
    previous = ENV["CHECK_STRICT_SOFT"]
    ENV["CHECK_STRICT_SOFT"] = "1"
    r = Deploy::CheckResult.new
    r.fail("taste", severity: :soft)
    refute r.ok?
    assert r.failures.any? { |f| f.include?("taste") }
  ensure
    previous ? ENV["CHECK_STRICT_SOFT"] = previous : ENV.delete("CHECK_STRICT_SOFT")
  end

  def test_merge_preserves_soft
    a = Deploy::CheckResult.new
    b = Deploy::CheckResult.new
    b.fail("soft-one", severity: :soft)
    b.fail("hard-one", severity: :hard)
    a.merge!(b)
    assert_includes a.soft_failures, "soft-one"
    assert_includes a.failures, "hard-one"
  end
end
