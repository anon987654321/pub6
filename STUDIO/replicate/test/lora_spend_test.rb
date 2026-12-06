# frozen_string_literal: true

require_relative "minitest_helper"
require "bigdecimal"
require "fileutils"
require "json"
require "tmpdir"

begin
  require_relative "../../lora/spend"
rescue LoadError => error
  warn "skipping spend envelope tests: #{error.message}"
  return
end

# Spend visibility is a ratchet only if the envelope logic is pinned: warning
# at 80%, EXCEEDED past the envelope, and an honest NOT_CONFIGURED while the
# operator has not chosen a number.
class TestStudioLoraSpend < Minitest::Test
  Spend = Studio::Lora::Spend

  def rows(*costs)
    costs.map { |cost| { "month" => "2026-11", "cost_usd" => cost } }
  end

  def test_unconfigured_envelope_reports_not_configured_but_still_sums
    summary = Spend.summarize(rows(BigDecimal("1.5"), BigDecimal("2.5")), month: "2026-11", envelope: nil)
    assert_equal "NOT_CONFIGURED", summary.fetch("state")
    assert_equal "4.0", summary.fetch("total_usd")
    assert_equal 2, summary.fetch("priced_receipts")
  end

  def test_within_envelope_below_the_warning_line
    summary = Spend.summarize(rows(BigDecimal("7.9")), month: "2026-11", envelope: BigDecimal("10"))
    assert_equal "WITHIN_ENVELOPE", summary.fetch("state")
  end

  def test_warning_at_eighty_percent
    summary = Spend.summarize(rows(BigDecimal("8.0")), month: "2026-11", envelope: BigDecimal("10"))
    assert_equal "WARNING", summary.fetch("state")
  end

  def test_exceeded_past_the_envelope
    summary = Spend.summarize(rows(BigDecimal("10.01")), month: "2026-11", envelope: BigDecimal("10"))
    assert_equal "EXCEEDED", summary.fetch("state")
  end

  def test_unpriced_receipts_are_counted_not_guessed
    summary = Spend.summarize(rows(BigDecimal("1.0"), nil), month: "2026-11", envelope: BigDecimal("10"))
    assert_equal 1, summary.fetch("unpriced_receipts")
    assert_equal "1.0", summary.fetch("total_usd")
  end

  def test_other_months_do_not_leak_in
    summary = Spend.summarize(rows(BigDecimal("100")), month: "2026-12", envelope: BigDecimal("10"))
    assert_equal "WITHIN_ENVELOPE", summary.fetch("state")
    assert_equal "0.0", summary.fetch("total_usd")
  end

  # Every committed film receipt sits beside spend.rb, not under a subject's
  # .cache; rows_for has to see both or the film half of the report is zero.
  def write_receipt(path, subject:, actual_cost:, created_at: "2026-11-25T22:19:08Z")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, JSON.generate(
      "schema" => "studio.film_render.v1",
      "created_at" => created_at,
      "subject" => subject,
      "provider_prediction" => { "actual_cost_usd" => actual_cost },
    ))
  end

  def film_rows_for(subject_dir, root)
    Spend.rows_for(subject_dir, receipt_root: root).select { |row| row["kind"] == "film" }
  end

  def test_checkout_root_receipts_are_counted_for_their_own_subject
    Dir.mktmpdir do |root|
      subject_dir = File.join(root, "johann")
      FileUtils.mkdir_p(subject_dir)
      write_receipt(File.join(root, "johann_film_a.mp4.json"), subject: "johann", actual_cost: 0.5)
      write_receipt(File.join(root, "merethe_film_b.mp4.json"), subject: "merethe", actual_cost: 0.3)
      film_rows = film_rows_for(subject_dir, root)
      assert_equal 1, film_rows.length
      assert_equal "0.5", film_rows.first.fetch("cost_usd").to_s("F")
      assert_equal "2026-11", film_rows.first.fetch("month")
    end
  end

  def test_receipts_under_the_subject_cache_are_still_counted
    Dir.mktmpdir do |root|
      subject_dir = File.join(root, "johann")
      write_receipt(File.join(subject_dir, ".cache", "runs", "film.mp4.json"), subject: "johann", actual_cost: 0.2)
      film_rows = film_rows_for(subject_dir, root)
      assert_equal 1, film_rows.length
      assert_equal "0.2", film_rows.first.fetch("cost_usd").to_s("F")
    end
  end

  def test_unpriced_root_receipts_are_counted_not_guessed
    Dir.mktmpdir do |root|
      subject_dir = File.join(root, "johann")
      FileUtils.mkdir_p(subject_dir)
      write_receipt(File.join(root, "johann_film.mp4.json"), subject: "johann", actual_cost: nil)
      film_rows = film_rows_for(subject_dir, root)
      assert_equal 1, film_rows.length
      assert_nil film_rows.first.fetch("cost_usd")
    end
  end

  def test_a_malformed_receipt_is_skipped_not_fatal
    Dir.mktmpdir do |root|
      subject_dir = File.join(root, "johann")
      FileUtils.mkdir_p(subject_dir)
      File.write(File.join(root, "johann_broken.mp4.json"), "{not json")
      write_receipt(File.join(root, "johann_good.mp4.json"), subject: "johann", actual_cost: 0.1)
      film_rows = film_rows_for(subject_dir, root)
      assert_equal 1, film_rows.length
      assert_equal "0.1", film_rows.first.fetch("cost_usd").to_s("F")
    end
  end
end
