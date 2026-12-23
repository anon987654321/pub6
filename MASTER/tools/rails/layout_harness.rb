#!/usr/bin/env ruby
# frozen_string_literal: true

# Measure a layout in a real browser, at the widths a phone and a tablet use.
#
# The Rails system tests need a database and a booted app; a layout question
# needs neither. This compiles one app's stylesheet, draws a fixture that uses
# the same classes and body scopes as the view, and asks Chromium how many
# columns the grid actually got. Chromium writes the answer into the DOM and
# --dump-dom hands it back, so there is no driver and no server.
#
#   ruby MASTER/tools/rails/layout_harness.rb --app brgen
#   ruby MASTER/tools/rails/layout_harness.rb --probe item_detail
#
# Probes name a real rule and the markup it needs. Add one before changing a
# grid, run it, change the rule, run it again: the two readings are the diff.

require "cgi"
require "json"
require "tmpdir"
require_relative "../../lib/master/process_runner"
require_relative "../../lib/master/production_host"

module LayoutHarness
  ROOT = File.expand_path("../../..", __dir__)
  CHROMIUM_ENV = "CHROMIUM"
  WIDTHS = [320, 375, 414, 600, 768, 1024, 1280].freeze

  PROBES = {
    "item_detail" => {
      app: "amber",
      body: %(data-surface="luxury"),
      markup: %(<div class="item_detail_layout" data-measure>
        <div class="item_detail_photos">photos</div><div class="item_detail_facts">facts</div>
      </div>)
    },
  }.freeze

  MEASURE_SCRIPT = <<~JS
    <script>
      // Count the columns the children landed in. Chrome hands repeat(auto-fill, ...)
      // back as written, so the property text lies about a grid that has packed.
      const report = [...document.querySelectorAll("[data-measure]")].map((node) => {
        const lefts = new Set([...node.children].map((child) => Math.round(child.getBoundingClientRect().left)))
        return { tracks: lefts.size, template: getComputedStyle(node).gridTemplateColumns,
                 width: Math.round(node.getBoundingClientRect().width) }
      })
      const out = document.createElement("pre")
      out.id = "measure"
      out.textContent = JSON.stringify(report)
      document.body.append(out)
      parent.postMessage({ report: JSON.stringify(report), viewport: window.innerWidth }, "*")
    </script>
  JS

  module_function

  def chromium
    path = ENV.fetch(CHROMIUM_ENV, "/usr/bin/chromium")
    raise "Chromium not found at #{path}; set #{CHROMIUM_ENV} to a browser binary" unless File.executable?(path)

    path
  end

  def stylesheet(app)
    require "sass-embedded"
    entry = File.join(ROOT, "RAILS", app, "app/assets/stylesheets/application.scss")
    paths = Dir.glob(File.join(ROOT, "RAILS/*/app/assets/stylesheets")) +
            Dir.glob(File.join(ROOT, "RAILS/*/engines/*/app/assets/stylesheets")) +
            Dir.glob(File.join(ROOT, "RAILS/*/engines/*/engines/*/app/assets/stylesheets"))
    Sass.compile(entry, load_paths: paths, style: :expanded).css
  end

  # Headless Chromium will not open a window narrower than 500 pixels, so a
  # window-sized page cannot show a 320px phone. The fixture therefore runs in
  # an iframe of the requested width: media queries inside a frame answer to the
  # frame, and the frame's own script posts its measurement out.
  def fixture(css, probe)
    <<~HTML
      <!doctype html>
      <html lang="en"><head><meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>#{css}</style></head>
      <body #{probe.fetch(:body)}>#{probe.fetch(:markup)}#{MEASURE_SCRIPT}</body></html>
    HTML
  end

  def frame(width, height = 900)
    <<~HTML
      <!doctype html>
      <html><head><meta charset="utf-8"><style>html,body{margin:0}</style></head><body>
      <iframe src="probe.html" style="width:#{width}px;height:#{height}px;border:0"></iframe>
      <pre id="measure"></pre><pre id="viewport"></pre>
      <script>
        addEventListener("message", (event) => {
          document.getElementById("measure").textContent = event.data.report
          document.getElementById("viewport").textContent = String(event.data.viewport)
        })
      </script></body></html>
    HTML
  end

  # Headless Chromium will not open a window narrower than 500 pixels, so a
  # request for 375 came back 500 wide and every phone row was a desktop row
  # wearing a phone's label. The window opens at twice the width and the scale
  # factor halves it; measure() then checks the viewport it got.

  def measure(css, probe, width, dir)
    File.write(File.join(dir, "probe.html"), fixture(css, probe))
    page = File.join(dir, "frame-#{width}.html")
    File.write(page, frame(width))
    out, = Master::ProcessRunner.capture(
      [chromium, "--headless=new", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
       "--allow-file-access-from-files",
       "--user-data-dir=#{File.join(dir, "profile-#{width}")}", "--virtual-time-budget=3000",
       "--window-size=1200,1000", "--dump-dom", "file://#{page}"],
      cwd: ROOT, timeout: 60
    )
    body = out[%r{<pre id="measure">(.*?)</pre>}m, 1]
    raise "chromium measured nothing at #{width}px" unless body && !body.strip.empty?

    actual = out[%r{<pre id="viewport">(\d+)</pre>}m, 1]
    raise "the frame opened #{actual}px for a #{width}px row" unless actual.to_i == width

    JSON.parse(CGI.unescapeHTML(body)).first
  end

  # A probe that reads the same count at every width has not seen the grid: the
  # fixture is missing the ancestor that makes it a grid, or the selector never
  # matched. Such a probe would "confirm" any conversion by staying still, so it
  # is an error, not a row of ones.
  def check!(name, rows)
    counts = rows.map { |_width, row| row.fetch("tracks") }.uniq
    return rows if counts.size > 1

    raise "probe #{name} read #{counts.first} column(s) at every width; " \
          "it cannot see the grid it was written for"
  end

  def run(names)
    raise ArgumentError, "CSS measurement prohibited on production" if Master::ProductionHost.detected?

    blind = []
    css = nil
    Dir.mktmpdir("layout-harness") do |dir|
      names.each do |name|
        probe = PROBES.fetch(name)
        css ||= stylesheet(probe.fetch(:app))
        rows = begin
          check!(name, WIDTHS.map { |width| [width, measure(css, probe, width, dir)] })
        rescue RuntimeError => e
          blind << e.message
          next
        end
        rows.each { |width, row| puts format("%-12s %5dpx  %d col  %s", name, width, row.fetch("tracks"), row.fetch("template")) }
        puts
      end
    end

    raise "blind probes: #{blind.join("; ")}" unless blind.empty?
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.dup
  names = []
  until args.empty?
    case (arg = args.shift)
    when "--probe" then names << args.shift
    when "--all" then names.concat(LayoutHarness::PROBES.keys)
    else raise ArgumentError, "usage: layout_harness.rb [--all | --probe NAME]..."
    end
  end
  names = LayoutHarness::PROBES.keys if names.empty?
  LayoutHarness.run(names)
end
