# frozen_string_literal: true

require "test_helper"

class CspReportLogTest < ActionDispatch::IntegrationTest
  test "a posted field cannot write a log line of its own" do
    log = StringIO.new
    logger = ActiveSupport::Logger.new(log)
    Rails.logger.broadcast_to(logger)
    report = { "csp-report" => { "violated-directive" => "script-src\nforged line", "blocked-uri" => "x" } }

    post "/csp-reports", params: report.to_json, headers: { "CONTENT_TYPE" => "application/csp-report" }

    assert_response :no_content
    line = log.string.lines.find { |entry| entry.include?("csp_violation") }
    assert_includes line, "script-src forged line"
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end
end
