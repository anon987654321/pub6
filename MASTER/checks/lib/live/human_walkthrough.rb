# frozen_string_literal: true

require "net/http"
require_relative "../../../lib/master/deploy_inventory"
require_relative "../../support/check_result"
require_relative "../../../lib/master/production_host"

module Deploy
  class HumanWalkthroughCheck
    ROOT = File.expand_path("../../../..", __dir__)
    RAILS_ROOT = File.join(ROOT, "RAILS")

    # Labels may appear as English literals *or* i18n keys (default_locale :nb).
    APP_FILES = {
      "amber" => {
        layout: "app/views/layouts/application.html.erb",
        home: "app/views/home/index.html.erb",
        nav_partials: ["app/views/shared/_sidebar_nav.html.erb"],
        nav: [
          [/Sign\s*in|t\(["']nav\.sign_in["']\)|t\(["']auth\.sign_in["']\)/i, "Sign in"],
          [/Sign\s*up|t\(["']nav\.sign_up["']\)|t\(["']auth\.create_account["']\)/i, "Sign up"],
        ],
      },
      "brgen" => {
        layout: "app/views/layouts/application.html.erb",
        home: "app/views/home/index.html.erb",
        # _tab_bar.html.erb was listed here and has never existed in this tree;
        # read_app_file returns "" for a missing file, so the list has been one
        # third decorative. It is gone, and missing entries now fail rather than
        # read as an empty file — see verify_listed_partials!. _ai_nav_link and
        # the layout are both reached by resolve_rendered_partials now, so the
        # list is empty rather than restating them.
        nav_partials: [],
        nav: [
          [/Home|t\(["']nav\.home["']\)/i, "Home"],
          [/Explore|t\(["']nav\.explore["']\)/i, "Explore"],
          [/Search|t\(["']nav\.search["']\)/i, "Search"],
          [/Sign\s*in|t\(["']nav\.sign_in["']\)|t\(["']auth\.sign_in["']\)/i, "Sign in"],
        ],
        # Mobile tab aria: either English literal or t("nav.*")
        mobile_tabs: [
          /aria:\s*\{[^}]*\blabel:\s*["']Home["']|t\(["']nav\.home["']\)/i,
          /aria:\s*\{[^}]*\blabel:\s*["']Explore[^"']*["']|t\(["']nav\.explore["']\)|t\(["']nav\.communities["']\)/i,
          /aria:\s*\{[^}]*\blabel:\s*["']Messages["']|t\(["']nav\.messages["']\)/i,
          /aria:\s*\{[^}]*\blabel:\s*["']Nearby["']|t\(["']nav\.nearby["']\)/i,
          # a11y, not nav: the AI link is shared between the desktop rail and
          # the mobile tab bar, and it labels itself out of the a11y namespace.
          /AI\s*assistant|t\(["'](?:nav|a11y)\.ai_assistant["']\)/i,
        ],
      },
      "bsdports" => {
        layout: "app/views/layouts/application.html.erb",
        home: "app/views/ports/index.html.erb",
        nav: [
          [/Ports|t\(["']nav\.ports["']\)/i, "Ports"],
          [/Categories|t\(["']nav\.categories["']\)/i, "Categories"],
          [/Maintainers|t\(["']nav\.maintainers["']\)/i, "Maintainers"],
          [/Sign\s*in|t\(["']nav\.sign_in["']\)|t\(["']auth\.sign_in["']\)/i, "Sign in"],
        ],
      },
    }.freeze

    # rails_root: is what makes the source half testable. Every check here is a
    # marker read out of a view, and a marker list nothing can be shown to fail
    # against is the decorative _tab_bar.html.erb entry all over again.
    def self.run(rails_root: RAILS_ROOT)
      new(rails_root:).run
    end

    def initialize(rails_root: RAILS_ROOT)
      @rails_root = rails_root
    end

    def run
      result = CheckResult.new
      # The walkthrough reads Rails views, so it walks the apps APP_FILES maps.
      # The three shared apps own these visitor navigation contracts. The
      # fleet crawl separately exercises the standalone applications.
      apps = Inventory.new(root: File.dirname(@rails_root)).apps.select { |app| APP_FILES.key?(app.name) }
      return result.incomplete!("no shared visitor applications in inventory") if apps.empty?

      missing = APP_FILES.keys - apps.map(&:name)
      result.incomplete!("visitor apps missing from inventory: #{missing.join(', ')}") unless missing.empty?
      apps.each do |app|
        source_checks(result, app)
        live_checks(result, app)
      rescue RuntimeError, SystemCallError => error
        result.errored!("#{app.name}: #{error.class}: #{error.message}")
      end
      result
    end

    private

    # A layout and every partial its own views/layouts and views/shared hold.
    # Which file a piece of chrome sits in is an organisation decision; this
    # check is about whether the chrome exists. source_checks has already read
    # the layout through read_required_app_file!, so it is passed in rather
    # than read again behind a rescue that turned an unreadable file into "".
    def layout_with_partials(app, layout)
      root = File.join(@rails_root, app.name)

      layout + Dir.glob(File.join(root, "app/views/{layouts,shared}/_*.erb"))
                  .map { |partial| File.read(partial) }.join
    end

    def read_required_app_file!(app, relative)
      path = File.join(@rails_root, app, relative)
      raise "#{app}: required walkthrough file missing: #{relative}" unless File.file?(path)

      File.read(path)
    rescue StandardError => e
      raise "#{app}: required walkthrough file unreadable: #{relative}: #{e.class}: #{e.message}"
    end

    def read_app_file(app, relative)
      path = File.join(@rails_root, app, relative)
      File.file?(path) ? File.read(path) : ""
    end

    # Partials the layout and home page render, resolved out of their source
    # rather than listed by hand.
    #
    # The hand-list was a second inventory of the chrome, and it could only ever
    # go stale in the direction of passing: splitting brgen's layout moved the
    # mobile tab bar and its sheet into shared/_mobile_chrome, and four of the
    # five mobile-tab markers were still found in the layout while the fifth was
    # not — a check reporting one missing label for a page that had lost none of
    # them. The blindness is the same shape as the four scanners that stopped
    # seeing 57 views when the verticals became engines.
    #
    # Two levels, and the second is the chrome's own.
    #
    # One level was not enough for the reason above: the layout renders
    # _mobile_chrome, and _mobile_chrome renders _ai_nav_link, so the AI tab sat
    # two hops out and the check reported a missing label for a tab bar that has
    # it. That is the same false negative the note above describes, one hop
    # further along — the chrome moved, and the check followed it only as far as
    # the first move.
    #
    # It stops at two, and the bound is what keeps the check meaningful: a
    # partial the layout renders IS the frame, and a partial that frame renders
    # is still the frame. Anything below that is a component the page happens to
    # contain, and finding a marker there is not evidence the chrome carries it.
    RENDER_CALL = /render(?:\s+partial:)?\s+"([a-z0-9_]+(?:\/[a-z0-9_]+)+)"/

    PARTIAL_DEPTH = 2

    def resolve_rendered_partials(app, sources)
      seen = []
      frontier = sources
      PARTIAL_DEPTH.times do
        found = frontier.join("\n").scan(RENDER_CALL).flatten.uniq.filter_map do |name|
          dir, base = File.split(name)

          rel = "app/views/#{dir}/_#{base}.html.erb"
          rel if File.file?(File.join(@rails_root, app, rel))
        end
        fresh = found - seen
        break if fresh.empty?

        seen.concat(fresh)
        frontier = fresh.map { |rel| read_app_file(app, rel) }
      end
      seen
    end

    # A listed path that does not exist reads as an empty file, which is a check
    # that cannot fail. Say so instead.
    def verify_listed_partials!(result, app, paths)
      paths.reject { |rel| File.file?(File.join(@rails_root, app, rel)) }.each do |rel|
        result.fail("#{app}: nav_partials names #{rel}, which does not exist")
      end
    end

    def source_checks(result, app)
      files = APP_FILES.fetch(app.name)
      layout = read_required_app_file!(app.name, files.fetch(:layout))
      home = read_required_app_file!(app.name, files.fetch(:home))
      listed = files.fetch(:nav_partials, [])
      verify_listed_partials!(result, app.name, listed)
      partials = (listed + resolve_rendered_partials(app.name, [layout, home])).uniq
      nav_source = ([layout, home] + partials.map { |path| read_app_file(app.name, path) }).join("\n")

      result.fail("#{app.name}: layout needs skip link to main content") unless layout.include?('href="#main-content"')
      result.fail("#{app.name}: layout needs main-content landmark") unless layout.include?('id="main-content"')
      result.fail("#{app.name}: home needs data-visitor-orientation marker") unless home.include?("data-visitor-orientation")

      files.fetch(:nav).each do |pattern, label|
        result.fail("#{app.name}: primary visitor nav missing #{label}") unless nav_source.match?(pattern)
      end
      result.checked!(3 + files.fetch(:nav).length)

      return unless app.name == "brgen"

      # layout_with_partials, not layout: brgen's sidebar lives in
      # layouts/_sidebar.html.erb, and the search form with it.
      unless layout_with_partials(app, layout).include?("global_search_path")
        result.fail("brgen: sidebar search must submit to global_search_path")
      end

      Array(files[:mobile_tabs]).each_with_index do |pat, i|
        result.fail("brgen: mobile tab missing aria/i18n marker ##{i + 1}") unless nav_source.match?(pat)
      end
      result.checked!(1 + Array(files[:mobile_tabs]).size)
    end

    def nokogiri_available?
      return @nokogiri_available if defined?(@nokogiri_available)

      require "nokogiri"
      @nokogiri_available = true
    rescue LoadError
      @nokogiri_available = false
    end

    def live_checks(result, app)
      html = visitor_html(result, app)
      return unless html

      ["Exception", "Routing Error"].each do |bad|
        result.fail("#{app.name}: visitor saw #{bad}") if html.include?(bad)
      end
      result.checked!(3)

      unless nokogiri_available?
        result.incomplete!("#{app.name}: live HTML structure checks not run (nokogiri unavailable)")
        return
      end

      live_dom_checks(result, app, html)
    rescue Errno::ECONNREFUSED
      result.incomplete!("#{app.name}: live walkthrough not run; port #{app.port} closed")
    rescue IOError, SystemCallError, Timeout::Error, Net::HTTPBadResponse => error
      result.errored!("#{app.name}: #{error.class}: #{error.message}")
    end

    # Fetch the rendered front page; a redirect or HTTP failure already
    # completes the result and yields no HTML.
    def visitor_html(result, app)
      client = Net::HTTP.new("127.0.0.1", app.port, nil)
      client.open_timeout = 2
      client.read_timeout = 5
      client.write_timeout = 5
      response = client.get("/", "Host" => app.domain)
      if response.code.to_i.between?(300, 399)
        result.incomplete!("#{app.name}: visitor redirected; destination DOM not measured")
        return nil
      end
      unless response.code.to_i.between?(200, 299)
        result.fail("#{app.name}: visitor reached HTTP #{response.code} at /")
        return nil
      end

      response.body.to_s
    end

    def live_dom_checks(result, app, html)
      doc = Nokogiri::HTML5(html)
      result.fail("#{app.name}: rendered page missing title") if doc.at("title")&.text.to_s.strip.empty?
      result.fail("#{app.name}: rendered page missing main landmark") unless doc.at("main") || html.match?(/id=["']main-content["']|id=["']face["']/)
      result.fail("#{app.name}: rendered page missing primary navigation") unless doc.at("nav") || html.match?(/tab-bar|sidebar/)
      result.fail("#{app.name}: rendered page missing visible heading") unless doc.at("h1, h2")
      result.fail("#{app.name}: rendered page has too few navigable links") if doc.css("a[href]").size < 3

      doc.css('input[type="search"]').each do |input|
        next if input.ancestors("form").any?

        label = input["aria-label"] || input["placeholder"] || "unlabelled search"
        result.fail("#{app.name}: search input is not inside a form (#{label})")
      end
      result.checked!(5 + doc.css('input[type="search"]').size)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "walkthrough: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::HumanWalkthroughCheck.run
  exit({ passed: 0, inconclusive: 3, failed: 1, errored: 1 }.fetch(result.render("human_walkthrough: visitor checks passed")))
end
