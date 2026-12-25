# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "net/http"
require "socket"
require "tempfile"
require "time"
require "yaml"

module Master
    # Onion skin: N screenshots of one viewport at 1/N opacity each. What every
    # page shares lands crisp; what drifts ghosts. The spread map is black where
    # all layers agree and bright where they differ, amplified so a one-step
    # drift shows.
    module Onion
      AMPLIFY = 4

      module_function

      def compose(paths, prefix)
        raise ArgumentError, "an onion skin needs at least two layers" if paths.size < 2

        require "vips"
        images = paths.map { |path| rgb(Vips::Image.new_from_file(path)) }
        width = images.map(&:width).min
        height = images.map(&:height).min
        images = images.map { |image| image.crop(0, 0, width, height).cast(:float) }
        mean = images.reduce(:+) / images.size
        spread = images.map { |image| (image - mean).abs }.reduce(:+) / images.size
        onion = "#{prefix}-onion.png"
        spread_path = "#{prefix}-spread.png"
        mean.cast(:uchar).write_to_file(onion)
        (spread * AMPLIFY).cast(:uchar).write_to_file(spread_path)
        { onion:, spread: spread_path, size: [width, height], disagreement: (spread.avg * 100 / 255).round(2) }
      end

      def rgb(image)
        image = image.flatten(background: [0, 0, 0]) if image.has_alpha?
        image.bands < 3 ? image.colourspace(:srgb) : image.extract_band(0, n: 3)
      end
    end

  # Deterministic evidence for a perceptual council: no model runs here.
  # Boots one app's development server, crawls its public GET links from the
  # domain root and photographs every route shape as a visitor meets it.
  class RailsCapture
    SCREENSHOTS = "RAILS/test/screenshots".freeze
    VIEWS = {
      "mobile-dark" => [390, 844, true, "dark"], "mobile-light" => [390, 844, true, "light"],
      "desktop-dark" => [1280, 800, false, "dark"], "desktop-light" => [1280, 800, false, "light"]
    }.freeze
    # A long feed runs to twenty screens; eight hid most of brgen's front page.
    MAX_SLICES = 24
    SKIP = %r{/(?:logout|sign_?out|destroy|delete|rails/|cable|assets/|up\z)|\.(?:pdf|xml|json|rss|atom|csv|zip|txt|webmanifest)\z}i
    # Every name and address a page reaches, redirects included, is this
    # machine, so neither a capture nor a probe can measure a production server.
    LOCAL_ONLY = { "host-resolver-rules" => "MAP * 127.0.0.1" }.freeze
    CONSENT = "Avvis valgfrie"
    LAWS = %w[BRINGHURST RAMS NIELSEN REACH STRUNK_WHITE PROSE_COMPOSITION ENGLISH_FIRST].freeze

    # WCAG contrast against the ground a reader actually sees. Reads rgb() and
    # color(srgb ...) alike, composites translucent backgrounds down to the
    # first opaque one, and answers null (unknown, never a guess) when an image
    # or gradient lies under the text. Ancestors only: a sibling layered behind
    # the text is not seen. Shared by the ledger and `master probe`.
    COLOR_JS = <<~JS
      const __rgba = (c) => { const m = (String(c).match(/-?[\\d.]+/g) || []).map(Number); if (m.length < 3) return null;
        const v = String(c).startsWith("color(") ? m.slice(0, 3).map(x => x * 255) : m.slice(0, 3);
        return { r: v[0], g: v[1], b: v[2], a: m.length > 3 ? m[3] : 1 }; };
      const __over = (t, u) => ({ r: t.r * t.a + u.r * (1 - t.a), g: t.g * t.a + u.g * (1 - t.a), b: t.b * t.a + u.b * (1 - t.a), a: 1 });
      const __lum = (c) => { const f = v => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; };
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); };
      // A fixed or sticky band painted behind text it does not contain (brgen's
      // header is a sibling with pointer-events: none, so hit testing misses it).
      let __bands = null;
      const __band = (el) => { const r = el.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
        __bands = __bands || [...document.querySelectorAll("body *")].filter((n) => ["fixed", "sticky"].includes(getComputedStyle(n).position));
        return __bands.filter((n) => !n.contains(el) && !el.contains(n)).reverse().find((n) => { const b = n.getBoundingClientRect();
          const c = __rgba(getComputedStyle(n).backgroundColor);
          return c && c.a >= 0.999 && x >= b.left && x <= b.right && y >= b.top && y <= b.bottom; }); };
      const __ground = (el) => { const layers = [];
        for (let n = el; n; n = n.parentElement) { const s = getComputedStyle(n);
          if (s.backgroundImage && s.backgroundImage !== "none") return null;
          const c = __rgba(s.backgroundColor);
          if (c && c.a >= 0.999 && (n === document.body || n === document.documentElement)) {
            const band = __band(el); if (band) { layers.push(__rgba(getComputedStyle(band).backgroundColor)); break; } }
          if (c && c.a > 0) { layers.push(c); if (c.a >= 0.999) break; } }
        let base = { r: 255, g: 255, b: 255, a: 1 };
        for (let i = layers.length - 1; i >= 0; i--) base = __over(layers[i], base);
        return base; };
      const __rgb = (c) => c ? `rgb(${Math.round(c.r)}, ${Math.round(c.g)}, ${Math.round(c.b)})` : "unknown";
      const __contrast = (el) => { const g = __ground(el), f = __rgba(getComputedStyle(el).color); if (!g || !f) return null;
        const x = __lum(__over(f, g)), y = __lum(g);
        return Math.round(((Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)) * 100) / 100; };
    JS

    # The pixel ledger: every visible text run with its box, font and WCAG
    # contrast; every interactive target and whether it is under 44px; text
    # clipped by its box; overflow nothing contains; landmarks and headings;
    # ids used more than once.
    LEDGER_JS = <<~JS
      (() => {
        #{COLOR_JS}
        const W = innerWidth, out = { viewport: [W, innerHeight], lang: document.documentElement.lang,
          title: document.title, text: [], targets: [], clipped: [], overflow_x: [], landmarks: [], duplicate_ids: [] };
        const visible = (el) => { const s = getComputedStyle(el), r = el.getBoundingClientRect();
          return s.visibility !== "hidden" && s.display !== "none" && +s.opacity > 0.05 && r.width > 0 && r.height > 0; };
        const path = (el) => { const p = []; for (let n = el; n && n !== document.body && p.length < 4; n = n.parentElement)
          p.unshift(n.tagName.toLowerCase() + (n.id ? "#" + n.id : "") + (n.classList[0] ? "." + n.classList[0] : "")); return p.join(">"); };
        const box = (r) => [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)];
        // Text under an open modal's backdrop is dimmed by a layer no ancestor
        // carries; it is recorded as behind the modal, never as a contrast failure.
        const modal = [...document.querySelectorAll("dialog:modal, [role=dialog][aria-modal=true]")].find(visible);
        out.modal = modal ? path(modal) : null;
        document.querySelectorAll("body *").forEach((el) => {
          if (!visible(el)) return;
          const s = getComputedStyle(el), r = el.getBoundingClientRect();
          const own = [...el.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join("").trim();
          const behind = !!modal && !modal.contains(el);
          if (own) out.text.push({ el: path(el), text: own.slice(0, 80), box: box(r),
            font: `${s.fontWeight} ${s.fontSize}/${s.lineHeight} ${s.fontFamily.split(",")[0]}`,
            color: s.color, bg: behind ? "behind modal" : __rgb(__ground(el)), contrast: behind ? null : __contrast(el),
            align: s.textAlign, ...(behind ? { behind_modal: true } : {}) });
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
        const ids = {};
        document.querySelectorAll("[id]").forEach((el) => { ids[el.id] = (ids[el.id] || 0) + 1; });
        out.duplicate_ids = Object.entries(ids).filter(([, n]) => n > 1).map(([id, count]) => ({ id, count }));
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

    # A first-visit modal (brgen's welcome guide) is fixed over every screen,
    # so the page beneath was never photographed. It is closed through its own
    # control: the one labelled to close or skip, else its first button.
    MODAL_JS = <<~JS
      (() => { const m = [...document.querySelectorAll("dialog:modal, [role=dialog][aria-modal=true]")]
          .find((n) => n.getClientRects().length && getComputedStyle(n).visibility !== "hidden");
        if (!m) return false;
        const buttons = [...m.querySelectorAll("button, [role=button]")];
        const close = buttons.find((b) => /lukk|close|hopp over|skip|avvis|dismiss|×/i.test((b.getAttribute("aria-label") || "") + " " + b.innerText)) || buttons[0];
        if (!close) return false; close.click(); return true; })()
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
      raise ArgumentError, "Rails capture is prohibited on vm23" if ProductionHost.detected?
      unless @browser || ENV["MASTER_BROWSER_ISOLATED"] == "1"
        raise ArgumentError, "Rails capture requires a network-isolated development host"
      end

      FileUtils.mkdir_p(@out)
      FileUtils.mkdir_p(File.join(@root, SCREENSHOTS))
      fresh_assets unless @server
      port = @server ? @server.port : start_server
      browser = @browser || new_browser
      pages = crawl(browser, port)
      dedupe(pages)
      onions = layer(pages)
      manifest = write_manifest(pages, onions)
      tracked = pages.filter_map { |page| page[:tracked] }
      stale = stale_screenshots(tracked)
      complete = @complete && pages.any?
      stale.each { |file| File.delete(File.join(@root, file)) } if complete
      record_capture(manifest, pages, complete)
      { status: complete ? "PASS" : "INCONCLUSIVE", pages: pages.size, evidence: @out, tracked: tracked, stale: stale, removed: complete }
    ensure
      browser&.quit unless @browser
      stop_server
    end

    def stale_screenshots(tracked)
      # The operator's rule: a screenshot capture no longer makes is deleted,
      # not left to describe a page as it used to be. Only a crawl that reached
      # every route without a failure can tell obsolete from unvisited, and
      # only for names this capture makes (app, then host): a screenshot under
      # another scheme shows a page the anonymous crawl may never reach.
      ours = @hosts.map { |host| self.class.slug(@app, "http://#{host}/") }
      Dir[File.join(@root, SCREENSHOTS, "screenshot_#{@app}_*.png")].map { |f| f.delete_prefix("#{@root}/") }
         .select { |f| ours.any? { |slug| File.basename(f, ".png").start_with?("screenshot_#{slug}") } } - tracked
    end

    def record_capture(manifest, pages, complete)
      @ledger.record(tool: "perceptual_capture", target: "RAILS/#{@app}", ok: complete,
                     after: Digest::SHA256.file(manifest).hexdigest,
                     output: "#{complete ? 'complete' : 'incomplete'} crawl, #{pages.size} route shapes, #{VIEWS.size} views each, evidence #{@out.delete_prefix("#{@root}/")}")
    end

    # Compiled stylesheets older than any source would photograph the page as it
    # was before the change under review, so they are rebuilt first.
    def self.stale_assets?(built, sources)
      sources.any? { |path| built.nil? || File.mtime(path) > built }
    end

    # Source comments that record an operator's decision: "(operator, 2026-09-25: ...)".
    DECISION = /operator(?: decision)?[,:]?\s*\(?(\d{4}-\d{2}-\d{2})/i

    def self.decisions(root, app)
      dirs = [File.join(root, "RAILS", app), File.join(root, "RAILS", "__shared")]
      files = dirs.flat_map { |dir| Dir[File.join(dir, "{app,engines,config}", "**", "*.{scss,erb,rb,js,yml}")] }
      files.sort.flat_map do |path|
        relative = path.delete_prefix("#{root}/")
        next [] if relative.split("/").intersect?(%w[test tmp])

        File.foreach(path).with_index(1).filter_map do |line, number|
          "#{relative}:#{number}: #{line.strip}" if line.match?(DECISION)
        end
      end
    end

    private

    def fresh_assets
      raise ArgumentError, "Rails capture is prohibited on vm23" if ProductionHost.detected?

      # The MASTER face serves its own assets and has no Sass pipeline.
      return unless sass_pipeline?

      built = Dir[File.join(@app_dir, "app", "assets", "builds", "*.css")].map { |path| File.mtime(path) }.min
      sources = Dir[File.join(@app_dir, "{app,engines}", "**", "*.{scss,sass}"),
                    File.join(@root, "RAILS", "__shared", "app", "**", "*.{scss,sass}")]
      return unless self.class.stale_assets?(built, sources)

      log = File.join(@out, "assets.log")
      @io.puts "capture: stylesheets changed since the last build; rebuilding"
      ok = system({ "RAILS_ENV" => "development" }, "bin/rails", "dartsass:build", chdir: @app_dir, out: log, err: log)
      raise ArgumentError, "RAILS/#{@app} stylesheet build failed; see #{log}" unless ok
    end

    def sass_pipeline?
      lock = File.join(@app_dir, "Gemfile.lock")
      File.file?(lock) && File.foreach(lock).any? { |line| line.match?(/^    dartsass-rails \(/) }
    end

    def new_browser
      require "ferrum"
      Ferrum::Browser.new(headless: true, timeout: 60, process_timeout: 60,
                          browser_options: LOCAL_ONLY)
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
      Net::HTTP.start("127.0.0.1", port, open_timeout: 1, read_timeout: 5) { |http| http.get("/up").code.to_i == 200 }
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
      @complete = true
      until queue.empty? || pages.size >= @limit
        url = next_url(queue, pages)
        shape = self.class.shape(url)
        next if seen[shape]

        seen[shape] = true
        page = capture(browser, url)
        unless page
          @complete = false
          next
        end

        final = self.class.shape(page[:final_url])
        next if pages.any? { |known| known[:shape] == final }

        seen[final] = true
        pages << page.merge(shape: final)
        @io.puts "capture: #{pages.size} #{final} status #{page[:status]}"
        enqueue_links(queue, seen, page[:links], port)
      end
      @complete &&= queue.all? { |url| seen[self.class.shape(url)] }
      pages
    end

    def enqueue_links(queue, seen, links, port)
      links.each do |link|
        next unless self.class.same_site?(link, @domain)

        link = local(link, port)
        queue << link unless seen[self.class.shape(link)]
      end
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
      validate_navigation!(page, url)
      settle(page)
      validate_navigation!(page, url)
      page.evaluate("document.documentElement.setAttribute('data-theme', '#{theme}')")
      page
    rescue StandardError
      page&.close
      raise
    end

    def validate_navigation!(page, url)
      final = URI(page.url)
      expected = URI(url)
      unless final.scheme == "http" && final.port == expected.port && @hosts.include?(final.host) &&
             self.class.same_site?(final.to_s, @domain) && final.userinfo.nil?
        raise ArgumentError, "capture left its local development origin"
      end
      raise ArgumentError, "capture HTTP status #{page.network.status.inspect}" unless page.network.status == 200
    end

    def settle(page)
      page.network.wait_for_idle(timeout: 10)
    rescue StandardError
      nil
    end

    def capture(browser, url)
      first = visit(browser, url, 390, 844, true, "dark")
      status = first.network.status
      final_url = first.url
      links = Array(first.evaluate(LINKS_JS))
      slug = self.class.slug(@app, final_url)
      tracked = File.join(SCREENSHOTS, "screenshot_#{slug}.png")
      screenshot(first, File.join(@root, tracked))
      first.close
      first = nil
      views = VIEWS.to_h { |view, spec| [view, capture_view(browser, final_url, slug, view, *spec)] }
      { url: final_url, final_url:, status:, slug:, tracked:, links:, views: }
    rescue StandardError => e
      @io.puts "capture: #{url} failed #{e.class}: #{e.message}"
      nil
    ensure
      first&.close
    end

    def screenshot(page, path)
      page.screenshot(path: path)
      self.class.compress_png(path)
    end

    # Preserve the original unless compression saves space without changing
    # decoded samples, colour interpretation or embedded colour metadata.
    def self.compress_png(path)
      require "vips"
      original = Vips::Image.new_from_file(path)
      Tempfile.create(["capture-", ".png"], File.dirname(path)) do |temporary|
        original.pngsave(temporary.path, compression: 9, filter: :all)
        next false unless File.size(temporary.path) < File.size(path)

        candidate = Vips::Image.new_from_file(temporary.path)
        next false unless same_pixels?(original, candidate)

        File.chmod(File.stat(path).mode & 0o777, temporary.path)
        File.rename(temporary.path, path)
        true
      end
    end

    def self.same_pixels?(original, candidate)
      properties = %i[width height bands format interpretation xres yres]
      return false unless properties.all? { |property| original.public_send(property) == candidate.public_send(property) }

      # Compare all exposed image metadata, apart from loader bookkeeping.
      metadata = (original.get_fields | candidate.get_fields) - %w[filename vips-loader]
      return false unless metadata.all? do |field|
        original.get_typeof(field) == candidate.get_typeof(field) &&
          original.get(field) == candidate.get(field)
      end

      original.write_to_memory == candidate.write_to_memory
    end

    def capture_view(browser, url, slug, view, width, height, mobile, theme)
      page = visit(browser, url, width, height, mobile, theme)
      consent = page.evaluate(CONSENT_JS)
      sleep 0.6
      # Keep the first screen as a first visitor sees it, then close the modal
      # and photograph the page itself.
      modal = File.join(@out, "#{slug}-#{view}-modal.png")
      screenshot(page, modal) if page.evaluate("!!document.querySelector('dialog:modal, [role=dialog][aria-modal=true]')")
      sleep 0.4 if page.evaluate(MODAL_JS)
      slices = [page.evaluate(SCROLLER_JS).to_i, 1].max
      ledger = File.join(@out, "#{slug}-#{view}.json")
      File.write(ledger, page.evaluate(LEDGER_JS))
      # A screen is taken only where scrolling moved the page: once the
      # scroller stops short, every further shot repeats the last one.
      shots = []
      reached = nil
      [slices, MAX_SLICES].min.times do |index|
        top = page.evaluate("(s => s ? (s.scrollTop = s.clientHeight * #{index}, s.scrollTop) : 0)(window.__scroller)").to_f
        break if index.positive? && top == reached
        reached = top
        sleep 0.3
        shots << File.join(@out, "#{slug}-#{view}-#{index + 1}.png").tap { |file| screenshot(page, file) }
      end
      { consent_rejected: consent, modal: (modal if File.exist?(modal)), screens: slices, captured: shots.size, ledger:, shots: }
    ensure
      page&.close
    end

    # Near-identical published screenshots (an empty state reached by several
    # routes, a redirect to the same sign-in) are kept once: the later page is
    # recorded as a duplicate of the first and its file is not published.
    def dedupe(pages)
      seen = []
      pages.each do |page|
        file = File.join(@root, page[:tracked])
        next unless File.exist?(file)
        print = self.class.thumbprint(file)
        twin = seen.find { |other, sig| self.class.near?(sig, print) }
        if twin
          File.delete(file)
          page[:duplicate_of] = twin.first[:tracked]
          page[:tracked] = nil
        else
          seen << [page, print]
        end
      end
    end

    def self.thumbprint(file)
      require "vips"
      Onion.rgb(Vips::Image.new_from_file(file)).thumbnail_image(64, height: 64, size: :force)
    end

    # Mean absolute difference under one RGB level of 255 on a 64 px print.
    def self.near?(a, b) = (a - b).abs.avg < 1.0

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

    # Reuse only byte-identical screenshots of the same viewport and state.
    # Near matches suggest a comparison, never permission to skip a screen.
    # Retain every route, scroll position, ledger and original image.
    def review_plan(pages)
      groups = {}
      pages.each do |page|
        page.fetch(:views).each do |view, data|
          screens = data.fetch(:shots).each_with_index.map { |file, index| ["screen", index + 1, file] }
          screens << ["modal", nil, data[:modal]] if data[:modal]
          screens.each do |kind, screen, file|
            digest = Digest::SHA256.file(file).hexdigest
            key = [view, kind, digest]
            group = groups[key] ||= { view:, kind:, sha256: digest, representative: file, members: [] }
            group[:members] << { route: page.fetch(:shape), screen:, file:, ledger: data.fetch(:ledger) }
          end
        end
      end
      unique = groups.values
      near = near_first_screens(unique)
      { captures: unique.sum { |group| group[:members].size }, unique: unique.size,
        groups: unique, near_first_screens: near }
    end

    # Compare first-screen representatives only; the full scroll inventory can
    # be large. Exact matching above covers every captured scroll position.
    def near_first_screens(groups)
      seen = Hash.new { |hash, view| hash[view] = [] }
      groups.filter_map do |group|
        next unless group[:kind] == "screen" && group[:members].any? { |member| member[:screen] == 1 }

        file = group.fetch(:representative)
        print = self.class.thumbprint(file)
        candidates = seen[group.fetch(:view)]
        twin = candidates.find { |_, sig| self.class.near?(sig, print) }
        candidates << [file, print]
        { view: group.fetch(:view), first: twin.first, second: file } if twin
      end
    end

    def write_manifest(pages, onions)
      plan = review_plan(pages)
      File.join(@out, "manifest.json").tap do |file|
        File.write(file, JSON.pretty_generate(app: @app, domain: @domain, captured_at: Time.now.utc.iso8601,
                                              complete: @complete && pages.any?, views: VIEWS, pages:, onions:, review_plan: plan))
        @decisions = self.class.decisions(@root, @app)
        File.write(File.join(@out, "decisions.md"),
                   "# Operator decisions recorded in RAILS/#{@app} and __shared\n\n#{@decisions.map { |d| "- #{d}\n" }.join}")
        File.write(File.join(@out, "council.md"), brief(pages, onions, plan))
      end
    end

    def brief(pages, onions, plan)
      <<~TEXT
        # Screen council: RAILS/#{@app}

        Evidence: #{pages.size} route shapes crawled from #{@domain}, #{VIEWS.size} views each
        (#{VIEWS.keys.join(', ')}), every screen of the inner scroller, after the consent choice
        "#{CONSENT}". manifest.json lists every file; each view has a pixel ledger (*.json) with text
        boxes, fonts, WCAG contrast, targets under 44px, clipped text, uncontained overflow and landmarks.
        onion-*-onion.png stacks one view's first screen across pages at 1/N opacity; onion-*-spread.png is
        black where they agree and bright where they differ.
        The manifest review_plan groups #{plan[:captures]} captures into #{plan[:unique]} byte-identical representatives, keeping route, viewport,
        state, scroll and ledger. Reuse observations only within a group, read each route ledger, and inspect both near matches.

        Members, one each, distinct models or agents with recorded labels:
        #{Perception::SCREEN_ROLES.map { |role| "- #{role}" }.join("\n")}

        Laws: #{LAWS.join(', ')}; read MASTER/constitution.yml and `master law ID` for each.

        Critique: cite the page, view, screen and pixel box or ledger entry for every finding. A finding
        without a measurement is an opinion; mark it so. Separate meaning (what the page says and promises),
        perception (hierarchy, alignment, rhythm, contrast) and consistency across pages (onion skins).
        Propose candidates as the smallest source change, with deletion and reuse considered first.

        Cause: every candidate names the rule, template or source line that produces the defect, found by
        measurement (`master probe URL SELECTOR` prints the winning rules and their sources), not by
        reading. A candidate without a measured cause cannot qualify.

        Operator decisions: decisions.md lists the #{@decisions.size} decisions recorded in source for this
        app. A candidate that would reverse one is held for the operator, not voted on.

        Ballots: each member votes KEEP, REJECT or INCONCLUSIVE with a reason on every candidate, then
        `master council-tally BALLOTS.json`, candidates as {"ID": {"text": ..., "cause": ...}}. A candidate
        qualifies with a cause, two KEEP and no REJECT; abstention is not consent. Apply only what
        qualifies, recapture, and compare before and after.
      TEXT
    end
  end
end
