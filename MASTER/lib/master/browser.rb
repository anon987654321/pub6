# frozen_string_literal: true

require "json"
require "digest"
require "time"
require_relative "../outbound/ssrf_guard"
require_relative "production_host"
require_relative "browser_replay"

module Master
  # Operator-directed public browsing. Static by default; isolated JavaScript replay
  # uses the same pinned, credential-free, read-only HTTP boundary.
  class Browser
    MAX_PAGES = 10
    MAX_REDIRECTS = 5
    MAX_BYTES = 1_000_000
    Denied = Class.new(StandardError)
    ParserFault = Class.new(StandardError)

    def initialize(env: ENV, io: $stdout, ledger: Ledger.new, request: Outbound::SsrfGuard.method(:request),
                   runner: ProcessRunner, parser: nil)
      @env, @io, @ledger, @request, @runner, @parser = env, io, ledger, request, runner, parser
    end

    def run(args)
      return result("REFUSED", "public browsing prohibited on production") if ProductionHost.detected?(env: @env)

      pages = []
      uri, selector, next_selector, limit, engine = options(args)
      replay = BrowserReplay.new(env: @env, request: @request, runner: @runner) unless engine == "static"
      require "nokogiri"
      continuation = crawl(uri, selector, next_selector, limit, engine, replay, pages)
      emit(pages, continuation: continuation)
      outcome(pages, replay)
    rescue Denied, BrowserReplay::Denied, URI::Error, ArgumentError => e
      refused(pages, e)
    rescue ParserFault => e
      result("INCONCLUSIVE", e.message)
    rescue LoadError
      result("INCONCLUSIVE", "local HTML parser or replay dependency unavailable; no page evidence")
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Outbound::SsrfGuard::ResponseTooLarge => e
      unavailable(pages, uri, e)
    end

    private

    def crawl(uri, selector, next_selector, limit, engine, replay, pages)
      origin = uri.origin
      seen = {}
      while uri && pages.size < limit
        started = clock
        final, response = retrieve(uri, origin, seen)
        fetch_ms = elapsed(started)
        page, following = observe(final, response, selector, next_selector, engine, replay)
        page[:fetch_ms] = fetch_ms
        record_page(final, page, pages)
        uri = following && destination(final, following, origin)
      end
      uri&.to_s
    end

    def outcome(pages, replay)
      complete = pages.all? { |page| !page.fetch(:matches).empty? }
      result(complete && !replay ? "PASS" : "INCONCLUSIVE",
             replay ? "isolated Lightpanda replay observations; live origin behaviour and completeness unverified" :
               "static public page observations only; JavaScript, claims and completeness beyond selected pages unverified")
    end

    def record_page(final, page, pages)
      pages << page
      @ledger.record(tool: "browser", target: final.to_s, ok: true, before: page.fetch(:sha256),
                     output: JSON.generate(page))
    end

    def refused(pages, error)
      emit(pages || []) if pages&.any?
      result(pages&.any? ? "INCONCLUSIVE" : "REFUSED", error.message)
    end

    def unavailable(pages, uri, error)
      emit(pages || []) if pages&.any?
      @ledger.record(tool: "browser", target: uri&.host.to_s, ok: false, output: error.class.name)
      result("INCONCLUSIVE", "public page unavailable (#{error.class})")
    end

    def options(args)
      args = args.dup
      uri = public_uri(args.shift)
      selector = "body"
      following = nil
      limit = 1
      engine = "static"
      until args.empty?
        flag, value = args.shift(2)
        raise Denied, "browser option needs a value" if value.to_s.empty?

        case flag
        when "--select" then selector = value
        when "--next" then following = value
        when "--pages" then limit = Integer(value, 10)
        when "--engine" then engine = value
        else raise Denied, "unknown browser option"
        end
      end
      raise Denied, "page count must be 1..#{MAX_PAGES}" unless (1..MAX_PAGES).cover?(limit)
      raise Denied, "pagination requires an explicit --next anchor selector" if limit > 1 && !following
      raise Denied, "CSS selector exceeds 256 bytes" if [selector, following].compact.any? { |value| value.bytesize > 256 }

      raise Denied, "browser engine must be static, lightpanda or compare" unless %w[static lightpanda compare].include?(engine)

      [uri, selector, following, limit, engine]
    end

    def public_uri(raw)
      raise Denied, "name an explicit public HTTPS URL" if raw.to_s.empty? || raw.to_s.bytesize > 2048

      uri = URI.parse(raw)
      unless uri.is_a?(URI::HTTPS) && Outbound::SsrfGuard.valid_http_uri?(uri)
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

    def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    def elapsed(started) = ((clock - started) * 1000).round(2)

    def observe(uri, response, selector, next_selector, engine, replay)
      started = clock
      if engine == "lightpanda"
        page, following = extract(uri, response, selector, next_selector, rendered: replay.render(uri, response))
        page[:observe_ms] = elapsed(started)
        return [page, following]
      end

      page, following = extract(uri, response, selector, next_selector)
      page[:observe_ms] = elapsed(started)
      page[:engine] = "static"
      if engine == "compare"
        started = clock
        begin
          dynamic, = extract(uri, response, selector, nil, rendered: replay.render(uri, response))
          page[:comparison] = dynamic.merge(observe_ms: elapsed(started),
            matches_equal: page[:matches] == dynamic[:matches])
          raise IOError, "combined evidence exceeds byte budget" if JSON.generate(page).bytesize > MAX_BYTES
        rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Denied => e
          page[:comparison] = { status: "INCONCLUSIVE", reason: e.class.name, observe_ms: elapsed(started) }
        end
      end
      [page, following]
    end

    def extract(uri, response, selector, next_selector, rendered: nil)
      body = response.body
      document = (@parser || Nokogiri::HTML5).parse(rendered ? rendered.fetch(:html) : body, nil,
        rendered ? "UTF-8" : response.type_params["charset"])
      document.xpath(".//*[local-name()='script' or local-name()='style' or local-name()='template' " \
                     "or local-name()='noscript']").remove
      matches = document.css(selector).map { |node| node.text.gsub(/\s+/, " ").strip }
      evidence = { url: uri.to_s, retrieved_at: Time.now.utc.iso8601,
                   sha256: Digest::SHA256.hexdigest(body), title: document.at_css("title")&.text,
                   selector: selector, matches: matches, links: links(document, uri) }
      if rendered
        evidence[:engine] = "lightpanda"
        evidence[:rendered_sha256] = Digest::SHA256.hexdigest(rendered.fetch(:html))
        evidence[:replay] = rendered.reject { |key, _| key == :html }
      end
      following = following_link(document, next_selector)
      raise IOError, "extracted evidence exceeds byte budget; narrow the selector or page" if JSON.generate(evidence).bytesize > MAX_BYTES

      [evidence, following]
    rescue Nokogiri::CSS::SyntaxError
      raise Denied, "invalid CSS selector"
    rescue Nokogiri::XML::XPath::SyntaxError
      # Nokogiri translates CSS through whichever libxml2 the process loaded.
      # A build older than the one Nokogiri compiled against rejects that
      # translation, so the selector is sound and the parser is not.
      raise ParserFault, "HTML parser cannot translate CSS selectors: libxml2 " \
        "#{Nokogiri::VERSION_INFO.dig("libxml", "loaded")} loaded, " \
        "#{Nokogiri::VERSION_INFO.dig("libxml", "compiled")} expected"
    end

    def links(document, uri)
      document.css("a[href]").filter_map do |anchor|
        href = anchor["href"]
        begin
          target = URI.join(uri.to_s, href)
          next unless target.is_a?(URI::HTTPS) && target.userinfo.nil? && target.port == 443

          { text: anchor.text.gsub(/\s+/, " ").strip, url: target.to_s }
        rescue URI::Error, ArgumentError
          nil
        end
      end
    end

    def following_link(document, next_selector)
      return nil unless next_selector

      nodes = document.css(next_selector)
      raise Denied, "--next must match at most one anchor with href" if nodes.size > 1 ||
        (nodes.size == 1 && (nodes.first.name != "a" || nodes.first["href"].to_s.empty?))

      nodes.first&.[]("href")
    end

    def emit(pages, continuation: nil)
      @io.puts(JSON.pretty_generate(pages: pages, next_url: continuation, trust: "untrusted public content"))
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
