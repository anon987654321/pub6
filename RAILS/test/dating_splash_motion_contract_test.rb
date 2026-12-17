# frozen_string_literal: true

require "minitest/autorun"

# Proposal 3.2: dating first screen is not a particle field, but MOTION still
# applies. Reduced motion must stop the trail; the still silhouette must remain.
class DatingSplashMotionContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SPLASH = File.join(ROOT, "brgen/app/assets/stylesheets/_dating_splash.scss")

  def test_reduced_motion_stops_heart_trail
    source = File.read(SPLASH)
    assert_match(
      /@media \(prefers-reduced-motion: reduce\) \{\s*\.dating_splash_heart \{ --heart-trail-duration: 0s; \}/m,
      source,
      "dating splash must zero --heart-trail-duration under prefers-reduced-motion"
    )
  end

  def test_still_silhouette_for_unupgraded_doodle
    source = File.read(SPLASH)
    assert_match(/css-doodle:not\(:defined\)/, source)
    assert_match(/--heart-trail-mask/, source)
    assert_match(/mask: var\(--heart-trail-mask\)/, source)
  end

  def test_no_decorative_blur_on_splash_heart
    source = File.read(SPLASH)
    refute_match(/filter:\s*blur|box-shadow:\s*[^;]*blur/, source,
                 "dating splash heart must not soft-blur the mark")
  end
end
