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

  def test_each_still_model_reads_its_references_under_its_own_key
    model, input = Series.still_request("p", %w[a b], choice: "seedream")
    assert_equal "bytedance/seedream-4", model
    assert_equal %w[a b], input.fetch("image_input")
    assert_equal "3:4", input.fetch("aspect_ratio")
    model, input = Series.still_request("p", %w[a], choice: "flux")
    assert_equal "black-forest-labs/flux-3.1-image", model
    assert_equal %w[a], input.fetch("images")
    assert_equal "4MP", input.fetch("resolution")
    assert_raises(ArgumentError) { Series.still_request("p", [], choice: "nope") }
  end

  def test_clips_use_kling_with_a_start_image
    assert_equal "kwaivgi/kling-v2.5-turbo-pro", Series::CLIP_MODEL
    input = Series.clip_input("frame")
    assert_equal "frame", input.fetch("start_image")
    assert_equal 5, input.fetch("duration")
  end

  def test_every_assembly_names_the_whole_crew
    keys = %w[house wardrobe hair_makeup set light camera direction]
    refute_empty Series.assemblies
    Series.assemblies.each do |name|
      prompt = Series.assembly_prompt(name)
      keys.each { |key| assert Studio::Lora::Guides.assemblies.fetch(name).key?(key), "#{name} lacks #{key}" }
      assert prompt.start_with?(Series::LEAD), name
      assert_includes prompt, "Light:"
      assert_includes prompt, "warm genuine happy expression"
    end
    assert_equal %w[fashion fashion fashion] + ["record label"] * 3, Series.assemblies.map { Studio::Lora::Guides.assemblies.dig(_1, "house") }
    assert_raises(ArgumentError) { Series.assembly_prompt("nope") }
  end

  def test_flux_is_the_default_still_model
    assert_equal "flux", Series::DEFAULT_STILL
    assert_equal "black-forest-labs/flux-3.1-image", Series.still_request("p", %w[a]).first
  end

  def test_the_cut_overlaps_each_shot_by_one_cross_fade
    graph, total = Series.cut_filter([5.0, 5.0, 4.0])
    assert_in_delta 13.0, total, 0.001
    assert_includes graph, "[0][1]xfade=transition=fade:duration=0.5:offset=4.5[x0]"
    assert_includes graph, "[x0][2]xfade=transition=fade:duration=0.5:offset=9.0[x1]"
    assert_match(/fade=t=out:st=12.2:d=0.8,format=yuv420p\[v\]\z/, graph)
  end
end
