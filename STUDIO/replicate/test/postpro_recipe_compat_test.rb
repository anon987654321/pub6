# frozen_string_literal: true

require_relative "minitest_helper"
require_relative "../../postpro/lib/recipe"

class TestPostproRecipeCompat < Minitest::Test
  LEGACY_SAMPLE = {
    "film_grain" => 0.5,
    "sepia" => 0.3,
    "film_scratches" => 0.4,
    "soft_focus" => 0.6,
    "teal_and_orange" => 0.4
  }.freeze

  def test_legacy_pub_sample_recipe_remains_reachable
    unknown = LEGACY_SAMPLE.keys - RECIPE_ALLOWED
    assert_empty unknown, "legacy sample recipe keys must remain in RECIPE_ALLOWED: #{unknown.join(', ')}"
  end
end

require_relative "../../postpro/constitution"

class TestPostproConstitution < Minitest::Test
  def test_current_constitution_allows_an_unchanged_control_or_single_effect
    assert Postpro::Constitution.verify_law_catalog!
    assert Postpro::Constitution.verify_chain!(chain: [], stage_rank: {})
    assert Postpro::Constitution.verify_chain!(chain: [["film_curve", {}]], stage_rank: {"film_curve" => 1})
  end

  def test_restraint_does_not_waive_physical_order_or_known_effects
    assert_raises(ArgumentError) do
      Postpro::Constitution.verify_chain!(chain: [["unknown", {}]], stage_rank: {})
    end
    assert_raises(ArgumentError) do
      Postpro::Constitution.verify_chain!(chain: [["grain", {}], ["film_curve", {}]], stage_rank: {"grain" => 2, "film_curve" => 1})
    end
  end
end

require_relative "../../postpro/lib/pipeline"
require_relative "../../postpro/lib/presets"
require_relative "../../postpro/lib/presets_more"
require_relative "../../postpro/lib/effects_finish"

class TestEditorialDevelopment < Minitest::Test
  def test_empty_recipe_returns_the_same_decoded_image_without_grading
    image = Object.new
    request = Struct.new(:image, :preset_name, :recipe).new(image, nil, [])
    assert_same image, graded_variation(request)
    assert_equal "control", variation_suffix(request)
  end

  def test_recipe_without_grain_does_not_invent_it
    image = Object.new
    assert_same image, finish_with_grain(image, [])
  end

  def test_regional_recipe_requires_a_valid_explicit_mask
    region = { "x" => 0.5, "y" => 0.4, "radius_x" => 0.2, "radius_y" => 0.3, "stops" => 0.5 }
    assert_equal [0.5, 0.4, 0.2, 0.3, 0.5], local_print_region(region)
    assert_raises(ArgumentError) { local_print_region(nil) }
    assert_raises(ArgumentError) { local_print_region(region.merge("radius_x" => 0)) }
    assert_raises(ArgumentError) { local_print_region(region.merge("stops" => Float::INFINITY)) }
    assert_raises(ArgumentError) { local_print_region(region.merge("x" => 1.5)) }
    assert local_only_recipe?([["local_dodge_burn", { "region" => region }]])
    refute local_only_recipe?([["film_curve", {}], ["local_dodge_burn", { "region" => region }]])
    image = Object.new
    assert_same image, local_dodge_burn(image, region.merge("stops" => 0))
  end

  def test_restrained_prints_avoid_decorative_effects_and_unused_temperature
    %i[silver_presence silver_depth chromatic_restraint].each do |name|
      preset = PRESETS.fetch(name)
      assert_includes preset.fetch(:fx), "film_curve"
      assert_empty preset.fetch(:fx) & %w[optical_blur halation bloom_pro dust_and_hair]
      refute preset.key?(:temp)
    end
  end
end
