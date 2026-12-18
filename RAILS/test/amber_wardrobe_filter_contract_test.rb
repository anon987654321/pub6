# frozen_string_literal: true

require "minitest/autorun"
require "pathname"

# The wardrobe category filter used to hide loaded cards with a page-local
# `filter` controller; it now submits the GET form through the shared
# auto-submit controller so the server filters, and infinite scroll appends
# filtered pages. That swap changed the markup, the controller name and the
# import path at once and no test named any of them, so nothing would have
# failed if the select had been left pointing at a controller nobody registers.
class AmberWardrobeFilterContractTest < Minitest::Test
  ROOT = Pathname.new(File.expand_path("..", __dir__))
  PARTIAL = ROOT.join("amber/app/views/items/_live_search_results.html.erb")
  CONTROLLERS = ROOT.join("amber/app/javascript/controllers")
  INDEX = CONTROLLERS.join("index.js")
  BOOT = ROOT.join("__shared/frontend/stimulus_boot.js")
  IMPORTMAP = ROOT.join("__shared/config/importmap_baseline.rb")
  VENDOR = ROOT.join("__shared/vendor/javascript")

  def test_the_category_select_submits_the_form_on_change
    partial = PARTIAL.read

    assert_includes partial, 'data: { action: "change->auto-submit#submit" }'
    assert_includes partial, "data: { controller: \"auto-submit\", auto_submit_delay_value: 0, turbo_frame: \"_top\" }"
  end

  def test_the_form_is_a_get_the_server_filters_with
    partial = PARTIAL.read

    assert_includes partial, "form_with url: items_path, method: :get"
    assert_includes partial, "hidden_field_tag :lifecycle"
    assert_includes partial, "hidden_field_tag :usage"
  end

  def test_the_controller_the_select_names_is_registered_and_resolvable
    assert_includes BOOT.read, %([ "auto-submit", AutoSubmit ])
    assert_includes INDEX.read, "bootPub5Stimulus(application)"

    importmap = IMPORTMAP.read
    assert_includes importmap, 'pin("@stimulus-components/#{name}", to: "@stimulus-components--#{name}.js")'
    pinned = importmap[%r{%w\[(.*?)\]\.each \{ \|name\| sc_pin\.call\(name\) \}}m, 1].to_s.split
    assert_includes pinned, "auto-submit", "auto-submit is not pinned, so the shared boot cannot import it"
    assert VENDOR.join("@stimulus-components--auto-submit.js").file?,
           "auto-submit is pinned to a file the importmap does not vendor"
  end

  def test_the_retired_filter_controller_is_gone
    refute CONTROLLERS.join("filter_controller.js").exist?
    refute_includes PARTIAL.read, "filter#"
    refute_includes INDEX.read, "filter"
  end
end
