# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "net/http"
require "socket"
require "time"
require "yaml"
require_relative "onion"

module Master
  # Deterministic evidence for a perceptual council: no model runs here.
  # Boots one app's development server, crawls its public GET links from the
  # domain root and photographs every route shape as a visitor meets it.
  class RailsCapture
    VIEWS = {
      "mobile-dark" => [390, 844, true, "dark"], "mobile-light" => [390, 844, true, "light"],
      "desktop-dark" => [1280, 800, false, "dark"], "desktop-light" => [1280, 800, false, "light"]
    }.freeze
    MAX_SLICES = 8
    SKIP = %r{/(?:logout|sign_?out|destroy|delete|rails/|cable|assets/|up\z)|\.(?:pdf|xml|json|rss|atom|csv|zip|txt|webmanifest)\z}i
    CONSENT = "Avvis valgfrie"
    LAWS = %w[BRINGHURST RAMS NIELSEN REACH STRUNK_WHITE PROSE_COMPOSITION ENGLISH_FIRST].freeze

    # The pixel ledger: every visible text run with its box, font and WCAG
    # contrast; every interactive target and whether it is under 44px; text
    # clipped by its box; overflow nothing contains; landmarks and headings.
    LEDGER_JS = <<~JS
      (() => {
        const W = innerWidth, out = { viewport: [W, innerHeight], lang: document.documentElement.lang,
          title: document.title, text: [], targets: [], clipped: [], overflow_x: [], landmarks: [] };
        const channels = (c) => (c.match(/[\\d.]+/g) || []).map(Number);
        const lum = (c) => { const m = channels(c); if (m.length < 3) return null;
          const [r, g, b] = m.slice(0, 3).map(v => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; });
          return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
        const opaque = (c) => { const m = channels(c); return m.length < 4 || m[3] > 0.5; };
        const bg = (el) => { for (let n = el; n; n = n.parentElement) { const c = getComputedStyle(n).backgroundColor;
          if (c !== "transparent" && opaque(c)) return c; } return getComputedStyle(document.documentElement).backgroundColor; };
        const ratio = (a, b) => { const x = lum(a), y = lum(b); if (x == null || y == null) return null;
          return Math.round(((Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)) * 100) / 100; };
        const visible = (el) => { const s = getComputedStyle(el), r = el.getBoundingClientRect();
          return s.visibility !== "hidden" && s.display !== "none" && +s.opacity > 0.05 && r.width > 0 && r.height > 0; };
        const path = (el) => { const p = []; for (let n = el; n && n !== document.body && p.length < 4; n = n.parentElement)
          p.unshift(n.tagName.toLowerCase() + (n.id ? "#" + n.id : "") + (n.classList[0] ? "." + n.classList[0] : "")); return p.join(">"); };
        const box = (r) => [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)];
        document.querySelectorAll("body *").forEach((el) => {
          if (!visible(el)) return;
          const s = getComputedStyle(el), r = el.getBoundingClientRect();
          const own = [...el.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join("").trim();
          if (own) out.text.push({ el: path(el), text: own.slice(0, 80), box: box(r),
            font: `${s.fontWeight} ${s.fontSize}/${s.lineHeight} ${s.fontFamily.split(",")[0]}`,
            color: s.color, bg: bg(el), contrast: ratio(s.color, bg(el)), align: s.textAlign });
          if (el.matches("a[href],button,input,select,textarea,summary,[role=button],[tabindex]:not([tabindex='-1'])"))
            out.targets.push({ el: path(el), label: (el.getAttribute("aria-label") || el.innerText || el.value || "").trim().slice(0, 40),
              box: box(r), small: r.width < 44 || r.height < 44 });
          if (el.scrollWidth > el.clientWidth + 1 && (["hidden", "clip"].includes(s.overflowX) || s.textOverflow === "ellipsis"))
            out.clipped.push({ el: path(el), text: (el.innerText || "").trim().slice(0, 60), box: box(r), scroll_width: el.scrollWidth });
          if (r.right > W + 1 && s.position !== "fixed") {
            let contained = false;
            for (let n = el.parentElement; n && n !== document.body; n = n.parentElement)
              if (getComputedStyle(n).overflowX !== "visible" && n.getBoundingClientRect().right <= W + 1) { contained = true; break; }
            if (!contained) out.overflow_x.push({ el: path(el), box: box(r) });
          }
          if (el.matches("header,nav,main,footer,aside,dialog,[role=dialog],h1,h2,h3"))
            out.landmarks.push({ el: path(el), text: (el.innerText || "").trim().slice(0, 60), box: box(r) });
        });
        const sc = window.__scroller;
        out.scroller = sc ? { el: path(sc), scroll_height: sc.scrollHeight, client_height: sc.clientHeight } : null;
        return JSON.stringify(out);
      })()
    JS

    SCROLLER_JS = <<~JS
      (() => {
        const all = [document.scrollingElement, ...document.querySelectorAll("body *")].filter(n => n &&
          n.scrollHeight > n.clientHeight + 4 && (n === document.scrollingElement || ["auto", "scroll"].includes(getComputedStyle(n).overflowY)));
        const sc = all.sort((a, b) => (b.clientHeight * b.clientWidth) - (a.clientHeight * a.clientWidth))[0] || null;
        window.__scroller = sc;
        return sc ? Math.ceil(sc.scrollHeight / sc.clientHeight) : 1;
      })()
    JS

    LINKS_JS = <<~JS
      [...document.querySelectorAll("a[href]")]
        .filter(a => !a.dataset.turboMethod && !a.dataset.method && !a.hasAttribute("download") && a.target !== "_blank")
        .map(a => a.href)
    JS

    CONSENT_JS = <<~JS
      (() => { const b = [...document.querySelectorAll("button")].find(x => x.innerText.trim() === #{CONSENT.to_json});
        if (!b) return false; b.click(); return true; })()
    JS

    # A record is a number, a long hex id, or a hyphenated slug under a
    # collection (/posts/sol-pa-floyen). A hyphenated top-level segment is a
    # route of its own (/link-previews).
    def self.shape(url)
      uri = URI(url)
      segments = uri.path.split("/").reject(&:empty?)
      segments = segments.each_with_index.map do |segment, index|
        record = segment.match?(/\A(?:\d+|[0-9a-f-]{16,})\z/i) || segment.match?(/\A\d+-/) ||
                 (index.positive? && segment.include?("-"))
        record ? ":id" : segment
      end
      "#{uri.host}/#{segments.join('/')}"
    end

    def self.slug(app, url)
      uri = URI(url)
      parts = [app, uri.host.to_s, *uri.path.split("/").reject(&:empty?)]
      parts.join("_").gsub(/[^a-z0-9]+/i, "_").downcase.delete_suffix("_")
    end

    def self.same_site?(url, domain)
      uri = URI(url)
      %w[http https].include?(uri.scheme) && (uri.host == domain || uri.host.to_s.end_with?(".#{domain}")) &&
        !SKIP.match?(uri.path)
    rescue URI::InvalidURIError
      false
    end

    def initialize(root:, app:, ledger:, io: $stdout, limit: 60, browser: nil, server: nil)
      @root = File.realpath(root)
      @app = app.delete_prefix("RAILS/").delete_suffix("/")
      raise ArgumentError, "unsafe app name" unless @app.match?(/\A[a-z][a-z0-9_]*\z/)

      @app_dir = File.join(@root, "RAILS", @app)
      raise ArgumentError, "no Rails app at RAILS/#{@app}" unless File.file?(File.join(@app_dir, "bin", "rails"))

      entry = YAML.safe_load_file(File.join(@root, "RAILS", "apps.yml"), aliases: false).fetch("apps").fetch(@app, {})
      @domain = entry["domain"]
      raise ArgumentError, "RAILS/apps.yml gives #{@app} no domain" if @domain.to_s.empty?

      # A host the inventory names is a front page even when nothing links to it.
      @hosts = [@domain, *entry.fetch("mobile", {}).values.filter_map { |app| app["host"] if app.is_a?(Hash) }].uniq

      @ledger = ledger
      @io = io
      @limit = limit
      @browser = browser
      @server = server
      stamp = Time.now.utc.strftime("%Y%m%dT%H%M%SZ")
      @out = File.join(@app_dir, "tmp", "master-capture", stamp)
    end

    attr_reader :out

    def run
      FileUtils.mkdir_p(@out)
      port = @server ? @server.port : start_server
      browser = @browser || new_browser
      pages = crawl(browser, port)
      onions = layer(pages)
      manifest = write_manifest(pages, onions)
      tracked = pages.map { |page| page[:tracked] }
      stale = Dir[File.join(@root, "RAILS", "screenshot_#{@app}_*.png")].map { |f| f.delete_prefix("#{@root}/") } - tracked
      @ledger.record(tool: "perceptual_capture", target: "RAILS/#{@app}", ok: pages.any?,
                     after: Digest::SHA256.file(manifest).hexdigest,
                     output: "#{pages.size} route shapes, #{VIEWS.size} views each, evidence #{@out.delete_prefix("#{@root}/")}")
      { status: pages.any? ? "PASS" : "INCONCLUSIVE", pages: pages.size, evidence: @out, tracked: tracked, stale: stale }
    ensure
      browser&.quit unless @browser
      stop_server
    end

    private

    def new_browser
      require "ferrum"
      Ferrum::Browser.new(headless: true, timeout: 60, process_timeout: 60,
                          browser_options: { "host-resolver-rules" => "MAP #{@domain} 127.0.0.1, MAP *.#{@domain} 127.0.0.1" })
    end

    def start_server
      raise ArgumentError, "Rails capture is prohibited on vm23" if ProductionHost.detected?

      port = TCPServer.open("127.0.0.1", 0) { |socket| socket.addr[1] }
      log = File.join(@out, "server.log")
      @pid = Process.spawn({ "RAILS_ENV" => "development" }, "bin/rails", "server", "-p", port.to_s, "-b", "127.0.0.1",
                           "-P", File.join(@out, "server.pid"), chdir: @app_dir, pgroup: true, out: log, err: log)
      deadline = Time.now + 120
      until up?(port)
        raise ArgumentError, "RAILS/#{@app} development server did not answer /up; see #{log}" if Time.now > deadline

        sleep 0.5
      end
      port
    end

    def up?(port)
      Net::HTTP.start("127.0.0.1", port, open_timeout: 1, read_timeout: 5) { |http| http.get("/up").code.to_i < 500 }
    rescue SystemCallError, Net::OpenTimeout, Net::ReadTimeout, EOFError
      false
    end

    def stop_server
      return unless @pid

      Process.kill("TERM", -@pid)
      Process.wait(@pid)
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    ensure
      @pid = nil
    end

    def crawl(browser, port)
      queue = @hosts.map { |host| "http://#{host}:#{port}/" }
      seen = {}
      pages = []
      until queue.empty? || pages.size >= @limit
        url = next_url(queue, pages)
        shape = self.class.shape(url)
        next if seen[shape]

        seen[shape] = true
        page = capture(browser, url)
        next unless page

        final = self.class.shape(page[:final_url])
        next if pages.any? { |known| known[:shape] == final }

        seen[final] = true
        pages << page.merge(shape: final)
        @io.puts "capture: #{pages.size} #{final} status #{page[:status]}"
        page[:links].each do |link|
          next unless self.class.same_site?(link, @domain)

          link = local(link, port)
          queue << link unless seen[self.class.shape(link)]
        end
      end
      pages
    end

    # Every front page first, then paths no host has shown yet, then the
    # least visited host, then discovery order.
    def next_url(queue, pages)
      visits = pages.map { |page| URI(page[:final_url]).host }.tally
      shown = pages.map { |page| URI(page[:final_url]).path }
      index = queue.each_with_index.min_by do |url, position|
        uri = URI(url)
        [uri.path.split("/").reject(&:empty?).size, shown.include?(uri.path) ? 1 : 0, visits.fetch(uri.host, 0), position]
      end.last
      queue.delete_at(index)
    end

    # The site writes absolute links for production; the crawl stays on the
    # development server, without query or fragment.
    def local(link, port)
      uri = URI(link)
      URI::HTTP.build(host: uri.host, port:, path: uri.path.empty? ? "/" : uri.path).to_s
    end

    def visit(browser, url, width, height, mobile, theme)
      page = browser.create_page
      page.command("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile:)
      page.command("Emulation.setEmulatedMedia", features: [{ name: "prefers-reduced-motion", value: "reduce" },
                                                            { name: "prefers-color-scheme", value: theme }])
      page.go_to(url)
      settle(page)
      page.evaluate("document.documentElement.setAttribute('data-theme', '#{theme}')")
      page
    end

    def settle(page)
      page.network.wait_for_idle(timeout: 10)
    rescue StandardError
      nil
    end

    def capture(browser, url)
      first = visit(browser, url, 390, 844, true, "dark")
      status = first.network.status
      final_url = first.current_url
      links = Array(first.evaluate(LINKS_JS))
      slug = self.class.slug(@app, final_url)
      tracked = File.join("RAILS", "screenshot_#{slug}.png")
      first.screenshot(path: File.join(@root, tracked))
      first.close
      views = VIEWS.to_h { |view, spec| [view, capture_view(browser, final_url, slug, view, *spec)] }
      { url: final_url, final_url:, status:, slug:, tracked:, links:, views: }
    rescue StandardError => e
      @io.puts "capture: #{url} failed #{e.class}: #{e.message}"
      nil
    end

    def capture_view(browser, url, slug, view, width, height, mobile, theme)
      page = visit(browser, url, width, height, mobile, theme)
      consent = page.evaluate(CONSENT_JS)
      sleep 0.6
      slices = [page.evaluate(SCROLLER_JS).to_i, 1].max
      ledger = File.join(@out, "#{slug}-#{view}.json")
      File.write(ledger, page.evaluate(LEDGER_JS))
      shots = [slices, MAX_SLICES].min.times.map do |index|
        page.evaluate("window.__scroller && (window.__scroller.scrollTop = window.__scroller.clientHeight * #{index})")
        sleep 0.3
        File.join(@out, "#{slug}-#{view}-#{index + 1}.png").tap { |file| page.screenshot(path: file) }
      end
      page.close
      { consent_rejected: consent, screens: slices, captured: shots.size, ledger:, shots: }
    end

    # Each view's first screen across every page, and across each host, so
    # shared chrome lands crisp and drift ghosts.
    def layer(pages)
      groups = { "all" => pages }.merge(pages.group_by { |page| URI(page[:final_url]).host })
      groups.select { |_, members| members.size >= 2 }.flat_map do |name, members|
        VIEWS.keys.map do |view|
          prefix = File.join(@out, "onion-#{name.tr('.', '_')}-#{view}")
          Onion.compose(members.map { |page| page[:views].fetch(view)[:shots].first }, prefix)
            .merge(group: name, view:, layers: members.size)
        end
      end
    end

    def write_manifest(pages, onions)
      File.join(@out, "manifest.json").tap do |file|
        File.write(file, JSON.pretty_generate(app: @app, domain: @domain, captured_at: Time.now.utc.iso8601,
                                              views: VIEWS, pages:, onions:))
        File.write(File.join(@out, "council.md"), brief(pages, onions))
      end
    end

    def brief(pages, onions)
      <<~TEXT
        # Screen council: RAILS/#{@app}

        Evidence: #{pages.size} route shapes crawled from #{@domain}, #{VIEWS.size} views each
        (#{VIEWS.keys.join(', ')}), every screen of the inner scroller, after the consent choice
        "#{CONSENT}". manifest.json lists every file; each view has a pixel ledger (*.json) with text
        boxes, fonts, WCAG contrast, targets under 44px, clipped text, uncontained overflow and landmarks.
        onion-*-onion.png stacks one view's first screen across pages at 1/N opacity; onion-*-spread.png is
        black where they agree and bright where they differ.

        Members, one each, distinct models or agents with recorded labels:
        #{Perception::SCREEN_ROLES.map { |role| "- #{role}" }.join("\n")}

        Laws: #{LAWS.join(', ')}; read MASTER/constitution.yml and `master law ID` for each.

        Critique: cite the page, view, screen and pixel box or ledger entry for every finding. A finding
        without a measurement is an opinion; mark it so. Separate meaning (what the page says and promises),
        perception (hierarchy, alignment, rhythm, contrast) and consistency across pages (onion skins).
        Propose candidates as the smallest source change, with deletion and reuse considered first.

        Ballots: each member votes KEEP, REJECT or INCONCLUSIVE with a reason on every candidate, then
        `master council-tally BALLOTS.json`. A candidate qualifies with two KEEP and no REJECT; abstention
        is not consent. Apply only what qualifies, recapture, and compare before and after.
      TEXT
    end
  end
end
