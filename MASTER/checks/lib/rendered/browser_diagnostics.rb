# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tmpdir"
require "time"
require "uri"

require "yaml"
require_relative "../../../lib/gap"
require_relative "../../support/check_result"
require_relative "../../support/pixel_match"
require_relative "../../support/capture_engine"
require_relative "../../support/geometry_probe"
require_relative "../../support/sweep_replay"

module Deploy
  # Browser-runtime evidence for the canonical RAILS surface inventory: one
  # clean guest navigation, runtime/network record and screenshot per declared
  # route/viewport, through the shared stdlib CDP client. Committed structural
  # snapshots stay authoritative; opted-in surfaces also compare against
  # separately approved PNG baselines, and no /fix or autofix run blesses one.
  class BrowserDiagnosticsCheck
    ROOT = File.expand_path("../../../..", __dir__).freeze

    DEFAULT_OUTPUT = File.join(Dir.tmpdir, "pub5-browser-diagnostics").freeze
    DEFAULT_SETTLE_MS = 500
    MAX_SETTLE_MS = 5_000
    HARD_HTTP_STATUS = 500
    CRITICAL_RESOURCE_TYPES = %w[Script Stylesheet].freeze
    VISUAL_BASELINE_DIR = File.join(ROOT, "MASTER", "checks", "data", "visual_baselines").freeze
    DEFAULT_PIXEL_DIFF_MAX_RATIO = "0.01".freeze
    CONSOLE_SEVERITY = { "error" => :soft, "warning" => :soft }.freeze
    PIXEL_STATUSES = %w[COMPARED REGRESSION DIMENSION_MISMATCH MISSING UNSUPPORTED].freeze

    def self.run = new.run

    def self.pixel_baseline_strict?(env = ENV)
      %w[1 true yes on].include?(env["CHECK_PIXEL_BASELINE_STRICT"].to_s.strip.downcase)
    end

    def self.pixel_diff_max_ratio(env = ENV)
      raw = env.fetch("CHECK_PIXEL_DIFF_MAX_RATIO", DEFAULT_PIXEL_DIFF_MAX_RATIO)
      number = Float(raw, exception: false)
      return number if number&.finite? && number.between?(0.0, 1.0)

      raise ArgumentError, "CHECK_PIXEL_DIFF_MAX_RATIO must be finite and between 0 and 1"
    end

    def self.visual_baseline_path(surface)
      return unless surface.pixel_snapshot

      File.join(VISUAL_BASELINE_DIR, "#{surface_slug(surface)}.png")
    end

    # One spelling for the screenshot and its approved baseline, so the two
    # names cannot drift apart.
    def self.surface_slug(surface)
      [surface.app, surface.label, surface.viewport].map { |part| part.to_s.gsub(/[^a-zA-Z0-9_-]+/, "_").sub(/\A_+/, "").sub(/_+\z/, "") }.join("-")
    end

    def self.grade(surface:, status:, console_messages:, http_failures:, request_failures:, browser_error: false)
      found = console_findings(console_messages) + document_findings(status, browser_error) +
              http_findings(surface, http_failures) + request_findings(surface, request_failures)
      { hard: severities(found, :hard), soft: severities(found, :soft) }
    end

    def self.severities(found, severity) = found.select { |_, level| level == severity }.map(&:first).uniq

    # An uncaught exception blocks; an ordinary console error or warning stays
    # soft until the live error budget is measured across the whole matrix.
    def self.console_findings(console_messages)
      Array(console_messages).filter_map do |message|
        level = message[:level].to_s
        text = [message[:source], message[:text], message[:url]].reject { |part| part.to_s.empty? }.join(": ")
        next if text.empty? || !CONSOLE_SEVERITY.key?(level)
        next ["uncaught JavaScript exception: #{text}", :hard] if level == "error" && message[:source].to_s == "exception"

        ["browser console #{level}: #{text}", CONSOLE_SEVERITY.fetch(level)]
      end
    end

    def self.document_findings(status, browser_error)
      return [["Chromium rendered its internal network-error page", :hard]] if browser_error
      return [["document returned HTTP #{status}", :hard]] if status.to_i >= 400
      return [["document response status unavailable", :soft]] if status.to_i.zero?

      []
    end

    # A first-party asset that fails, or any 5xx, is a broken page; a third-party
    # resource or a missing image is reported without blocking.
    def self.http_findings(surface, http_failures)
      Array(http_failures).filter_map do |failure|
        status_code = failure[:status].to_i
        next unless status_code >= 400

        message = "HTTP #{status_code} #{failure[:url]} (#{failure[:resource_type]})"
        if owned_url?(surface, failure[:url].to_s) &&
           (status_code >= HARD_HTTP_STATUS || CRITICAL_RESOURCE_TYPES.include?(failure[:resource_type].to_s))
          ["first-party resource failed: #{message}", :hard]
        else
          ["resource returned an error: #{message}", :soft]
        end
      end
    end

    def self.request_findings(surface, request_failures)
      Array(request_failures).filter_map do |failure|
        url = failure[:url].to_s
        message = "#{url} - #{failure[:error]}"
        if !owned_url?(surface, url)
          ["external request failed: #{message}", :soft]
        elsif CRITICAL_RESOURCE_TYPES.include?(failure[:resource_type].to_s)
          ["first-party executable request failed: #{message}", :hard]
        else
          ["first-party request failed: #{message}", :soft]
        end
      end
    end

    def self.owned_url?(surface, url)
      host = URI.parse(url).host.to_s.downcase
      return false if host.empty?

      first_party_hosts = [URI.parse(surface.url).host.to_s.downcase]
      first_party_hosts << app_domains.fetch(surface.app.to_s, nil)
      if surface.app.to_s == "brgen"
        # Read hosts from the same route inventory the browser visits; do not
        # infer app ownership from a broad suffix such as *.brgen.no.
        first_party_hosts.concat(BrgenVerticalSurfaces::SURFACES.map { |row| row[:host] })
      end

      first_party_hosts.compact.map { |value| value.to_s.downcase }.include?(host)
    rescue URI::InvalidURIError, KeyError, SystemCallError
      false
    end

    def self.app_domains
      @app_domains ||= YAML.safe_load_file(File.join(ROOT, "RAILS", "apps.yml"))
                            .fetch("apps").to_h do |name, app|
        [name.to_s, app["domain"].to_s.downcase]
      end
    end

    def run
      @result = CheckResult.new
      return skip_without_browser unless GeometryProbe.available?

      surfaces = GeometryProbe.surfaces
      return @result.inconclusive!("browser_diagnostics: route inventory selected no surfaces") if surfaces.empty?

      live = live_surfaces(surfaces)
      return @result unless live

      base = File.expand_path(ENV.fetch("CHECK_BROWSER_DIAGNOSTICS_OUTPUT", DEFAULT_OUTPUT))
      replay = SweepReplay.new(base:)
      key = replay.key(SweepReplay.inputs(root: ROOT, check_code: __FILE__, live_ids: live.map(&:id)))
      recorded = replay.rows(key)
      return replayed(recorded, since: replay.recorded_at(key)) if recorded

      sweep(surfaces, live, replay, key, base)
    rescue CdpSession::Unavailable, CdpSession::Error, SystemCallError => e
      @result ||= CheckResult.new
      @result.inconclusive!("browser_diagnostics: Chrome/CDP could not complete the inventory (#{e.class}: #{e.message})")
    end

    def skip_without_browser
      @result.inconclusive!("browser_diagnostics: no Chrome/Chromium - browser runtime not measured",
                            gap: Master::Gap::NO_BROWSER)
    end

    # Which declared surfaces have a listening app; every other one is skipped
    # and named, so a closed port never reads as a pass.
    def live_surfaces(surfaces)
      live = GeometryProbe.reachable(surfaces)
      GeometryProbe.unreachable_apps(surfaces).each do |app|
        @result.skipped_live("browser_diagnostics: #{app} port closed - route/viewport cells skipped")
      end
      return live unless live.empty?

      @result.inconclusive!("browser_diagnostics: no RAILS app is reachable - nothing navigated")
      nil
    end

    def sweep(surfaces, live, replay, key, base)
      run_id = Time.now.utc.strftime("%Y%m%dT%H%M%SZ-#{Process.pid}")
      output = File.join(base, run_id)
      screenshot_dir = File.join(output, "screenshots")
      begin
        FileUtils.mkdir_p(screenshot_dir)
      rescue SystemCallError => e
        return @result.fail("browser_diagnostics: evidence delivery failed to create #{screenshot_dir} - #{e.class}: #{e.message}")
      end

      settle_ms = Integer(ENV.fetch("CHECK_BROWSER_DIAGNOSTICS_SETTLE_MS", DEFAULT_SETTLE_MS.to_s)).clamp(0, MAX_SETTLE_MS)
      rows = capture_all(surfaces, live, screenshot_dir, settle_ms)
      manifest = write_manifest(output, run_id, rows)
      return @result unless manifest

      replay.remember(key:, manifest:)
      summarise(rows, manifest)
    end

    def capture_all(surfaces, live, screenshot_dir, settle_ms)
      live_ids = live.to_h { |surface| [surface.id, true] }
      GeometryProbe.with_browser(root: ROOT, warm: live) do |cdp|
        surfaces.map do |surface|
          live_ids[surface.id] ? capture_surface(cdp, surface, screenshot_dir, settle_ms) : skipped_row(surface)
        end
      end
    end

    def write_manifest(output, run_id, rows)
      manifest = File.join(output, "manifest.json")
      File.write(manifest, JSON.pretty_generate(manifest_payload(run_id, rows)) + "\n")
      manifest
    rescue SystemCallError => e
      @result.fail("browser_diagnostics: evidence delivery failed to write #{manifest} - #{e.class}: #{e.message}")
      nil
    end

    def manifest_payload(run_id, rows)
      {
        schema: 1,
        generated_at: Time.now.utc.iso8601,
        run_id:,
        browser: Deploy::CdpSession.chrome_path.to_s,
        source_inventory: "MASTER/checks/data/geometry_surfaces.yml",
        screenshots: "viewport PNG per measured route/viewport",
        results: rows,
        summary: rows.group_by { |row| row.fetch("status") }.transform_values(&:length),
      }
    end

    def summarise(rows, manifest)
      measured = rows.count { |row| %w[PASS FAIL].include?(row.fetch("status")) }
      @result.checked!(measured)
      if measured.zero?
        return @result.inconclusive!("browser_diagnostics: no route produced a conclusive browser result")
      end

      @result.warn("browser_diagnostics: #{measured}/#{rows.size} route/viewport cells measured")
      @result.warn("browser_diagnostics: evidence manifest #{manifest}")
      @result
    end

    # The recorded sweep's verdicts, as the rendered one would have reported them.
    def replayed(rows, since:)
      @result ||= CheckResult.new
      print_replay(since)
      rows.each { |row| replay_row(row) }

      measured = rows.count { |row| %w[PASS FAIL].include?(row["status"]) }
      @result.checked!(measured)
      @result.warn("browser_diagnostics: #{measured}/#{rows.size} route/viewport cells replayed, RAILS unchanged")
      @result
    end

    private

    def print_replay(since) = puts("browser0: RAILS unchanged since #{since.strftime("%H:%M")}, replaying that sweep")

    def replay_row(row)
      id = [row["app"], row["surface"], row["viewport"]].join("/")
      return @result.inconclusive!("browser_diagnostics: #{id} #{row["reason"]}") if row["status"] == "INCONCLUSIVE"

      Array(row["warnings"]).each { |message| @result.fail("browser_diagnostics: #{id} - #{message}", severity: :soft) }
      Array(row["failure_reasons"]).each { |message| @result.fail("browser_diagnostics: #{id} - #{message}") }
    end

    def skipped_row(surface)
      {
        "app" => surface.app,
        "surface" => surface.label,
        "viewport" => surface.viewport,
        "url" => surface.url,
        "status" => "SKIPPED",
        "reason" => "app port is closed",
      }.tap do |row|
        puts "browser0: #{surface.id} SKIPPED - app port is closed"
      end
    end

    def capture_surface(cdp, surface, screenshot_dir, settle_ms)
      capture = { surface:, navigation_error: navigate(cdp, surface, settle_ms), document: document_state(cdp) }
      capture[:shot] = screenshot_evidence(cdp, surface, screenshot_dir)
      capture[:record] = { messages: cdp.console_messages, http: cdp.http_failures, requests: cdp.request_failures }
      capture[:verdict] = graded(capture)
      capture[:runtime_failures] = capture[:verdict][:hard].uniq
      capture[:pixel] = pixel_evidence(surface:, screenshot: capture[:shot][:path],
                                       screenshot_dir: screenshot_dir, screenshot_error: capture[:shot][:error])
      apply_pixel(capture)
      report_verdict(surface, capture[:verdict])
      row = evidence_row(capture)
      print_row(surface, row)
      row
    rescue CdpSession::Error, SystemCallError => e
      inconclusive_row(surface, e)
    end

    def navigate(cdp, surface, settle_ms)
      cdp.viewport(surface.width, surface.height, mobile: surface.width < 500)
      cdp.headers(GeometryProbe::PROBE_HEADERS)
      cdp.clear_cookies
      cdp.clear_events
      cdp.navigate(surface.url, settle: settle_ms / 1000.0)
      nil
    rescue CdpSession::Error, SystemCallError => e
      "#{e.class}: #{e.message}"
    end

    def document_state(cdp)
      {
        status: safely { cdp.status },
        title: safely { cdp.evaluate("document.title") },
        browser_error: safely { cdp.evaluate("location.protocol === 'chrome-error:'") } == true,
      }
    end

    # Screenshot CDP itself drains the event stream, so the runtime record is
    # read after it: late asset failures and uncaught exceptions are not lost
    # to a race.
    def screenshot_evidence(cdp, surface, screenshot_dir)
      path = File.join(screenshot_dir, "#{self.class.surface_slug(surface)}.png")
      error = capture_screenshot(cdp, path)
      { path:, error:, sha256: (Digest::SHA256.file(path).hexdigest if File.file?(path)) }
    end

    def graded(capture)
      verdict = self.class.grade(
        surface: capture[:surface],
        status: capture[:document][:status],
        console_messages: capture[:record][:messages],
        http_failures: capture[:record][:http],
        request_failures: capture[:record][:requests],
        browser_error: capture[:document][:browser_error],
      )
      verdict[:hard] << "navigation failed: #{capture[:navigation_error]}" if capture[:navigation_error]
      verdict[:hard] << "screenshot failed: #{capture[:shot][:error]}" if capture[:shot][:error]
      verdict
    end

    # A pixel regression blocks; a missing or unreadable reference blocks only
    # under CHECK_PIXEL_BASELINE_STRICT.
    def apply_pixel(capture)
      pixel = capture[:pixel]
      verdict = capture[:verdict]
      case pixel["status"]
      when "REGRESSION", "DIMENSION_MISMATCH" then verdict[:hard] << pixel.fetch("reason")
      when "MISSING", "UNSUPPORTED"
        blocking = self.class.pixel_baseline_strict?
        verdict[blocking ? :hard : :soft] << pixel.fetch("reason")
      end
      verdict[:hard].uniq!
    end

    def report_verdict(surface, verdict)
      verdict[:soft].each { |message| @result.fail("browser_diagnostics: #{surface.id} - #{message}", severity: :soft) }
      verdict[:hard].each { |message| @result.fail("browser_diagnostics: #{surface.id} - #{message}") }
    end

    def evidence_row(capture)
      surface = capture[:surface]
      pixel = capture[:pixel]
      shot = capture[:shot]
      identity(surface).merge(
        "dimensions" => [surface.width, surface.height],
        "status" => capture[:verdict][:hard].empty? ? "PASS" : "FAIL",
        "runtime_status" => capture[:runtime_failures].empty? ? "PASS" : "FAIL",
        "runtime_failure_reasons" => capture[:runtime_failures],
        "http_status" => capture[:document][:status],
        "title" => capture[:document][:title],
        "console_messages" => capture[:record][:messages],
        "http_failures" => capture[:record][:http],
        "request_failures" => capture[:record][:requests],
        "failure_reasons" => capture[:verdict][:hard],
        "warnings" => capture[:verdict][:soft],
        "screenshot" => shot[:sha256] ? shot[:path] : nil,
        "screenshot_sha256" => shot[:sha256],
        "screenshot_error" => shot[:error],
        "pixel_baseline_status" => pixel["status"],
        "pixel_baseline" => pixel["baseline"],
        "pixel_diff_count" => pixel["pixel_diff_count"],
        "pixel_diff_ratio" => pixel["pixel_diff_ratio"],
        "pixel_diff_image" => pixel["pixel_diff_image"],
        "pixel_diff_max_ratio" => pixel["max_ratio"],
      )
    end

    def identity(surface)
      { "app" => surface.app, "surface" => surface.label, "viewport" => surface.viewport, "url" => surface.url }
    end

    def inconclusive_row(surface, error)
      @result.inconclusive!("browser_diagnostics: #{surface.id} CDP could not complete - #{error.class}: #{error.message}")
      reason = "#{error.class}: #{error.message}"
      puts "browser0: #{surface.id} INCONCLUSIVE - #{reason}"
      identity(surface).merge("status" => "INCONCLUSIVE", "reason" => reason)
    end

    def pixel_evidence(surface:, screenshot:, screenshot_dir:, screenshot_error:)
      baseline = self.class.visual_baseline_path(surface)
      return { "status" => "NOT_TRACKED" } unless baseline

      unready = unready(surface, baseline, screenshot:, screenshot_error:)
      return unready if unready

      diff_path = File.join(screenshot_dir, "#{File.basename(screenshot, ".png")}-pixel-diff.png")
      # Perceptual, as pixelmatch: a font hinted a shade differently or an
      # anti-aliased edge is not change, and the changed pixels come back as
      # boxes a repair has to answer to.
      compared = PixelMatch.compare(baseline_path: baseline, current_path: screenshot, diff_path:)
      pixel_verdict(surface, compared, max_ratio: self.class.pixel_diff_max_ratio)
        .merge("baseline" => baseline, "max_ratio" => self.class.pixel_diff_max_ratio)
    rescue PngDiff::InvalidPng => e
      { "status" => "UNSUPPORTED", "baseline" => baseline,
        "reason" => "pixel baseline could not be compared for #{surface.id}: #{e.class}: #{e.message}" }
    end

    # Why there is nothing to compare yet, or nil when there is.
    def unready(surface, baseline, screenshot:, screenshot_error:)
      return { "status" => "UNMEASURED", "baseline" => baseline } if screenshot_error || !File.file?(screenshot)
      return unsteady(surface, baseline) if @still && !@still[:stable]
      return if File.file?(baseline)

      { "status" => "MISSING", "baseline" => baseline,
        "reason" => "pixel baseline missing for #{surface.id}; review a capture, then promote it with " \
                    "MASTER/tools/approve_visual_baselines.rb" }
    end

    # A page that never held still for two shots has no pixels to compare: not
    # measured, not passed.
    def unsteady(surface, baseline)
      { "status" => "UNSTABLE", "baseline" => baseline,
        "reason" => "#{surface.id} changed between every one of #{@still[:attempts]} screenshots" }
    end

    def pixel_verdict(surface, compared, max_ratio:)
      common = { "pixel_diff_count" => compared[:pixel_diff_count], "pixel_diff_ratio" => compared[:pixel_diff_ratio],
                 "pixel_diff_image" => compared[:pixel_diff_image], "pixel_diff_regions" => compared[:regions] }
      if compared[:status] == :dimension_mismatch
        return common.merge("status" => "DIMENSION_MISMATCH", "reason" => resized(surface, compared))
      end
      return common.merge("status" => "COMPARED") unless compared[:pixel_diff_ratio] > max_ratio

      common.merge("status" => "REGRESSION", "reason" => regressed(surface, compared, max_ratio:))
    end

    def resized(surface, compared)
      "pixel baseline dimensions changed for #{surface.id}: #{compared[:baseline_dimensions].join('x')} to " \
        "#{compared[:current_dimensions].join('x')}"
    end

    def regressed(surface, compared, max_ratio:)
      "pixel regression for #{surface.id}: #{compared[:pixel_diff_count]} changed pixels " \
        "(#{(compared[:pixel_diff_ratio] * 100).round(3)}%) exceeds #{(max_ratio * 100).round(3)}% budget; " \
        "diff=#{compared[:pixel_diff_image]}"
    end

    # Held still before it is compared: animation off, caret hidden,
    # volatile_selectors masked, fonts settled, retaken until two shots agree.
    def capture_screenshot(cdp, path)
      @still = CaptureEngine.still_screenshot(cdp, path, mask: GeometryProbe.config["volatile_selectors"])
      nil
    rescue CdpSession::Error, SystemCallError => e
      "#{e.class}: #{e.message}"
    end

    def safely
      yield
    rescue CdpSession::Error, SystemCallError
      nil
    end

    def print_row(surface, row) = puts("browser0: #{surface.id} #{row['status']} - #{row_detail(row)}")

    def row_detail(row)
      detail = row["failure_reasons"].empty? ? counts(row) : row["failure_reasons"].join("; ")
      detail += pixel_detail(row)
      detail += " screenshot=#{row['screenshot']}" if row["screenshot"]
      detail
    end

    def counts(row)
      [
        "http=#{row['http_status'] || 'unknown'}",
        "console_errors=#{row['console_messages'].count { |item| item[:level].to_s == 'error' }}",
        "http_failures=#{row['http_failures'].size}",
        "request_failures=#{row['request_failures'].size}",
      ].join(" ")
    end

    def pixel_detail(row)
      status = row["pixel_baseline_status"]
      return "" unless PIXEL_STATUSES.include?(status)

      detail = " pixel=#{status}"
      if row["pixel_diff_ratio"]
        detail += " changed_pixels=#{row['pixel_diff_count']} drift=#{(row['pixel_diff_ratio'] * 100).round(4)}%"
        detail += " budget=#{(row['pixel_diff_max_ratio'] * 100).round(3)}%" if row["pixel_diff_max_ratio"]
      end
      row["pixel_diff_image"] ? "#{detail} diff=#{row['pixel_diff_image']}" : detail
    end
  end
end
