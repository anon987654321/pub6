# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require "tmpdir"
require "digest"
require "set"
require_relative "checks/method_swap"
require_relative "../../MASTER/checks/lib/rendered/browser_diagnostics"
require_relative "../../MASTER/checks/lib/rendered_suite"

# Answers from its constructor instead of a browser, so a capture can be
# graded on a machine with no Chrome.
class BrowserDiagnosticsFakeCdp
  attr_reader :visited_url

  def initialize(status: 200, messages: [], http_errors: [], request_errors: [], screenshot_fails: false)
    @status = status
    @messages = messages
    @http_errors = http_errors
    @request_errors = request_errors
    @screenshot_fails = screenshot_fails
  end

  def viewport(_width, _height, mobile: false); end
  def headers(_headers); end
  def clear_cookies; end
  def clear_events; end
  def navigate(url, settle:); @visited_url = url; end
  def status = @status
  def console_messages = @messages
  def http_failures = @http_errors
  def request_failures = @request_errors

  # The fixture page's two canned answers; everything else is nil.
  def evaluate(script, await_promise: false)
    { "document.title" => "Fixture page", "location.protocol === 'chrome-error:'" => false }[script]
  end

  def screenshot(path)
    raise Deploy::CdpSession::Error, "fixture screenshot failure" if @screenshot_fails

    File.binwrite(path, "fixture PNG bytes")
    path
  end
end

