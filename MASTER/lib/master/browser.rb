# frozen_string_literal: true

require "json"
require "digest"
require "time"
require_relative "../io/ssrf_guard"
require_relative "production_host"

module Master
  # Operator-directed public browsing. No JavaScript, cookies, credentials,
  # remote form submission, project context or model-generated destinations.
  class Browser
    MAX_PAGES = 10
    MAX_REDIRECTS = 5
    MAX_BYTES = 1_000_000
    Denied = Class.new(StandardError)

    def initialize(env: ENV, io: $stdout, ledger: Ledger.new, request: Io::SsrfGuard.method(:request))
      @env, @io, @ledger, @request = env, io, ledger, request
    end

    def run(args)
      return result("REFUSED", "public browsing prohibited on production") if ProductionHost.detected?(env: @env)

      state = { pages: [], uri: nil }
      finish_uri = crawl(args, state)
      pages = state.fetch(:pages)
      emit(pages, continuation: finish_uri&.to_s)
      result(pages.all? { |page| !page.fetch(:matches).empty? } ? "PASS" : "INCONCLUSIVE",
             "static public page observations only; JavaScript, claims and completeness beyond selected pages unverified")
    rescue Denied, URI::Error, ArgumentError => e
      emit(state[:pages]) if state[:pages].any?
      result(state[:pages].any? ? "INCONCLUSIVE" : "REFUSED", e.message)
    rescue LoadError
      result("INCONCLUSIVE", "local Nokogiri HTML parser required; no request sent")
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Io::SsrfGuard::ResponseTooLarge => e
      emit(state[:pages]) if state[:pages].any?
      @ledger.record(tool: "browser", target: state[:uri]&.host.to_s, ok: false, output: e.class.name)
      result("INCONCLUSIVE", "public page unavailable (#{e.class})")
    end

    # Follow same-origin links within the limit, recording every observed
    # page. State stays live so a mid-crawl failure still reports progress.
    def crawl(args, state)
      uri, selector, next_selector, limit = options(args)
      require "nokogiri"
      origin = uri.origin
      seen = {}
      while uri && state.fetch(:pages).size < limit
        state[:uri] = uri
        final, response = retrieve(uri, origin, seen)
        page, following = extract(final, response, selector, next_selector)
        state[:pages] << page
        @ledger.record(tool: "browser", target: final.to_s, ok: true, before: page.fetch(:sha256),
                       output: JSON.generate(page))
        uri = following && destination(final, following, origin)
      end
      uri
    end

    private

    def options(args)
      args = args.dup
      uri = public_uri(args.shift)
      selector = "body"
      following = nil
      limit = 1
      until args.empty?
        flag, value = args.shift(2)
        raise Denied, "browser option needs a value" if value.to_s.empty?

        case flag
        when "--select" then selector = value
        when "--next" then following = value
        when "--pages" then limit = Integer(value, 10)
        else raise Denied, "unknown browser option"
        end
      end
      raise Denied, "page count must be 1..#{MAX_PAGES}" unless (1..MAX_PAGES).cover?(limit)
      raise Denied, "pagination requires an explicit --next anchor selector" if limit > 1 && !following
      raise Denied, "CSS selector exceeds 256 bytes" if [selector, following].compact.any? { |value| value.bytesize > 256 }

      [uri, selector, following, limit]
    end

    def public_uri(raw)
      raise Denied, "name an explicit public HTTPS URL" if raw.to_s.empty? || raw.to_s.bytesize > 2048

      uri = URI.parse(raw)
      unless uri.is_a?(URI::HTTPS) && Io::SsrfGuard.valid_http_uri?(uri)
        raise Denied, "only clean HTTPS URLs on port 443 are admitted"
      end

      uri
    end

    def destination(base, href, origin)
      candidate = URI.join(base.to_s, href)
      candidate.fragment = nil
      uri = public_uri(candidate.to_s)
      raise Denied, "cross-origin navigation refused" unless uri.origin == origin

      uri
    end

    def retrieve(uri, origin, seen)
      (MAX_REDIRECTS + 1).times do
        raise Denied, "navigation cycle detected" if seen[uri.to_s]

        seen[uri.to_s] = true
        response = @request.call(uri, Net::HTTP::Get.new(uri, "User-Agent" => "MASTER public research",
          "Accept" => "text/html, application/xhtml+xml"), max_bytes: MAX_BYTES, timeout: 15)
        if response.is_a?(Net::HTTPRedirection) && %w[301 302 303 307 308].include?(response.code)
          location = response["location"]
          raise IOError, "redirect lacks destination" if location.to_s.empty?

          uri = destination(uri, location, origin)
          next
        end
        raise IOError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
        unless %w[text/html application/xhtml+xml].include?(response.content_type)
          raise IOError, "not an HTML document"
        end

        return [uri, response]
      end
      raise Denied, "redirect limit reached"
    end

    def extract(uri, response, selector, next_selector)
      body = response.body
      document = Nokogiri::HTML5.parse(body, nil, response.type_params["charset"])
      document.css("script, style, template, noscript").remove
      matches = document.css(selector).map { |node| node.text.gsub(/\s+/, " ").strip }
      evidence = { url: uri.to_s, retrieved_at: Time.now.utc.iso8601,
                   sha256: Digest::SHA256.hexdigest(body), title: document.at_css("title")&.text,
                   selector: selector, matches: matches, links: anchors(document, uri) }
      raise IOError, "extracted evidence exceeds byte budget; narrow the selector or page" if JSON.generate(evidence).bytesize > MAX_BYTES

      [evidence, next_anchor(document, next_selector)]
    rescue Nokogiri::CSS::SyntaxError, Nokogiri::XML::XPath::SyntaxError
      raise Denied, "invalid CSS selector"
    end

    # Same-origin HTTPS anchors only; malformed hrefs are dropped, not fatal.
    def anchors(document, uri)
      document.css("a[href]").filter_map do |anchor|
        target = URI.join(uri.to_s, anchor["href"])
        next unless target.is_a?(URI::HTTPS) && target.userinfo.nil? && target.port == 443

        { text: anchor.text.gsub(/\s+/, " ").strip, url: target.to_s }
      rescue URI::Error, ArgumentError
        nil
      end
    end

    def next_anchor(document, next_selector)
      return unless next_selector

      nodes = document.css(next_selector)
      if nodes.size > 1 || (nodes.size == 1 && (nodes.first.name != "a" || nodes.first["href"].to_s.empty?))
        raise Denied, "--next must match at most one anchor with href"
      end

      nodes.first&.[]("href")
    end

    def emit(pages, continuation: nil)
      @io.puts(JSON.pretty_generate(pages: pages, next_url: continuation, trust: "untrusted static public content"))
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
