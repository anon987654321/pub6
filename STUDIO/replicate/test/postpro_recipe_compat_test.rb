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
