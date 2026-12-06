#!/usr/bin/env ruby
# frozen_string_literal: true

# Subprocess checks are started with system() and do not inherit runner.rb's
# Encoding.default_external; see the same require in release.rb.
require_relative "support/utf8"
require "json"
require "digest"
require_relative "support/cdp_session"

require_relative "support/geometry_probe"
require "fileutils"
require "uri"
require "time"
require "yaml"

# Seeded screenshot contract for every product grammar and failure state. Run
# under any Rails app bundle:
#   bundle exec ruby ../visual_contract_check.rb --capture --base http://127.0.0.1:3000 --app brgen
module VisualContractCheck
  ROOT = File.expand_path("../..", __dir__).freeze
  ACCESSIBILITY_PROBE = <<~JS
    [
      ...[...document.querySelectorAll('img:not([alt])')].map(() => 'image_without_alt'),
      ...[...document.querySelectorAll('button')].filter((el) => !(el.innerText.trim() || el.getAttribute('aria-label'))).map(() => 'button_without_name'),
      ...(document.querySelectorAll('h1').length !== 1 ? ['heading_one_count'] : []),
      ...[...document.querySelectorAll('input:not([type=hidden]), textarea, select')].filter((el) => !(el.labels?.length || el.getAttribute('aria-label'))).map(() => 'field_without_label'),
    ];
  JS

  VIEWPORTS = {
    desktop: [1440, 900],
    compact: [1024, 768],
    mobile: [390, 844],
  }.freeze

  ROUTES = {
    brgen: {
      public: "/", sign_in: "/session/new", empty: "/?q=visual-contract-no-match",
      results: "/?sort=latest", error: "/404-visual-contract", offline: "/offline",
      # Marketplace vertical (Host markedsplass.* in capture when available)
      marketplace: "/", marketplace_sign_in: "/session/new"
    },
    amber: {
      public: "/", sign_in: "/session/new", wardrobe: "/items", item: "/items/1",
      outfit: "/outfits/1", upload: "/items/new", ai_result: "/ai/suggest_outfits",
      empty: "/items?q=visual-contract-no-match", error: "/404-visual-contract", offline: "/offline"
    },
    bsdports: {
      public: "/", empty: "/ports?q=visual-contract-no-match", results: "/ports?q=git",
      detail: "/ports/1", advisory: "/ports/1#cves-security-advisories",
      dependency: "/ports/1#this-package-requires", error: "/404-visual-contract", offline: "/offline"
    },
  }.freeze

  LENSES = %w[task_completion accessibility editorial_character system_trust first_use].freeze
  DEFAULT_OUTPUT = File.join(Dir.tmpdir, "pub5-visual-contract").freeze

  SURFACES = File.expand_path("data/geometry_surfaces.yml", __dir__)

  # Drift past which a run blocks. Deliberately loose: the baseline is the
  # previous run's screenshot, so an intended change drifts once and then
  # re-baselines, while a quarter of the viewport changing is a stylesheet that
  # failed to load or a grid that collapsed.
  DEFAULT_DRIFT_MAX_RATIO = "0.25"
  NO_DIFF = { pixel_diff_count: nil, pixel_diff_ratio: nil, pixel_diff_image: nil }.freeze

  module_function

  def normalize_drift_max(value)
    number = Float(value, exception: false)
    return number if number&.finite? && number.between?(0.0, 1.0)

    raise ArgumentError, "VISUAL_DRIFT_MAX_RATIO must be finite and between 0 and 1"
  end

  def volatile_selectors = Array(YAML.safe_load_file(SURFACES)["volatile_selectors"])

  # One stylesheet appended after load, so every match is hidden however late
  # it renders; visibility rather than display, so nothing reflows around it.
  def mask_script(selectors = volatile_selectors)
    rule = "#{selectors.join(", ")} { visibility: hidden !important; }"
    "const s = document.createElement('style'); s.textContent = #{JSON.generate(rule)}; document.head.appendChild(s);"
  end

  def matrix(app)
    ROUTES.fetch(app.to_sym).flat_map do |state, route|
      VIEWPORTS.map { |viewport, dimensions| { app: app.to_sym, state:, route:, viewport:, dimensions: } }
    end
  end

  def validate!
    raise "visual crawl needs five critique lenses" unless LENSES.length == 5
    raise "missing empty/error/offline contract" unless ROUTES.values.all? { |routes| %i[empty error offline].all? { |state| routes.key?(state) } }
    rows = ROUTES.keys.flat_map { |app| matrix(app) }
    keys = rows.map { |row| row.values_at(:app, :state, :viewport) }
    raise "duplicate visual crawl cell" unless keys.uniq.length == keys.length
    rows
  end

  def accessibility_violations(driver)
    Array(driver.evaluate(ACCESSIBILITY_PROBE))
  end

  # Diffs the prior screenshot at the same path (rolling baseline from the last
  # capture run) against the freshly captured one. Same-dimension mismatch only:
  # a viewport/layout size change isn't a pixel regression, it's a new baseline.
  def pixel_diff(baseline_bytes:, screenshot_path:, diff_path:)
    require "chunky_png"
    baseline = ChunkyPNG::Image.from_blob(baseline_bytes)
    current = ChunkyPNG::Image.from_file(screenshot_path)
    return NO_DIFF unless baseline.width == current.width && baseline.height == current.height

    baseline_pixels = baseline.pixels
    current_pixels = current.pixels
    diff_count = baseline_pixels.each_index.count { |i| baseline_pixels[i] != current_pixels[i] }

    if diff_count.positive?
      pixels = Array.new(baseline_pixels.length) do |i|
        baseline_pixels[i] == current_pixels[i] ? ChunkyPNG::Color::TRANSPARENT : ChunkyPNG::Color.rgba(255, 0, 64, 255)
      end
      ChunkyPNG::Image.new(current.width, current.height, pixels).save(diff_path)
    end
    { pixel_diff_count: diff_count, pixel_diff_ratio: (diff_count.to_f / baseline_pixels.length).round(6),
      pixel_diff_image: diff_count.positive? ? diff_path : nil }
  end

  # Grades a capture without Chrome or a running app, so the three severities
  # stay assertable:
  #
  #   hard  - blocks. A contract route answering 5xx, or drift past drift_max.
  #   soft  - real defects whose live counts have never been measured from this
  #           tree, so they block only under strict:. Same shape as
  #           CheckResult's soft failures.
  #   drift - reported always; a rolling baseline makes any intended change drift.
  def grade(results, strict: false, drift_max: nil)
    drift_max = normalize_drift_max(drift_max) unless drift_max.nil?
    soft = quality_findings(results)
    hard = status_failures(results) + drift_failures(results, drift_max)
    hard += soft.map { |message| "[strict] #{message}" } if strict

    { hard:, soft: strict ? [] : soft, drift: drift_summary(results) }
  end

  # A cell that asked for a 404 gets one; a cell that navigated nothing measured
  # nothing, and is not a pass.
  def status_failures(results)
    results.filter_map do |row|
      status = row[:status].to_i
      next if status.zero?
      next if row[:state].to_s == "error" && status == 404
      next if status < 500

      "#{row[:state]}/#{row[:viewport]} #{row[:route]} returned #{status}"
    end
  end

  def quality_findings(results)
    a11y = results.sum { |row| row[:accessibility_violations].to_a.length }
    console = results.sum { |row| row[:console_errors].to_a.length }
    findings = []
    findings << "#{a11y} accessibility violation(s)" if a11y.positive?
    findings << "#{console} severe console error(s)" if console.positive?
    findings
  end

  def drifted_rows(results) = results.select { |row| row[:pixel_diff_count].to_i.positive? }

  def worst_drift(results) = drifted_rows(results).map { |row| row[:pixel_diff_ratio].to_f }.max || 0.0

  def drift_failures(results, drift_max)
    worst = worst_drift(results)
    return [] unless drift_max && worst > drift_max

    ["pixel drift ratio #{worst.round(6)} exceeds VISUAL_DRIFT_MAX_RATIO=#{drift_max}"]
  end

  def drift_summary(results)
    drifted = drifted_rows(results)
    { states: drifted.length, pixels: drifted.sum { |row| row[:pixel_diff_count].to_i },
      worst_ratio: worst_drift(results) }
  end

  # States that fetched the same bytes from different routes. `grade` answers
  # "did any cell fail"; this answers "did each cell measure its own page".
  # Grouped per viewport, because the same route at two widths is the matrix
  # doing its job, and two routes behind one image is not.
  def identical_captures(results)
    results.group_by { |row| [ row[:viewport], row[:screenshot_sha256] ] }
           .select { |(_, sha), rows| sha && distinct_documents(rows) > 1 }
  end

  # Two cells whose routes differ only after the "#" fetched one document, and
  # a screenshot of one document is the same bytes twice. bsdports declares
  # three lenses that way, so those cells are one measurement between them
  # rather than three; fragment_only_captures reports the tripling.
  def distinct_documents(rows)
    rows.map { |row| row[:route].to_s.split("#").first }.uniq.length
  end

  def fragment_only_captures(results)
    results.group_by { |row| [ row[:viewport], row[:screenshot_sha256] ] }
           .select { |(_, sha), rows| sha && rows.length > 1 && distinct_documents(rows) == 1 }
  end

  # Raised, not returned, so the caller decides the exit code: a missing driver
  # gem or an unreachable Chrome is a precondition this machine does not meet,
  # not a verdict about the tree.
  CannotMeasure = Class.new(StandardError)

  def capture(base:, app:, output: ENV.fetch("VISUAL_CONTRACT_OUTPUT", DEFAULT_OUTPUT))
    FileUtils.mkdir_p(output)
    results = []

    Deploy::GeometryProbe.with_browser(root: ROOT, warm: []) do |cdp|
      matrix(app).each { |cell| results << capture_cell(cdp, cell, base:, output:) }
    end

    results
  rescue Deploy::CdpSession::Unavailable, Deploy::CdpSession::Error, SystemCallError => e
    raise CannotMeasure, "could not measure with Chrome/CDP (#{e.class}: #{e.message})"
  end

  # One cell: clean guest navigation, one screenshot, and its own evidence.
  def capture_cell(cdp, cell, base:, output:)
    width, height = cell[:dimensions]
    cdp.viewport(width, height, mobile: width < 500)
    cdp.headers(Deploy::GeometryProbe::PROBE_HEADERS)
    cdp.clear_cookies
    cdp.clear_events
    cdp.navigate(URI.join(base, cell[:route]).to_s)

    slug = [cell[:app], cell[:state], cell[:viewport]].join("-")
    screenshot = File.join(output, "#{slug}.png")
    {
      app: cell[:app], state: cell[:state], viewport: cell[:viewport], route: cell[:route],
      status: cdp.status,
      title: cdp.evaluate("document.title"),
      screenshot:,
      screenshot_sha256: Digest::SHA256.file(screenshot).hexdigest,
      **screenshot_diff(cdp, screenshot, slug:, output:),
      console_errors: cdp.console_errors,
      accessibility_violations: accessibility_violations(cdp),
      lenses: LENSES,
    }
  end

  # The bytes at the same path before this capture are the baseline; the masked
  # screenshot then overwrites them.
  def screenshot_diff(cdp, screenshot, slug:, output:)
    baseline = File.binread(screenshot) if File.file?(screenshot)
    cdp.evaluate(mask_script)
    cdp.screenshot(screenshot)
    return NO_DIFF unless baseline

    pixel_diff(baseline_bytes: baseline, screenshot_path: screenshot,
               diff_path: File.join(output, "#{slug}-diff.png"))
  end
