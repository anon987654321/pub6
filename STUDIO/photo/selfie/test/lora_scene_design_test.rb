# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../quality"

# A sitting declares its photographic decisions. Optical flaws are optional.
class TestStudioLoraSceneDesign < Minitest::Test
  Quality = Studio::Lora::Quality

  def test_editorial_directions_compile_distinct_photographs
    recipes = %w[presence gesture intimacy counterpoint].map do |direction|
      Studio::Lora::Selfie.directional_recipe(1, direction:)
    end
    assert_equal 4, recipes.map { |recipe| recipe.fetch("scene") }.uniq.size
    assert_equal %w[presence gesture intimacy counterpoint], recipes.map { |recipe| recipe.fetch("direction") }
    recipes.each { |recipe| assert_includes recipe.fetch("scene"), "visible pores" }
  end

  def test_underground_direction_has_24_distinct_compiled_sittings
    recipes = (1..24).map { |number| Studio::Lora::Selfie.directional_recipe(number, direction: "underground") }
    assert_equal 24, recipes.map { |recipe| recipe.fetch("scene") }.uniq.length
    assert_equal 8, recipes.first(8).map { |recipe| recipe.fetch("shot").fetch("scene") }.uniq.length
    recipes.each do |recipe|
      assert_includes recipe.fetch("scene"), "visible pores"
      assert_includes Studio::Lora::Craft::LABORATORY, recipe.fetch("preset")
      assert_equal "underground", recipe.fetch("direction")
    end
  end

  def test_every_shipped_sitting_declares_all_required_axes
    report = Quality.audit_scene_design
    assert_equal "PASS", report.fetch("state")
    assert_equal 28, report.fetch("scene_count")
    failures = report.fetch("scenes").select { |row| row["state"] == "FAIL" }
    assert_empty failures, failures.map { |row| "#{row["id"]}: #{row["missing"].join(", ")}" }.join("; ")
  end

  def test_a_sitting_missing_axes_fails_with_the_axes_named
    body = "a portrait of the subject in a room, 50mm"
    report = Quality.audit_scene_design(scenes: [body], subject_scenes: {})
    assert_equal "FAIL", report.fetch("state")
    missing = report.fetch("scenes").first.fetch("missing")
    assert_includes missing, "framing"
    assert_includes missing, "light"
    assert_includes missing, "moment"
    assert_includes missing, "eye_line"
    refute_includes missing, "flaw"
    refute_includes missing, "lens_or_distance"
  end

  def test_clean_portrait_does_not_require_a_manufactured_defect
    body = "head-and-shoulders portrait, 85mm, diffuse daylight, resting expression, eyes on the lens"
    assert_equal "PASS", Quality.audit_scene_design(scenes: [body], subject_scenes: {}).fetch("state")
  end

  def test_distance_satisfies_the_projection_axis_without_a_lens_label
    body = "a head-and-shoulders portrait from three metres, soft window light, " \
           "a quiet smile, eyes on the lens, rain on the lens blurring one edge"
    report = Quality.audit_scene_design(scenes: [body], subject_scenes: {})
    assert_equal "PASS", report.fetch("state")
  end

  def test_eye_line_accepts_direct_to_lens_phrasing
    body = "a waist-up portrait, 85mm, hard daylight, an amused expression, " \
           "intimate direct-to-lens framing, the horizon a degree off level"
    report = Quality.audit_scene_design(scenes: [body], subject_scenes: {})
    assert_equal "PASS", report.fetch("state")
  end
end
