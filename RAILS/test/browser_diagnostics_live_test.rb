# frozen_string_literal: true

require "minitest/autorun"
require "minitest/mock"
require "tmpdir"
require "webrick"
require_relative "checks/method_swap"
require_relative "../../MASTER/checks/lib/rendered/browser_diagnostics"

# The fixture test proves the check's decisions. This one proves the other half:
# a real Chromium session navigates an HTTP page, captures a PNG and writes the
# evidence manifest. It is skipped on hosts without Chrome/Chromium.
class BrowserDiagnosticsLiveTest < Minitest::Test
  def setup
    skip "no Chrome/Chromium executable" unless Deploy::GeometryProbe.available?

    @server = WEBrick::HTTPServer.new(
      Port: 0, BindAddress: "127.0.0.1",
      Logger: WEBrick::Log.new(File::NULL), AccessLog: []
    )
    @server.mount_proc("/") do |_request, response|
      response.status = 200
      response["Content-Type"] = "text/html"
      response.body = <<~HTML
        <!doctype html><html lang="en"><head><meta charset="utf-8"><title>Live capture</title></head>
        <body><main><h1>Live capture</h1><p>The shared CDP session captured this page.</p></main></body></html>
      HTML
    end
    @thread = Thread.new { @server.start }
    @port = @server.listeners.first.addr[1]
  end

  def teardown
    @server&.shutdown
    @thread&.join
  end

  def test_live_chromium_captures_and_grades_a_page
    surface = Deploy::GeometryProbe::Surface.new(
      app: "live", label: "proof", host: nil, path: "/", viewport: "desktop",
      width: 1280, height: 800, snapshot: nil, pixel_snapshot: nil, port: @port, profile: nil
    )

    Dir.mktmpdir("browser-live") do |out|
      with_env("CHECK_BROWSER_DIAGNOSTICS_OUTPUT" => out, "CHECK_BROWSER_DIAGNOSTICS_SETTLE_MS" => "300") do
        result = Deploy::GeometryProbe.stub(:surfaces, [surface]) do
          Deploy::GeometryProbe.stub(:reachable, [surface]) do
            Deploy::GeometryProbe.stub(:unreachable_apps, []) do
              Deploy::BrowserDiagnosticsCheck.run
            end
          end
        end

        assert_equal :passed, result.outcome, result.failures.join(" | ")
        manifest = Dir[File.join(out, "**", "manifest.json")].first
        assert manifest, "no evidence manifest"
        screenshots = Dir[File.join(out, "**", "*.png")]
        refute_empty screenshots, "no screenshot"
        assert_equal "\x89PNG\r\n\x1a\n".b, File.binread(screenshots.first, 8)
        assert_match(/1\/1 route\/viewport cells measured/, result.warnings.join(" | "))
      end
    end
  end

  private

  def with_env(values)
    previous = values.to_h { |key, _| [key, ENV[key]] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
  end
end
