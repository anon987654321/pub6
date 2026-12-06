# frozen_string_literal: true

# Where browsers send Content-Security-Policy violations (the policy's
# report-uri), so the report-only policy shows what enforcement would
# break before MRDAMASCY_CSP_ENFORCE flips it on. Each report is one log
# line; the body is the browser's, so only its known fields are kept.
class CspReportsController < ApplicationController
  # Browsers post reports without a form token or a session.
  skip_forgery_protection

  # A page full of violations sends one report each; a flood is not data.
  rate_limit to: 60, within: 1.minute, name: "csp_reports", with: -> { head :too_many_requests }

  REPORT_FIELDS = %w[document-uri violated-directive effective-directive blocked-uri source-file line-number].freeze

  def create
    report = reported_violation
    return head :bad_request unless report

    Rails.logger.warn("[csp] #{report.slice(*REPORT_FIELDS).to_json}")
    head :no_content
  end

  private

  # The body is the browser's: the report itself, or an envelope around
  # "csp-report". Parsed JSON of any other shape is not a report, so a stray
  # array or scalar is refused instead of raised.
  def reported_violation
    body = JSON.parse(request.raw_post)
    return unless body.is_a?(Hash)

    report = body.fetch("csp-report", body)
    report if report.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end
end
