# frozen_string_literal: true

# The reader for `policy.report_uri "/csp-reports"`.
#
# The policy was report-only with no report_uri for its whole life, so every
# violation was neither blocked nor recorded — a header that cost bytes on every
# response and told nobody anything. Logging is the whole job: the point of
# report-only is to find out what enforcement would break before turning it on.
class CspReportsController < ActionController::API
  # Browsers post these unauthenticated, cross-origin, with no CSRF token and
  # with content-type application/csp-report.
  skip_forgery_protection if respond_to?(:skip_forgery_protection)

  include Shared::WriteThrottle

  MAX_BYTES = 8_192

  def create
    body = request.body.read(MAX_BYTES).to_s
    return head :bad_request if body.empty?

    document = JSON.parse(body)
    report = document["csp-report"] if document.is_a?(Hash)
    return head :bad_request unless report.is_a?(Hash)

    # Four fields, not the whole document. A blocked-uri can carry a full URL
    # with query string, and this endpoint takes anything anyone posts to it.
    Rails.logger.warn(
      "csp_violation directive=#{field(report, 'violated-directive', 120)} " \
      "blocked=#{field(report, 'blocked-uri', 200)} " \
      "document=#{field(report, 'document-uri', 200)} " \
      "line=#{field(report, 'line-number', 12)}",
    )

    head :no_content
  rescue JSON::ParserError
    head :bad_request
  end

  private

  # One line per report: a newline in a posted field would write a log line of
  # the sender's own.
  def field(report, name, limit) = report[name].to_s.scrub("?").gsub(/[[:cntrl:]]+/, " ").first(limit)
end
