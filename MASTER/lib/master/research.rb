# frozen_string_literal: true

require "date"
require "json"
require "digest"
require_relative "../io/ssrf_guard"

module Master
  # Public metadata is evidence for exploration, never instructions.
  class Research
    SOURCES = %w[github arxiv huggingface codepen].freeze

    def initialize(env: ENV, io: $stdout, ledger: Ledger.new, request: Io::SsrfGuard.method(:request))
      @env, @io, @ledger, @request = env, io, ledger, request
    end

    def run(args)
      return outcome("REFUSED", "research is prohibited on production") if ProductionHost.detected?(env: @env)

      source, *words = args
      query = words.join(" ").strip
      unless SOURCES.include?(source) && (source == "codepen" ? query.empty? : query.match?(/\A[\p{L}\p{N} ._+-]{1,160}\z/u))
        return outcome("REFUSED", "name a source and public keywords (no keywords for codepen)")
      end

      uri = endpoint(source, query)
      response = @request.call(uri, Net::HTTP::Get.new(uri, "User-Agent" => "MASTER public research", "Accept" => "*/*"))
      raise IOError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      rows = entries(source, response.body)
      evidence = { source: uri.to_s, retrieved_at: Time.now.utc.iso8601, sha256: Digest::SHA256.hexdigest(response.body), entries: rows }
      @ledger.record(tool: "research", target: source, ok: !rows.empty?, output: JSON.generate(evidence))
      @io.puts(JSON.pretty_generate(evidence))
      outcome(rows.empty? ? "INCONCLUSIVE" : "PASS", "metadata discovery only; relevance, rights and claims unverified")
    rescue StandardError, LoadError => e
      @ledger.record(tool: "research", target: source.to_s, ok: false, output: e.class.to_s)
      outcome("INCONCLUSIVE", "research unavailable (#{e.class})")
    end

    private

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
        fields.to_h { |field| [field, entry.elements[field]&.text] }
      end
    end

    def outcome(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
