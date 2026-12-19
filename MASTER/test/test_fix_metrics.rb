# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/fix_metrics"

class TestFixMetrics < Minitest::Test
  def test_seed_ledger_loads_and_reports_no_breach
    data = Master::FixMetrics.load
    assert_equal 1, data["schema"]
    refute_empty data["records"]
    assert_empty Master::FixMetrics.over_baseline(data)
  end

  def test_historical_breach_is_reported_once_in_scope
    data = Marshal.load(Marshal.dump(Master::FixMetrics.load))
    data["baselines"]["receipt_output_bytes"]["since"] = "2026-12-01"
    reported = Master::FixMetrics.over_baseline(data)
    assert_equal ["receipt_output_bytes"], reported.map(&:first)
    assert_equal 1, reported.first.last.size
  end

  def test_missing_required_field_names_the_field
    data = valid_document
    data["records"].first.delete("source")
    error = assert_raises(Master::FixMetrics::Error) { Master::FixMetrics.validate_document!(data) }
    assert_match(/missing source/, error.message)
  end

  def test_unknown_field_is_refused
    data = valid_document
    data["records"].first["guess"] = 1
    error = assert_raises(Master::FixMetrics::Error) { Master::FixMetrics.validate_document!(data) }
    assert_match(/unknown guess/, error.message)
  end

  def test_unknown_status_is_refused
    data = valid_document
    data["records"].first["status"] = "MAYBE"
    error = assert_raises(Master::FixMetrics::Error) { Master::FixMetrics.validate_document!(data) }
    assert_match(/unknown status/, error.message)
  end

  def test_unknown_kind_is_refused
    data = valid_document
    data["records"].first["kind"] = "vibes"
    error = assert_raises(Master::FixMetrics::Error) { Master::FixMetrics.validate_document!(data) }
    assert_match(/unknown kind/, error.message)
  end

  def test_non_mapping_document_is_refused
    error = assert_raises(Master::FixMetrics::Error) { Master::FixMetrics.validate_document!(nil) }
    assert_match(/expected a mapping/, error.message)
  end

  def test_measurements_at_or_below_the_ceiling_never_report
    data = valid_document
    data["baselines"]["receipt_output_bytes"] = { "ceiling" => 300, "since" => "2026-12-01" }
    data["records"] << { "at" => "2026-12-20", "kind" => "suite_run", "target" => "brgen",
                         "status" => "PASS", "source" => "receipt", "receipt_output_bytes" => 100 }
    assert_empty Master::FixMetrics.over_baseline(data)
  end

  private

  def valid_document
    {
      "schema" => 1,
      "statuses" => %w[PASS FAIL INCONCLUSIVE REFUSED],
      "record_kinds" => %w[fix_pass check_run suite_run audit],
      "baselines" => { "receipt_output_bytes" => { "ceiling" => 300, "since" => "2026-12-01" } },
      "records" => [{ "at" => "2026-12-02", "kind" => "suite_run", "target" => "brgen",
                      "status" => "FAIL", "source" => "receipt", "receipt_output_bytes" => 300 }],
    }
  end
end
