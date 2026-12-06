# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../MASTER/checks/lib/rendered/rendered_geometry"
require_relative "../../../OPENBSD/lib/check_result"

# The rules RenderedGeometryCheck reads off a probe payload: visual dominance,
# action weight, duplicate navigation and search, column width drift, and an
# action lost inside a card.
#
# Each rule needs Chrome and a booted app to measure anything real, so every test
# hands the rule the element list the probe returns and asks two questions: does
# a payload carrying the defect name it, and does the nearest correct payload
# stay quiet?
class GeometryDetectorsTest < Minitest::Test
  CHECK = Deploy::RenderedGeometryCheck

  # A phone-sized surface, fixed so a finding names the rule and not the
  # viewport it was measured in.
  def surface
    Deploy::GeometryProbe::Surface.new(app: "brgen", label: "core", host: nil, path: "/", viewport: "mobile",
                                       width: 390, height: 844, snapshot: false, port: 38_182)
  end

  def check_findings
    check = CHECK.new
    check.instance_variable_set(:@result, CHECK::Result.new)
    check.instance_variable_set(:@rules, Operator::MasterDesign.blocks(CHECK::MASTER_RULES))
    yield check
    check.instance_variable_get(:@result).soft_failures
  end

  # rect is [x, y, w, h].
  def box(key, rect, fill: "#1a1a1a", under: "#000000", **extra)
    { "key" => key, "tag" => extra.delete(:tag) || "div", "visible" => true, "onscreen" => true,
      "frect" => %w[x y w h].zip(rect).to_h,
      "fill" => !fill.nil?, "bg" => fill || under, "under" => fill && under }.merge(extra.transform_keys(&:to_s))
  end

  def page(*boxes) = [box("header.page-header", [0, 0, 390, 56]), *boxes]

  def dominance(elements) = check_findings { |check| check.check_dominance(surface, elements) }

  def test_dominance_names_a_white_banner_that_outweighs_the_screen
    found = dominance(page(box("div.promo-banner", [0, 80, 390, 300], fill: "#ffffff"),
                           box("button.button.button--primary", [16, 400, 120, 44], fill: "#f2f2f2")))

    assert_equal 1, found.size, found.inspect
    assert_match(/div\.promo-banner carries \d+% of the visual weight of 3 painted boxes/, found.first)
  end

  def test_dominance_spares_the_primary_action_when_it_is_the_heaviest_box
    assert_empty dominance(page(box("button.button.button--primary", [16, 400, 358, 120], fill: "#ffffff"),
                                box("span.badge", [16, 80, 60, 24], fill: "#333333")))
  end

  # The shell or a full-bleed main paints the ground, and a ground always wins.
  def test_dominance_reads_a_viewport_sized_box_as_ground_not_figure
    assert_empty dominance(page(box("main#main-content", [0, 0, 390, 844], fill: "#ffffff"),
                                box("div.promo-banner", [0, 80, 390, 150], fill: "#ffffff"),
                                box("button.button.button--primary", [0, 400, 390, 200], fill: "#ffffff")))
  end

  # A subtle header is most of a page that paints almost nothing, and still light.
  def test_dominance_ignores_a_large_share_of_a_quiet_page
    assert_empty dominance(page(box("span.badge", [16, 80, 60, 24], fill: "#333333"),
                                box("span.chip", [90, 80, 60, 24])))
  end

  def test_dominance_needs_three_painted_boxes_to_call_a_share
    assert_empty dominance([box("div.promo-banner", [0, 80, 390, 300], fill: "#ffffff"),
                            box("span.badge", [16, 400, 60, 24])])
  end

  PRIMARY = "div.actions>button.button.button--primary"
  GHOST = "div.actions>button.button.button-ghost"

  def action(key, x, w, fill, parent: "div.actions", font_weight: "400")
    box(key, [x, 700, w, 44], fill:, tag: "button", parent:, font_weight:)
  end

  def action_weight(elements) = check_findings { |check| check.check_action_weight(surface, elements) }

  def test_action_weight_names_a_ghost_heavier_than_its_primary
    found = action_weight([action(PRIMARY, 16, 100, "#333333"), action(GHOST, 132, 140, "#ffffff")])

    assert_equal 1, found.size, found.inspect
    assert_match(/button\.button\.button-ghost over div\.actions>button\.button\.button--primary/, found.first)
  end

  # Larger but paler is a trade, and a trade is the operator's to make.
  def test_action_weight_leaves_a_trade_between_axes_alone
    assert_empty action_weight([action(PRIMARY, 16, 100, "#ffffff"), action(GHOST, 132, 160, "#333333")])
  end

  def test_action_weight_compares_siblings_only
    assert_empty action_weight([action(PRIMARY, 16, 100, "#333333"),
                                action("nav>button.button", 132, 140, "#ffffff", parent: "nav")])
  end

  def test_action_weight_counts_a_heavier_font_as_an_axis
    found = action_weight([action(PRIMARY, 16, 100, "#333333"),
                           action("div.actions>button.button", 132, 100, "#ffffff", font_weight: "700")])

    assert_match(/button\.button over/, found.join)
  end

  def test_layout_runs_the_weight_and_grammar_checks
    elements = page(box("div.promo-banner", [0, 80, 390, 300], fill: "#ffffff"),
                    action(PRIMARY, 16, 100, "#333333"), action(GHOST, 132, 140, "#ffffff"),
                    search_field("header>form>input"), search_field("main>form>input"))
    found = check_findings { |check| check.check_layout(surface, { "elements" => elements }) }

    %w[dominance action_weight duplicate_search].each do |check|
      assert found.any? { |m| m.start_with?("geometry #{check}:") }, "#{check} did not run: #{found.inspect}"
    end
  end

  def grammar(check, *args)
    check_findings { |subject| subject.public_send(check, surface, *args) }
  end

  def bar(sel, hrefs, onscreen: true, nested: false)
    { "sel" => sel, "hrefs" => hrefs, "onscreen" => onscreen, "nested" => nested }
  end

  TABS = %w[/ /search /notifications /profile].freeze

  def navs(*bars) = grammar(:check_duplicate_nav, { "groups" => [bar("nav.tab-bar", TABS), *bars] })

  def test_duplicate_nav_names_two_bars_offering_the_same_places
    assert_match(/duplicate_nav: .*nav\.tab-bar and nav\.top/, navs(bar("nav.top", TABS + %w[/tv])).join)
  end

  # A closed drawer repeats the tab bar by design, and a tablist inside a bar is the bar.
  def test_duplicate_nav_spares_a_drawer_off_screen_and_a_bar_inside_a_bar
    assert_empty navs(bar("aside>nav", TABS, onscreen: false))
    assert_empty navs(bar("nav>div", TABS, nested: true))
    assert_empty navs(bar("nav.verticals", %w[/tv /dating /maps]))
  end

  def search_field(key, input_type: "search")
    { "key" => key, "tag" => "input", "input_type" => input_type, "search" => true,
      "visible" => true, "onscreen" => true }
  end

  def test_duplicate_search_names_two_search_fields
    found = grammar(:check_duplicate_search, [search_field("header>form>input"), search_field("main>form>input")])

    assert_match(/lays out 2 search fields - header>form>input; main>form>input/, found.join)
  end

  # A search form's own submit button is not a second field.
  def test_duplicate_search_counts_fields_not_their_buttons
    assert_empty grammar(:check_duplicate_search, [search_field("header>form>input"),
                                                   search_field("header>form>input[2]", input_type: "submit")])
  end

  # Each block is [selector, width].
  def drift(*blocks)
    grammar(:check_width_drift, { "main_blocks" => blocks.map { |sel, w| { "sel" => sel, "x" => 0, "w" => w } } })
  end

  def test_width_drift_names_a_section_a_few_pixels_off_the_column
    found = drift(["section.feed", 600], ["section.composer", 600], ["section.trending", 584])

    assert_match(/600px column and 1 block\(s\).*section\.trending 584px/, found.join)
  end

  # A form capped far inside the column is an inset somebody chose; one pixel is rounding.
  def test_width_drift_spares_a_deliberate_inset_and_rounding
    assert_empty drift(["section.feed", 600], ["section.a", 601], ["form.narrow", 400])
  end

  # size is [w, h]; the card is 358 wide at y, h tall.
  def control_in(card_sel, key, size, card_y: 64, card_h: 600)
    { "key" => key, "tag" => "button", "interactive" => true, "visible" => true, "onscreen" => true,
      "card" => { "sel" => card_sel, "x" => 16, "y" => card_y, "w" => 358, "h" => card_h },
      "frect" => { "x" => 16, "y" => 600, "w" => size[0], "h" => size[1] } }
  end

  def lost(*controls) = grammar(:check_lost_action, controls)

  def test_lost_action_names_a_small_button_alone_in_a_screen_sized_card
    found = lost(control_in("section.signup-card", "div>button.button", [44, 44]))

    assert_match(/lost_action: .*section\.signup-card \(358x600\) holds div>button\.button/, found.join)
  end

  def test_lost_action_spares_a_full_width_action_a_small_card_and_a_list
    assert_empty lost(control_in("section.signup-card", "div>button.button", [326, 48]))
    assert_empty lost(control_in("div.mini-card", "div>button.button", [44, 44], card_h: 120))
    assert_empty lost(control_in("article.feed-card", "footer>button", [44, 44]),
                      control_in("article.feed-card", "footer>button[2]", [44, 44], card_y: 700))
  end
end
