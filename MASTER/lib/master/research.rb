# frozen_string_literal: true

require "date"
require "json"
require "digest"
require "time"
require_relative "production_host"
require_relative "../io/ssrf_guard"

module Master
  # Public metadata is evidence for exploration, never instructions.
  class Research
    SOURCES = %w[github arxiv huggingface codepen].freeze
    # Only fixed public vocabulary is transmitted automatically by repair.
    # Never derive a query from source, filenames, errors or model prose.
    TOPICS = {
      "MASTER" => ["ruby static analysis", "local language model tool calling", "software verification"],
      "RAILS" => ["ruby on rails accessibility", "web accessibility testing", "ruby on rails security"],
      "OPENBSD" => ["openbsd", "dnssec", "secure deployment"],
      "STUDIO" => ["libvips", "photographic image quality", "audio signal processing"],
      "BIZ" => ["document accessibility", "pdf verification", "financial document validation"]
    }.transform_values(&:freeze).freeze
    # A cumulative evidence inventory, not a scientific verdict.
    CLAIM_LEVELS = {
      "L0" => %w[derivation assumptions independent_math_review],
      "L1" => %w[apparatus schematic calibration raw_time_series null_test],
      "L2" => %w[thermal_drift vibration electromagnetic_coupling outgassing radiation_pressure],
      "L3" => %w[independent_group independent_apparatus effect_against_noise],
      "L4" => %w[thrust_to_power energy_density flight_scaling_gap]
    }.transform_values(&:freeze).freeze

    def initialize(env: ENV, io: $stdout, ledger: Ledger.new, request: Io::SsrfGuard.method(:request))
      @env, @io, @ledger, @request = env, io, ledger, request
    end

    def run(args)
      return outcome("REFUSED", "research is prohibited on production") if ProductionHost.detected?(env: @env)

      return claims(args.drop(1)) if args.first == "claims"

      source, *words = args
      query = words.join(" ").strip
      unless SOURCES.include?(source) && (source == "codepen" ? query.empty? : query.match?(/\A[\p{L}\p{N} ._+-]{1,160}\z/u))
        return outcome("REFUSED", "name a source and public keywords (no keywords for codepen)")
      end

      uri = endpoint(source, query)
      response = @request.call(uri, Net::HTTP::Get.new(uri, "User-Agent" => "MASTER public research", "Accept" => "*/*"))
      raise IOError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      rows = entries(source, response.body)
      evidence = { source: uri.to_s, query: query, retrieved_at: Time.now.utc.iso8601, sha256: Digest::SHA256.hexdigest(response.body), entries: rows }
      @ledger.record(tool: "research", target: source, ok: !rows.empty?, output: JSON.generate(evidence))
      @io.puts(JSON.pretty_generate(evidence))
      outcome(rows.empty? ? "INCONCLUSIVE" : "PASS", "metadata discovery only; relevance, rights and claims unverified")
    rescue StandardError, LoadError => e
      @ledger.record(tool: "research", target: source.to_s, ok: false, output: e.class.to_s)
      outcome("INCONCLUSIVE", "research unavailable (#{e.class})")
    end

    private

    def claims(args)
      raise ArgumentError, "usage: research claims FILE" unless args.size == 1

      path = File.expand_path(args.first)
      raise ArgumentError, "claim register must be a regular local file" unless File.file?(path) && !File.symlink?(path)

      bytes = File.binread(path, 1_000_001)
      raise ArgumentError, "claim register exceeds one megabyte" if bytes.bytesize > 1_000_000

      register = JSON.parse(bytes)
      raise ArgumentError, "unsupported claim register" unless register.is_a?(Hash) && register["schema"] == 1

      rows = register.fetch("claims")
      raise ArgumentError, "claim register needs claims" unless rows.is_a?(Array) && !rows.empty?

      claims = rows.map { |row| claim_inventory(row) }
      ids = claims.map { |row| row.fetch(:claim_id) }
      raise ArgumentError, "duplicate claim id" unless ids.uniq == ids

      report = { schema: 1, sha256: Digest::SHA256.hexdigest(bytes), claims: claims,
                 status: "INCONCLUSIVE", qualification: "declared evidence inventory only; independent review required" }
      @ledger.record(tool: "research_claims", target: path, ok: true, output: JSON.generate(report))
      @io.puts JSON.pretty_generate(report)
      outcome("INCONCLUSIVE", "claim inventory recorded; scientific evidence unverified")
    rescue ArgumentError, KeyError, TypeError, JSON::ParserError, SystemCallError => error
      outcome("INCONCLUSIVE", "invalid claim register: #{error.class}: #{error.message}")
    end

    def claim_inventory(row)
      fields = %w[claim_id source claim adversarial_finding next_test]
      unless row.is_a?(Hash) && fields.all? { |key| nonblank?(row[key]) } &&
             row["claim_id"].match?(/\A[a-z0-9][a-z0-9_-]*\z/)
        raise ArgumentError, "claim requires stable id, source, claim, adversarial finding and next test"
      end

      evidence = row.fetch("evidence")
      unless evidence.is_a?(Hash) && (evidence.keys - CLAIM_LEVELS.values.flatten).empty? &&
             evidence.values.all? { |entry| entry.is_a?(Hash) && %w[source reviewer finding].all? { |key| nonblank?(entry[key]) } }
        raise ArgumentError, "each evidence item requires source, reviewer and finding"
      end

      complete = CLAIM_LEVELS.take_while { |_, requirements| (requirements - evidence.keys).empty? }
      missing = CLAIM_LEVELS.values.flatten - evidence.keys
      { claim_id: row.fetch("claim_id"), source: row.fetch("source"), claim: row.fetch("claim"),
        declared_level: complete.last&.first, missing_evidence: missing,
        adversarial_finding: row.fetch("adversarial_finding"), next_test: row.fetch("next_test"),
        status: "INCONCLUSIVE" }
    end

    def nonblank?(value) = value.is_a?(String) && !value.strip.empty?

    def endpoint(source, query)
      case source
      when "github"
        uri = URI("https://api.github.com/search/repositories")
        params = { q: "#{query} is:public pushed:>=#{Date.today - 90}", sort: "stars", order: "desc", per_page: 10 }
      when "arxiv"
        uri = URI("https://export.arxiv.org/api/query")
        params = { search_query: "all:\"#{query}\"", sortBy: "submittedDate", sortOrder: "descending", max_results: 10 }
      when "huggingface"
        uri = URI("https://huggingface.co/api/models")
        params = { search: query, sort: "downloads", direction: -1, limit: 10 }
      when "codepen"
        return URI("https://codepen.io/popular/feed/")
      end
      uri.query = URI.encode_www_form(params)
      uri
    end

    def entries(source, body)
      case source
      when "github"
        data = JSON.parse(body)
        raise IOError, "incomplete search" if data.fetch("incomplete_results")

        data.fetch("items").map do |row|
          row.slice("full_name", "html_url", "description", "stargazers_count", "pushed_at", "license")
        end
      when "huggingface"
        JSON.parse(body).map { |row| row.slice("id", "sha", "downloads", "likes", "createdAt", "pipeline_tag", "tags") }
      else
        feed_entries(source, body)
      end
    end

    def feed_entries(source, body)
      require "rexml/document"
      raise IOError, "unsafe XML" if body.match?(/<!DOCTYPE|<!ENTITY/i)

      doc = REXML::Document.new(body)
      path, fields = source == "arxiv" ? ["feed/entry", %w[id title summary published updated]] : ["rss/channel/item", %w[title link pubDate]]
      expected = source == "arxiv" ? "feed" : "rss"
      raise IOError, "unexpected feed" unless doc.root&.name == expected

      REXML::XPath.match(doc, path).map do |entry|
        row = fields.to_h { |field| [field, entry.elements[field]&.text] }
        if source == "arxiv"
          id = row["id"].to_s[%r{\Ahttps?://arxiv\.org/abs/((?:\d{4}\.\d{4,5}|[a-z-]+(?:\.[A-Z]{2})?/\d{7})(?:v\d+)?)\z}, 1]
          row["html_url"] = "https://ar5iv.org/html/#{id}" if id
        end
        row
      end
    end

    def outcome(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
