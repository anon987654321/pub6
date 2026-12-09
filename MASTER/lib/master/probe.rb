# frozen_string_literal: true

require "json"
require "uri"
require_relative "../../tools/rails/operator/capture"

module Master
  # Measures elements on a locally served page: box, computed values, contrast
  # against the ground a reader sees, and every authored rule that sets each
  # property, in cascade order, with its stylesheet line and likely source.
  # The answer to "which rule does this?" comes from the browser, not from
  # reading stylesheets. Deterministic; no model runs here.
  class Probe
    PROPERTIES = %w[display position width overflow-wrap hyphens color background-color font-size line-height
                    grid-template-columns grid-auto-columns text-align padding margin].freeze

    MEASURE_JS = <<~JS
      ((selector) => {
        #{RailsCapture::COLOR_JS}
        return [...document.querySelectorAll(selector)].slice(0, 3).map((el) => {
          const r = el.getBoundingClientRect(), s = getComputedStyle(el);
          return { text: (el.innerText || "").trim().replace(/\\s+/g, " ").slice(0, 60),
            box: [r.left, r.top, r.width, r.height].map(Math.round),
            ground: __rgb(__ground(el)), contrast: __contrast(el),
            computed: Object.fromEntries(#{PROPERTIES.to_json}.map((p) => [p, s.getPropertyValue(p)])) };
        });
      })
    JS

    # Probes stay on this machine: a named host and its subdomains resolve to
    # 127.0.0.1, so a probe can never measure a production server.
    def self.resolver_rules(url)
      host = URI(url).host.to_s
      return nil if host.empty? || host == "localhost" || host.match?(/\A127\./)

      apex = host.split(".").last(2).join(".")
      "MAP #{apex} 127.0.0.1, MAP *.#{apex} 127.0.0.1"
    end

    # Lines in the app's and the shared stylesheets that carry this selector.
    def self.source_hints(root, selector, limit: 3)
      needle = selector.split(",").first.to_s.strip.gsub(/\s+/, " ")
      return [] unless needle.match?(/[.#\[]|\A[a-z]/i) && !needle.start_with?("*")

      stylesheets(root).lazy.flat_map do |path, lines|
        lines.each_with_index.filter_map { |line, index| "#{path}:#{index + 1}" if line.include?(needle) }
      end.first(limit)
    end

    def self.stylesheets(root)
      (@stylesheets ||= {})[root] ||= Dir[File.join(root, "RAILS", "*", "{app,engines}", "**", "*.scss")].sort.to_h do |path|
        [path.delete_prefix("#{root}/"), File.readlines(path).map { |line| line.gsub(/\s+/, " ") }]
      end
    end

    def initialize(root:, url:, selectors:, width: 390, theme: "dark", browser: nil)
      raise ArgumentError, "probe is prohibited on vm23" if ProductionHost.detected?
      raise ArgumentError, "probe needs a URL and at least one selector" if url.to_s.empty? || selectors.empty?
      raise ArgumentError, "theme is dark or light" unless %w[dark light].include?(theme)

      @root = root
      @url = url
      @selectors = selectors
      @width = width
      @theme = theme
      @browser = browser
    end

    def run
      browser = @browser || new_browser
      page = open_page(browser)
      @selectors.to_h { |selector| [selector, measure(page, selector)] }
    ensure
      browser&.quit unless @browser
    end

    private

    def new_browser
      require "ferrum"
      options = {}
      rules = self.class.resolver_rules(@url)
      options["host-resolver-rules"] = rules if rules
      # The window is only a host: the viewport is emulated below, because
      # headless Chrome keeps windows at least about 500 pixels wide.
      Ferrum::Browser.new(headless: true, timeout: 60, window_size: [[@width, 800].max, 900], browser_options: options)
    end

    def open_page(browser)
      page = browser.create_page
      page.command("Emulation.setDeviceMetricsOverride", width: @width, height: @width < 800 ? 844 : 800,
                                                         deviceScaleFactor: 1, mobile: @width < 800)
      page.command("Emulation.setEmulatedMedia", features: [{ name: "prefers-color-scheme", value: @theme },
                                                            { name: "prefers-reduced-motion", value: "reduce" }])
      @sheets = {}
      page.on("CSS.styleSheetAdded") { |params| header = params["header"]; @sheets[header["styleSheetId"]] = header["sourceURL"] }
      page.go_to(@url)
      page.evaluate("document.documentElement.setAttribute('data-theme', '#{@theme}')")
      page.command("DOM.enable")
      page.command("CSS.enable")
      page
    end

    def measure(page, selector)
      elements = Array(page.evaluate("(#{MEASURE_JS})(#{selector.to_json})"))
      root = page.command("DOM.getDocument", depth: 0).dig("root", "nodeId")
      ids = page.command("DOM.querySelectorAll", nodeId: root, selector:).fetch("nodeIds").first(elements.size)
      elements.zip(ids).map { |element, id| element.merge("rules" => rules(page, id)) }
    end

    # Authored declarations of the probed properties, lowest precedence first.
    def rules(page, node_id)
      matched = page.command("CSS.getMatchedStylesForNode", nodeId: node_id).fetch("matchedCSSRules", [])
      matched.filter_map do |match|
        rule = match.fetch("rule")
        next unless rule["origin"] == "regular"

        declared = rule.dig("style", "cssProperties").to_a
                       .select { |prop| PROPERTIES.include?(prop["name"]) && prop["text"] && !prop["disabled"] }
        next if declared.empty?

        selector = rule.dig("selectorList", "text").to_s
        line = rule.dig("style", "range", "startLine")
        { "selector" => selector, "sheet" => [@sheets[rule["styleSheetId"]], line && (line + 1)].compact.join(":"),
          "declarations" => declared.map { |prop| "#{prop['name']}: #{prop['value']}" },
          "sources" => self.class.source_hints(@root, selector) }
      end
    end
  end
end
