# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require_relative "../../MASTER/checks/lib/rendered/webgl_surfaces"

# The rendered checks launch Chrome with --disable-gpu, which turns WebGL off
# outright, so MapLibre and the MASTER face both measure as an empty canvas and
# a check built on that instrument would pass or fail for reasons that have
# nothing to do with the surface. These pin the opt-in and the failure.
class WebglSurfacesCheckTest < Minitest::Test
  # The check resolves paths from the repo root, not from RAILS/.
  REPO = File.expand_path("../..", __dir__)
  CHECKS = File.join(REPO, "MASTER", "checks")

  def test_the_manifest_registers_it_under_the_rendered_suite
    row = YAML.safe_load_file(File.join(CHECKS, "checks.yml")).fetch("webgl_surfaces")

    assert_equal "lib/rendered/webgl_surfaces", row.fetch("require")
    assert_equal "Deploy::WebglSurfacesCheck", row.fetch("class")
    assert_equal "rendered_suite", row.fetch("covered_by")
  end

  def test_the_suite_runs_it
    source = File.read(File.join(CHECKS, "lib", "rendered_suite.rb"))

    assert_includes source, "rendered/webgl_surfaces"
    assert_includes source, "WebglSurfacesCheck"
  end

  # The opt-in is per session. Every other check keeps --disable-gpu, because
  # software GL is slow and rasterises text differently: dropping it globally
  # would change what the layout and CSS checks measure. The flags are built
  # where Chrome is launched; the session takes the keyword that selects them.
  def test_swiftshader_is_opt_in_and_disable_gpu_is_the_default
    flags = File.read(File.join(CHECKS, "support", "chrome_process.rb"))
    session = File.read(File.join(CHECKS, "support", "cdp_session.rb"))

    assert_match(/@webgl \?.*swiftshader.*disable-gpu/m, flags,
                 "the flag has to be a branch, not a replacement")
    assert_includes session, "def initialize(host_map: {}, timeout: DEFAULT_TIMEOUT, webgl: false)"
  end

  # A check that cannot fail is not a check. brgen's own front page has no WebGL
  # canvas, so pointed at it this must fail rather than pass quietly.
  def test_it_fails_on_a_surface_that_draws_no_webgl
    skip "no Chrome" unless Deploy::CdpSession.available?
    ports = Deploy::GeometryProbe.app_ports(root: REPO)
    skip "brgen not listening" unless CrawlSupport.port_open?("127.0.0.1", ports["brgen"].to_i)

    check = Class.new(Deploy::WebglSurfacesCheck) do
      surface = { app: "brgen", host: "brgen.no", path: "/session/new", label: "no_canvas_here" }
      const_set(:SURFACES, [surface].freeze)
      def host_map(ports) = { "brgen.no" => "127.0.0.1:#{ports['brgen']}" }
    end

    result = check.run

    refute_empty result.failures, "a page with no WebGL canvas has to fail this check"
    assert_match(/no canvas|no WebGL context/, result.failures.first)
  end
end
