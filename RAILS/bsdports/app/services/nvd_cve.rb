# frozen_string_literal: true

require "time"
require "net/http"
require "json"
require "uri"

class NvdCve
  Result = Data.define(:status, :count, :error)

  # Newest scale first. Read with V31 and V2 alone, a CVE scored only on the
  # others was filed as medium whatever its score.
  CVSS_METRICS = %w[cvssMetricV31 cvssMetricV40 cvssMetricV30 cvssMetricV2].freeze

  BASE = "https://services.nvd.nist.gov/rest/json/cves/2.0"

  # Request pacing belongs to NvdCveCrossrefJob, which reserves slots in a
  # shared database row and reschedules work instead of sleeping a request or
  # worker thread. Keep this service focused on fetching and recording data.

  def self.crossref(port, limit: 5)
    new(port).crossref(limit:)
  end

  def initialize(port)
    @port = port
  end

  def crossref(limit: 5)
    advisories = fetch(limit).filter_map { |v| record(v["cve"] || {}) }
    Result.new(status: :succeeded, count: advisories.size, error: nil)
  rescue StandardError => e
    Rails.logger.warn("NVD CVE crossref failed for #{@port.name}: #{e.class}: #{e.message}")
    Result.new(status: :failed, count: 0, error: e.class.name)
  end

  private

    def fetch(limit)
      q = "openbsd #{@port.name}"
      uri = URI("#{BASE}?keywordSearch=#{URI.encode_www_form_component(q)}&resultsPerPage=#{limit}")

      headers = {}
      if (key = ENV["NVD_API_KEY"]).present?
        headers["apiKey"] = key
      end
      res = Shared::OutboundHttp.request(
        uri, headers:, max_body: Shared::OutboundHttp::MAX_BODY,
        open_timeout: 5, read_timeout: 10
      )
      raise IOError, "NVD returned HTTP #{res.code}" unless res.is_a?(Net::HTTPSuccess)

      data = JSON.parse(res.body)
      vulnerabilities = data["vulnerabilities"]
      raise JSON::ParserError, "NVD response has no vulnerabilities array" unless vulnerabilities.is_a?(Array)

      vulnerabilities
    end

    # The advisory for one CVE, saved, or nil when it has no id or will not save.
    def record(cve)
      id = cve["id"]
      return if id.blank?

      attrs = advisory_attributes(cve, id)
      adv = find_or_create_advisory(id, attrs)
      fill_advisory(adv, attrs)
      link_port(adv)
      adv
    end

    def advisory_attributes(cve, id)
      desc = cve.dig("descriptions", 0, "value").to_s[0, 500]
      metrics = CVSS_METRICS.lazy.filter_map { |key| cve.dig("metrics", key, 0, "cvssData") }.first || {}
      score = metrics["baseScore"]
      pub = cve["published"]

      {
        title: desc[0, 200].presence || id,
        description: desc.presence,
        published_at: pub.present? ? Time.parse(pub) : Time.current,
        cvss_score: score,
        source_url: "https://nvd.nist.gov/vuln/detail/#{id}",
        severity: score && severity(score),
      }
    end

    # The unique identifier index is the race-safe identity boundary. Two
    # ports can discover the same CVE at once; create_or_find_by! returns the
    # single canonical advisory instead of losing the second port on a race.
    # A known identifier is found first: the model's uniqueness validation
    # would raise RecordInvalid, which create_or_find_by! does not rescue.
    def find_or_create_advisory(id, attrs)
      SecurityAdvisory.find_by(identifier: id) ||
        SecurityAdvisory.create_or_find_by!(identifier: id) { |adv| adv.assign_attributes(attrs.compact) }
    end

    def fill_advisory(adv, attrs)
      adv.absorb(attrs)
      adv.save! if adv.changed?
    end

    # One NVD identifier can affect many ports. The join's unique index and
    # create_or_find_by! make concurrent cross-references safe; the find comes
    # first for the same reason as the advisory, so a port that sees a CVE
    # again on its next run does not raise RecordInvalid.
    def link_port(adv)
      SecurityAdvisoryPort.find_by(security_advisory: adv, port: @port) ||
        SecurityAdvisoryPort.create_or_find_by!(security_advisory: adv, port: @port)
    end

    def severity(score)
      case
      when score >= 9 then :critical
      when score >= 7 then :high
      when score >= 4 then :medium
      else :low
      end
    end
end
