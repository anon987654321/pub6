# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../likeness_series"

class LikenessSeriesTest < Minitest::Test
  Series = Studio::Lora::LikenessSeries

  def test_prompt_leads_with_identity_then_the_sitting
    assert_equal Series::LEAD + "a portrait", Series.prompt("a portrait")
  end

  def test_a_scene_without_the_skin_clause_is_left_alone
    assert_equal Series::LEAD + "plain scene", Series.prompt("plain scene")
  end

  def test_waves_never_exceed_six_renders
    waves = Series.waves((1..32).to_a)

    assert_equal [6, 6, 6, 6, 6, 2], waves.map(&:size)
    assert_equal (1..32).to_a, waves.flatten
  end

  def test_sittings_name_distinct_directions_across_a_cycle
    sittings = Series.sittings(1..8, subject: "ragnhild")

    assert_equal 8, sittings.size
    assert_equal Series::DIRECTIONS, sittings.map { _1["direction"] }
    assert sittings.all? { _1["prompt"].start_with?(Series::LEAD) }
    # "varied" draws the operator's own per-subject scenes, which carry no skin clause.
    assert sittings.reject { _1["direction"] == "varied" }.all? { _1["prompt"].include?(Studio::Lora::Craft::SKIN_SOFT) }
    refute Series.sittings(1..1, subject: "johann").first["prompt"].include?(Studio::Lora::Craft::SKIN_SOFT)
  end

  def test_the_archive_briefs_render_authored_sittings
    shoots = Series.sittings(1..3, subject: "ragnhild", brief: "shoots")

    assert_equal [1, 2, 3], shoots.map { _1["number"] }
    assert shoots.all? { _1["prompt"].start_with?(Series::LEAD) && !_1["title"].to_s.empty? }
    assert_equal 24, Studio::Lora::Guides.load.fetch("historical_sittings").fetch("ideas").count { _1["set"] == "warp" }
  end

  def test_the_press_brief_carries_no_skin_clause
    warp = Series.sittings(1..2, subject: "ragnhild", brief: "warp")

    assert warp.all? { _1["prompt"].start_with?(Series::LEAD_IDENTITY) }
    refute warp.any? { _1["prompt"].include?("rested skin") }
  end

  def test_an_unknown_brief_is_refused
    assert_raises(ArgumentError) { Series.sittings(1..1, subject: "ragnhild", brief: "glamour") }
  end

  def test_references_name_five_frontal_crops
    assert_equal %w[01 15 02 33 14], Series::REFERENCES
  end
end
