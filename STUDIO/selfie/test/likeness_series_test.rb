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

  def test_references_name_five_frontal_crops
    assert_equal %w[01 15 02 33 14], Series::REFERENCES
  end
end
