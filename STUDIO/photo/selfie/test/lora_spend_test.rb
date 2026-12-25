# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require "bigdecimal"
require "fileutils"
require "tmpdir"

begin
  require_relative "../spend"
  require_relative "../train"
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

  def training_result(subject, cost, dispatched: true)
    { subject:, provider_request_dispatched: dispatched, billing: { calculated_cost_usd: cost } }
  end

  def write_spend_receipt_fixtures(dir, root, subject)
    File.write(File.join(subject, "train.yaml"), "schema: 1")
    FileUtils.mkdir_p(File.join(root, ".cache"))
    File.write(File.join(root, ".cache", "training-spend.jsonl"), [
      JSON.generate(recorded_at: "2026-11-25T00:00:00Z", results: [
        training_result("sample", "2.50"), training_result("someone_else", "90"),
        training_result("sample", "70", dispatched: false)
      ]),
      JSON.generate(recorded_at: "2026-11-25T00:00:00Z", results: [training_result("sample", "-2")]),
      "{"
    ].join("\n"))
    File.write(File.join(dir, "sample_film.mp4.json"), JSON.generate(
      schema: "studio.film_render.v1", subject: "sample", created_at: "2026-11-25T00:00:00Z",
      provider_prediction: { prediction_id: "one", actual_cost_usd: "1.25" }
    ))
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
    assert_equal "INCOMPLETE", summary.fetch("state")
    assert_equal 1, summary.fetch("unpriced_receipts")
    assert_equal "1.0", summary.fetch("total_usd")
  end

  def test_other_months_do_not_leak_in
    summary = Spend.summarize(rows(BigDecimal("100")), month: "2026-12", envelope: BigDecimal("10"))
    assert_equal "WITHIN_ENVELOPE", summary.fetch("state")
    assert_equal "0.0", summary.fetch("total_usd")
  end

  def test_report_uses_canonical_subject_root_and_checkout_receipts
    Dir.mktmpdir do |dir|
      root = File.join(dir, "lora")
      subject = File.join(root, "sample")
      FileUtils.mkdir_p(subject)
      write_spend_receipt_fixtures(dir, root, subject)
      report = Spend.report(month: "2026-11", root:)
      row = report.fetch("subjects").fetch("sample")
      assert_equal "3.75", row.fetch("total_usd")
      assert_equal 2, row.fetch("priced_receipts")
      assert_equal 1, row.fetch("unpriced_receipts")
      assert_equal 1, row.fetch("undated_receipts")
      assert_includes report.fetch("subjects").keys, "jorgen"
      assert_equal false, report.fetch("subjects").fetch("jorgen").fetch("profile_present")
      assert_equal true, row.fetch("profile_present")
      assert_raises(ArgumentError) { Spend.report(month: "2026-13", root:) }
    end
  end

  # The report reads the file the trainer writes, not a fixture of its own.
  def test_the_trainers_own_ledger_reaches_the_report
    Dir.mktmpdir do |dir|
      root = File.join(dir, "lora")
      FileUtils.mkdir_p(File.join(root, ".cache"), mode: 0o700)
      runner = Studio::Lora::Training::Runner.new(client: Object.new, validator: Object.new, root:)
      runner.send(:prepare_spend_ledger!)
      runner.send(:append_spend_receipt!, {
        "status" => "PARTIAL_FAILURE", "spend" => {},
        "results" => [JSON.parse(JSON.generate(training_result("johann", "1.464000")))]
      }, subjects: ["johann"])

      subjects = Spend.report(root:).fetch("subjects")
      assert_equal "1.464", subjects.fetch("johann").fetch("total_usd")
      assert_equal "0.0", subjects.fetch("ragnhild").fetch("total_usd")
    end
  end

  def test_provider_receipts_include_flat_history_without_counting_local_motion
    Dir.mktmpdir do |root|
      subject = File.join(root, "sample")
      cache = File.join(subject, ".cache")
      FileUtils.mkdir_p(cache)
      receipt = { "schema" => "studio.film_render.v1", "subject" => "sample",
                  "created_at" => "2026-11-25T18:21:03Z",
                  "provider_prediction" => { "prediction_id" => "one", "actual_cost_usd" => "1.25" } }
      File.write(File.join(root, "sample_film.mp4.json"), JSON.generate(receipt))
      File.write(File.join(cache, "copy.mp4.json"), JSON.generate(receipt))
      File.write(File.join(root, "sample_motion.mp4.json"), JSON.generate("subject" => "sample", "kind" => "motion"))
      File.write(File.join(root, "sample_wrong.mp4.json"), JSON.generate(receipt.merge("subject" => "other")))
      File.symlink(File.join(root, "sample_film.mp4.json"), File.join(cache, "link.mp4.json"))
      assert_equal 1, Spend.rows_for(subject).length
      assert_equal BigDecimal("1.25"), Spend.rows_for(subject).first.fetch("cost_usd")

      File.write(File.join(cache, "copy.mp4.json"), JSON.generate(receipt.merge("provider_prediction" => { "prediction_id" => "one", "actual_cost_usd" => "2.00" })))
      assert_nil Spend.rows_for(subject).first.fetch("cost_usd")
      File.write(File.join(cache, "broken.mp4.json"), "{")
      summary = Spend.summarize(Spend.rows_for(subject), month: "2026-11", envelope: BigDecimal("10"))
      assert_equal "INCOMPLETE", summary.fetch("state")
      assert_equal 1, summary.fetch("unpriced_receipts")
      assert_equal 1, summary.fetch("undated_receipts")
    end
  end
end