class BrowserDiagnosticsCheckTest < Minitest::Test
  include MethodSwap

  ROOT = File.expand_path("../..", __dir__)
  SOURCE = File.read(File.join(ROOT, "MASTER", "checks", "lib", "rendered", "browser_diagnostics.rb"))
  HOST = "http://markedsplass.brgen.no"
  SURFACE = Deploy::GeometryProbe::Surface.new(
    app: "brgen", label: "marketplace_listings", host: "markedsplass.brgen.no",
    path: "/listings", viewport: "mobile", width: 390, height: 844,
    port: 38_182, snapshot: false, profile: nil
  )

  # A healthy page with no findings, so each test states only what it changes.
  def grade(status: 200, messages: [], http: [], requests: [])
    Deploy::BrowserDiagnosticsCheck.grade(surface: SURFACE, status: status,
                                          console_messages: messages,
                                          http_failures: http, request_failures: requests)
  end

  def capture_row(dir, cdp: BrowserDiagnosticsFakeCdp.new)
    check = Deploy::BrowserDiagnosticsCheck.new
    check.instance_variable_set(:@result, Deploy::CheckResult.new)
    check.send(:capture_surface, cdp, SURFACE, dir, 0)
  end

  def write_rgba(path, width:, height:, changed_pixels: [])
    changed = changed_pixels.to_set
    pixels = Array.new(width * height) { |i| changed.include?(i) ? [255, 255, 255, 255] : [0, 0, 0, 255] }
    File.binwrite(path, Deploy::PngDiff.encode_rgba(width, height, pixels.flatten.pack("C*")))
  end

  # An approved reference and a fresh capture of the same dimensions.
  def pixel_pair(dir, width:, height:, changed: [])
    baseline = File.join(dir, "approved.png")
    current = File.join(dir, "current.png")
    write_rgba(baseline, width: width, height: height)
    write_rgba(current, width: width, height: height, changed_pixels: changed)
    [baseline, current]
  end

  def with_check_env(values)
    previous = values.to_h { |key, _| [key, ENV.key?(key) ? ENV[key] : nil] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end
  end

  def pixel_evidence(baseline:, current:, dir:)
    check = Deploy::BrowserDiagnosticsCheck.new
    swap_value(Deploy::BrowserDiagnosticsCheck, :visual_baseline_path, baseline) do
      check.send(:pixel_evidence, surface: SURFACE, screenshot: current, screenshot_dir: dir,
                screenshot_error: nil)
    end
  end

  def test_check_is_registered_once_and_runs_under_the_rendered_suite
    row = YAML.safe_load_file(File.join(ROOT, "MASTER", "checks", "checks.yml")).fetch("browser_diagnostics")

    assert_equal "rendered_suite", row.fetch("covered_by")
    assert_equal "Deploy::BrowserDiagnosticsCheck", row.fetch("class")
    assert_includes Deploy::RenderedSuiteCheck::LEAVES, Deploy::BrowserDiagnosticsCheck
  end

  def test_live_inventory_covers_each_rails_app_and_brgen_vertical_host
    surfaces = Deploy::GeometryProbe.surfaces

    %w[brgen amber bsdports master].each { |app| assert_includes surfaces.map(&:app).uniq, app }
    hosts = surfaces.filter_map(&:host)
    %w[brgen.no markedsplass.brgen.no dating.brgen.no tv.brgen.no takeaway.brgen.no maps.brgen.no messenger.brgen.no].each do |host|
      assert_includes hosts, host
    end
    %w[mobile desktop].each do |viewport|
      assert surfaces.any? { |s| s.app == "brgen" && s.label == "core" && s.viewport == viewport }
    end
  end

  def test_uncaught_javascript_exceptions_are_blocking
    verdict = grade(messages: [{ level: "error", source: "exception", text: "Uncaught TypeError", url: "/app.js" }])

    assert_equal 1, verdict[:hard].length
    assert_match(/Uncaught TypeError/, verdict[:hard].first)
    assert_empty verdict[:soft]
  end

  def test_console_errors_and_warnings_are_retained_as_soft_findings_until_strict
    verdict = grade(messages: [
      { level: "error", source: "console", text: "handled API fallback", url: "/app.js" },
      { level: "warning", source: "console", text: "deprecated option", url: "/app.js" }
    ])

    assert_empty verdict[:hard]
    assert_equal 2, verdict[:soft].length
    assert_match(/console error/, verdict[:soft].first)
    assert_match(/console warning/, verdict[:soft].last)
  end

  def test_document_errors_and_first_party_server_failures_are_blocking
    document = grade(status: 500)
    asset = grade(http: [{ status: 503, url: "#{HOST}/assets/app.js", resource_type: "Script" }])

    assert_includes document[:hard], "document returned HTTP 500"
    assert_match(/first-party resource failed/, asset[:hard].first)
  end

  def test_owned_resources_follow_the_canonical_app_and_vertical_inventories
    amber = Deploy::GeometryProbe::Surface.new(
      app: "amber", label: "home", host: nil, path: "/", viewport: "desktop",
      width: 1440, height: 900, port: 61_352, snapshot: false, profile: nil
    )

    assert Deploy::BrowserDiagnosticsCheck.owned_url?(amber, "https://amberapp.art/assets/application.js")
    assert Deploy::BrowserDiagnosticsCheck.owned_url?(SURFACE, "https://dating.brgen.no/assets/application.js")
    refute Deploy::BrowserDiagnosticsCheck.owned_url?(amber, "https://third-party.invalid/script.js")
  end

  # A missing script breaks the page; a missing image degrades it, and the image
  # finding is kept as a warning rather than dropped.
  def test_missing_first_party_script_is_blocking_but_missing_image_is_soft
    script = grade(http: [{ status: 404, url: "#{HOST}/assets/app.js", resource_type: "Script" }])
    image = grade(http: [{ status: 404, url: "#{HOST}/missing.png", resource_type: "Image" }])

    assert_match(/first-party resource failed/, script[:hard].first)
    assert_empty script[:soft]
    assert_empty image[:hard]
    assert_match(/HTTP 404/, image[:soft].first)
  end

  def test_failed_first_party_stylesheet_request_is_blocking
    verdict = grade(requests: [{ url: "#{HOST}/assets/application.css",
                                 resource_type: "Stylesheet", error: "net::ERR_CONNECTION_RESET" }])

    assert_match(/first-party executable request failed/, verdict[:hard].first)
  end

  def test_route_capture_records_screenshot_evidence_or_fails_without_it
    Dir.mktmpdir("browser-diagnostics-test") do |dir|
      cdp = BrowserDiagnosticsFakeCdp.new
      row = capture_row(dir, cdp: cdp)

      assert_equal "PASS", row.fetch("status")
      assert_equal SURFACE.url, cdp.visited_url
      assert_equal "Fixture page", row.fetch("title")
      assert File.file?(row.fetch("screenshot"))
      assert_equal Digest::SHA256.file(row.fetch("screenshot")).hexdigest, row.fetch("screenshot_sha256")
      assert_equal [], row.fetch("failure_reasons")

      failed = capture_row(dir, cdp: BrowserDiagnosticsFakeCdp.new(screenshot_fails: true))
      assert_equal "FAIL", failed.fetch("status")
      assert_match(/screenshot failed/, failed.fetch("failure_reasons").join(" "))
      assert_nil failed.fetch("screenshot")
    end
  end

  def test_pixel_baselines_are_separate_and_approval_is_explicit
    tracked = SURFACE.dup
    tracked.pixel_snapshot = true
    path = Deploy::BrowserDiagnosticsCheck.visual_baseline_path(tracked)

    assert_match(%r{/MASTER/checks/data/visual_baselines/brgen-marketplace_listings-mobile\.png\z}, path)
    assert_nil Deploy::BrowserDiagnosticsCheck.visual_baseline_path(SURFACE)
    refute Deploy::BrowserDiagnosticsCheck.pixel_baseline_strict?({})
    assert Deploy::BrowserDiagnosticsCheck.pixel_baseline_strict?("CHECK_PIXEL_BASELINE_STRICT" => "true")
    assert_equal 0.01, Deploy::BrowserDiagnosticsCheck.pixel_diff_max_ratio({})
    assert_equal 0.02, Deploy::BrowserDiagnosticsCheck.pixel_diff_max_ratio("CHECK_PIXEL_DIFF_MAX_RATIO" => "0.02")
    %w[-0.1 1.1 NaN Infinity unknown].each do |value|
      assert_raises(ArgumentError, value) do
        Deploy::BrowserDiagnosticsCheck.pixel_diff_max_ratio("CHECK_PIXEL_DIFF_MAX_RATIO" => value)
      end
    end
  end

  def test_pixel_reference_inventory_is_deliberately_smaller_than_structural_inventory
    surfaces = Deploy::GeometryProbe.surfaces
    pixel_surfaces = surfaces.select(&:pixel_snapshot)

    assert_operator pixel_surfaces.size, :>, 0
    assert_operator pixel_surfaces.size, :<, surfaces.count(&:snapshot)
    # bsdports/home renders the same structure as bsdports/ports_index
    # (snapshot_aliases), so only ports_index carries the pixel baseline.
    %w[master/chat amber/home amber/wardrobe bsdports/ports_index
       brgen/core brgen/marketplace brgen/dating brgen/maps brgen/messenger].each do |key|
      app, label = key.split("/", 2)
      assert pixel_surfaces.any? { |surface| surface.app == app && surface.label == label }, key
    end
  end

  def test_pixel_comparison_is_wired_into_route_evidence_and_never_auto_approves
    assert_includes SOURCE, "PixelMatch.compare"
    refute_includes SOURCE, "CHECK_PIXEL_BASELINE_APPROVE"
    assert_includes SOURCE, "CHECK_PIXEL_BASELINE_STRICT"
    assert_includes SOURCE, "pixel_diff_ratio"
    assert_includes SOURCE, "pixel_diff_image"
    refute_includes SOURCE, "CHECK_SNAPSHOT_UPDATE"
  end

  def test_the_budget_decides_the_pixel_verdict_and_keeps_the_heatmap
    Dir.mktmpdir("pixel-evidence") do |dir|
      baseline, current = pixel_pair(dir, width: 10, height: 10, changed: [0, 1, 2])
      over = with_check_env("CHECK_PIXEL_DIFF_MAX_RATIO" => "0.01") { pixel_evidence(baseline:, current:, dir:) }

      assert_equal "REGRESSION", over.fetch("status")
      assert_equal 3, over.fetch("pixel_diff_count")
      assert_equal 0.03, over.fetch("pixel_diff_ratio")
      assert File.file?(over.fetch("pixel_diff_image"))
      assert_match(/exceeds 1.0% budget/, over.fetch("reason"))

      baseline, current = pixel_pair(dir, width: 100, height: 100, changed: [0])
      within = pixel_evidence(baseline:, current:, dir:)

      assert_equal "COMPARED", within.fetch("status")
      assert_equal 1, within.fetch("pixel_diff_count")
      assert_equal 0.0001, within.fetch("pixel_diff_ratio")
    end
  end

  # A pair the check cannot compare is never a match, and the check never writes
  # the reference it wanted: approval belongs to the operator's own tool.
  def test_a_pair_it_cannot_compare_is_never_equal_and_never_approved
    Dir.mktmpdir("pixel-evidence") do |dir|
      missing = File.join(dir, "approved.png")
      corrupt = File.join(dir, "corrupt.png")
      wider = File.join(dir, "wider.png")
      baseline, current = pixel_pair(dir, width: 2, height: 2, changed: [0])
      write_rgba(wider, width: 3, height: 2)
      File.write(corrupt, "not a PNG")

      mismatch = pixel_evidence(baseline:, current: wider, dir:)
      assert_equal "DIMENSION_MISMATCH", mismatch.fetch("status")
      assert_nil mismatch["pixel_diff_count"]
      assert_match(/dimensions changed/, mismatch.fetch("reason"))
      assert_equal "MISSING", pixel_evidence(baseline: missing, current:, dir:).fetch("status")
      assert_equal "UNSUPPORTED", pixel_evidence(baseline: corrupt, current:, dir:).fetch("status")
      refute File.exist?(missing)
      assert File.file?(File.join(ROOT, "MASTER", "tools", "approve_visual_baselines.rb"))
    end
  end

  def test_browser_artifacts_are_external_to_the_repository
    assert_includes SOURCE, "File.join(Dir.tmpdir, \"pub5-browser-diagnostics\")"
    assert_includes SOURCE, "CaptureEngine.still_screenshot(cdp, path"
    assert_includes SOURCE, "manifest.json"
    refute_match(/Playwright|playwright/i, SOURCE)
  end
end