end

# The tests require this file to exercise grade, identical_captures and
# validate! without a browser. Only the script run navigates anything — and
# only the script run may reach the `exit` below, which under `require` would
# take the requiring process down with it.
return unless $PROGRAM_NAME == __FILE__

rows = VisualContractCheck.validate!

unless ARGV.delete("--capture")
  # Exit 3, not 0. Without --capture this run reads the matrix and navigates
  # nothing, so nothing is claimed; 3 is the runner's "could not measure".
  warn "visual_contract: matrix declares #{rows.length} cells across #{VisualContractCheck::ROUTES.length} apps; " \
       "none was captured (VISUAL_CAPTURE=1 with a booted app captures)"
  warn "visual_contract: nothing measured, so nothing is claimed"
  exit 3
end

app_i = ARGV.index("--app")
base_i = ARGV.index("--base")
app = (app_i && ARGV[app_i + 1]) || abort("--app brgen|amber|bsdports required")
base = (base_i && ARGV[base_i + 1]) || abort("--base URL required")

results = begin
  VisualContractCheck.capture(base:, app:)
rescue VisualContractCheck::CannotMeasure => e
  warn "visual_contract: #{e.message}"
  warn "visual_contract: nothing measured, so nothing is claimed"
  exit 3
end
path = File.join(ENV.fetch("VISUAL_CONTRACT_OUTPUT", VisualContractCheck::DEFAULT_OUTPUT), "#{app}-manifest.json")
File.write(path, JSON.pretty_generate(generated_at: Time.now.utc.iso8601, results:) + "\n")

