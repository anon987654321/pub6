# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/probe"

class TestProbe < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_a_named_host_and_its_subdomains_resolve_to_this_machine
    assert_equal "MAP brgen.no 127.0.0.1, MAP *.brgen.no 127.0.0.1",
                 Master::Probe.resolver_rules("http://markedsplass.brgen.no:3000/listings")
    assert_nil Master::Probe.resolver_rules("http://127.0.0.1:3000/")
    assert_nil Master::Probe.resolver_rules("http://localhost:3000/")
  end

  def test_source_hints_point_at_the_stylesheet_line_that_carries_the_selector
    css = File.join(@dir, "RAILS", "city", "app", "assets", "stylesheets")
    FileUtils.mkdir_p(css)
    File.write(File.join(css, "_rail.scss"), ".x {}\nbody.market  .deal-grid.rail {\n  grid-template-columns: none;\n}\n")
    assert_equal ["RAILS/city/app/assets/stylesheets/_rail.scss:2"],
                 Master::Probe.source_hints(@dir, "body.market .deal-grid.rail")
    assert_empty Master::Probe.source_hints(@dir, "*, ::before, ::after")
  end

  def test_a_probe_needs_a_url_a_selector_and_a_known_theme
    assert_raises(ArgumentError) { Master::Probe.new(root: @dir, url: "", selectors: [".x"]) }
    assert_raises(ArgumentError) { Master::Probe.new(root: @dir, url: "http://a.no/", selectors: []) }
    assert_raises(ArgumentError) { Master::Probe.new(root: @dir, url: "http://a.no/", selectors: [".x"], theme: "sepia") }
  end

  def test_the_commit_hook_allows_exactly_the_root_contract_projections
    hook = File.read(File.expand_path("../../.githooks/pre-commit", __dir__))
    listed = hook[/CONTRACT_PROJECTIONS = %w\[(.*?)\]/m, 1].split
    root_entries = Master::Constitution::ENTRY_PATHS.reject { |path| path.start_with?("MASTER/") }
    assert_equal root_entries.sort, listed.sort
  end
end
