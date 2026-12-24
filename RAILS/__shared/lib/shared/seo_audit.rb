# frozen_string_literal: true

require "json"
require "net/http"
require "rexml/document"
require "uri"

module Shared
  # A small, dependency-free check of the files and tags a crawler reads first:
  # robots.txt, sitemap.xml, llms.txt and the page head. It answers "did the
  # deploy keep the surface intact", not "how do I rank".
  #
  # The inspectors take a body string, so the tests pin the rules without a
  # network. `check` fetches the four URLs and runs the inspectors.
  module SeoAudit
    Finding = Struct.new(:name, :ok, :detail, keyword_init: true) do
      def to_s = "#{ok ? "ok  " : "FAIL"} #{name}: #{detail}"
    end

    LLMS_TITLE = /\A#\s+\S/
    LD_JSON = %r{<script[^>]*type=["']application/ld\+json["'][^>]*>(.*?)</script>}m
    CANONICAL = /<link[^>]+rel=["']canonical["']/i
    DESCRIPTION = /<meta[^>]+name=["']description["'][^>]+content=["'][^"']+/i
    HREFLANG = /<link[^>]+rel=["']alternate["'][^>]+hreflang=/i
    USER_AGENT = "pub6-seo-audit/1.0"

    module_function

    def check(base_url)
      base = base_url.to_s.sub(%r{/+\z}, "")
      status, robots = fetch("#{base}/robots.txt")
      _sitemap_status, sitemap = fetch("#{base}/sitemap.xml")
      _llms_status, llms = fetch("#{base}/llms.txt")
      _page_status, page = fetch("#{base}/")

      robots_findings(robots, status:) +
        sitemap_findings(sitemap) +
        llms_findings(llms) +
        html_findings(page)
    end

    def report(base_url)
      findings = check(base_url)
      findings.each { |finding| puts finding }
      failures = findings.count { |finding| !finding.ok }
      puts "#{failures} failing check(s) at #{base_url}"
      failures.zero? ? 0 : 1
    end

    def fetch(url)
      response = Net::HTTP.start(URI(url).host, URI(url).port, use_ssl: URI(url).scheme == "https",
                                                              open_timeout: 10, read_timeout: 20) do |http|
        http.get(URI(url).request_uri, "User-Agent" => USER_AGENT, "Accept" => "*/*")
      end
      [response.code.to_i, response.body.to_s]
    rescue StandardError => e
      [0, "fetch failed: #{e.class}: #{e.message}"]
    end

    def robots_findings(body, status: 200)
      return [Finding.new(name: "robots.txt", ok: false, detail: "status #{status}")] unless status == 200

      named = %w[OAI-SearchBot GPTBot].all? { |agent| body.include?("User-agent: #{agent}") }
      [
        Finding.new(name: "robots.txt Sitemap", ok: body.include?("Sitemap:"), detail: body.include?("Sitemap:") ? "present" : "missing"),
        Finding.new(name: "robots.txt AI policy", ok: named, detail: named ? "OAI-SearchBot and GPTBot named" : "no explicit AI agent rules"),
      ]
    end

    def sitemap_findings(body)
      document = REXML::Document.new(body)
      locs = REXML::XPath.match(document, "//*[local-name()='loc']")
      [
        Finding.new(name: "sitemap.xml parses", ok: true, detail: "well-formed"),
        Finding.new(name: "sitemap.xml has urls", ok: locs.any?, detail: "#{locs.size} <loc> entries"),
      ]
    rescue REXML::ParseException => e
      [Finding.new(name: "sitemap.xml parses", ok: false, detail: e.message.lines.first.to_s.strip)]
    end

    def llms_findings(body)
      [
        Finding.new(name: "llms.txt heading", ok: body.match?(LLMS_TITLE), detail: body.match?(LLMS_TITLE) ? "has a title" : "no '# ' title line"),
        Finding.new(name: "llms.txt links", ok: body.include?("http"), detail: body.include?("http") ? "names URLs" : "no URLs"),
      ]
    end

    def html_findings(body)
      findings = [
        Finding.new(name: "head canonical", ok: body.match?(CANONICAL), detail: body.match?(CANONICAL) ? "present" : "missing"),
        Finding.new(name: "head description", ok: body.match?(DESCRIPTION), detail: body.match?(DESCRIPTION) ? "present" : "missing"),
        Finding.new(name: "head hreflang", ok: true, detail: body.match?(HREFLANG) ? "present" : "none"),
      ]
      findings + json_ld_findings(body)
    end

    def json_ld_findings(body)
      blocks = body.scan(LD_JSON).flatten
      return [Finding.new(name: "head JSON-LD", ok: false, detail: "no application/ld+json block")] if blocks.empty?

      parsed = blocks.map do |block|
        JSON.parse(block)
      rescue JSON::ParserError
        nil
      end
      ok = parsed.all?
      detail = ok ? "#{blocks.size} block(s) parse" : "a block does not parse as JSON"
      [Finding.new(name: "head JSON-LD", ok: ok, detail: detail)]
    end
  end
end