verdict = VisualContractCheck.grade(
  results,
  strict: %w[1 true yes on].include?(ENV["VISUAL_STRICT"].to_s.strip.downcase),
  drift_max: VisualContractCheck.normalize_drift_max(
    ENV.fetch("VISUAL_DRIFT_MAX_RATIO", VisualContractCheck::DEFAULT_DRIFT_MAX_RATIO),
  ),
)

# Nothing navigated, so nothing was compared: no 5xx found because no page
# loaded, no drift found because no pixels were diffed.
measured = results.count { |row| row[:status].to_i.positive? }

if measured.zero?
  warn "visual_contract: no state navigated (#{results.length} attempted) - Chrome and a booted app are required"
  warn "visual_contract: nothing measured, so nothing is claimed"
  exit 3
end

# A run can navigate every cell and still measure nothing by fetching the same
# page for each of them.
duplicates = VisualContractCheck.identical_captures(results)
unless duplicates.empty?
  warn "visual_contract: states that captured an identical page from different routes -"
  duplicates.each do |(viewport, sha), rows|
    cells = rows.map { |row| "#{row[:state]}(#{row[:route]})" }.join(" ")

    warn "  #{viewport} #{sha[0, 8]}: #{cells}"
  end
  warn "visual_contract: those cells measured nothing of their own"
  exit 1
end

VisualContractCheck.fragment_only_captures(results).each do |(viewport, sha), rows|
  cells = rows.map { |row| row[:state] }.join(", ")
  document = rows.first[:route].to_s.split("#").first
  warn "visual_contract: #{viewport} #{sha[0, 8]} - #{cells} are one document (#{document}); " \
       "their counts are that page measured #{rows.length}x"
end

drift = verdict[:drift]
if drift[:states].positive?
  warn "Drift: #{drift[:states]} state(s), #{drift[:pixels]} px total, worst ratio #{drift[:worst_ratio].round(6)}"
end
verdict[:soft].each { |message| warn "Warning: #{message} (VISUAL_STRICT=1 makes this blocking)" }

unless verdict[:hard].empty?
  warn "Failures:"
  verdict[:hard].each { |message| warn "  - #{message}" }
  exit 1
end

puts "ok: captured #{results.length} visual states -> #{path}"
