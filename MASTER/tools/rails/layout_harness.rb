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
#   ruby MASTER/tools/rails/layout_harness.rb --app brgen --probe deal_grid --json
#
# Probes name a real rule and the markup it needs. Add one before changing a
# grid, run it, change the rule, run it again: the two readings are the diff.

require "json"
require "tmpdir"
require "sass-embedded"
require_relative "../../lib/master/process_runner"
require_relative "../../lib/master/production_host"

module LayoutHarness
  ROOT = File.expand_path("../../..", __dir__)
  CHROMIUM = ENV.fetch("CHROMIUM", "/usr/bin/chromium")
  WIDTHS = [320, 375, 414, 600, 768, 1024, 1280].freeze

  PROBES = {
    "item_detail" => {
      app: "amber",
      body: %(data-surface="luxury"),
      markup: %(<div class="item_detail_layout" data-measure>
        <div class="item_detail_photos">photos</div><div class="item_detail_facts">facts</div>
      </div>)
    },
    "wardrobe" => {
      app: "amber",
      body: %(data-surface="luxury"),
      markup: %(<div class="item_grid__wardrobe" data-measure>#{(1..6).map { |n| %(<div>tile #{n}</div>) }.join}</div>)
    },
    "deal_grid" => {
      app: "brgen",
      body: %(class="vertical_marketplace"),
      markup: %(<div class="deal_grid" data-measure>#{(1..8).map { |n| %(<div class="deal_card">card #{n}</div>) }.join}</div>)
    }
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
    </script>
  JS

  module_function

  def stylesheet(app)
    entry = File.join(ROOT, "RAILS", app, "app/assets/stylesheets/application.scss")
    paths = Dir.glob(File.join(ROOT, "RAILS/*/app/assets/stylesheets")) +
            Dir.glob(File.join(ROOT, "RAILS/*/engines/*/app/assets/stylesheets")) +
            Dir.glob(File.join(ROOT, "RAILS/*/engines/*/engines/*/app/assets/stylesheets"))
    Sass.compile(entry, load_paths: paths, style: :expanded).css
  end

  def fixture(css, probe)
    <<~HTML
      <!doctype html>
      <html lang="en"><head><meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>#{css}</style></head>
      <body #{probe.fetch(:body)}>#{probe.fetch(:markup)}#{MEASURE_SCRIPT}</body></html>
    HTML
  end

  def measure(html, width, dir)
    page = File.join(dir, "probe-#{width}.html")
    File.write(page, html)
    out, = Master::ProcessRunner.capture(
      [CHROMIUM, "--headless=new", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
       "--user-data-dir=#{File.join(dir, "profile-#{width}")}", "--virtual-time-budget=3000",
       "--window-size=#{width},900", "--dump-dom", "file://#{page}"],
      cwd: ROOT, timeout: 60
    )
    body = out[%r{<pre id="measure">(.*?)</pre>}m, 1]
    raise "chromium measured nothing at #{width}px" unless body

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
        html = fixture(css, probe)
        rows = begin
          check!(name, WIDTHS.map { |width| [width, measure(html, width, dir)] })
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
  require "cgi"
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
