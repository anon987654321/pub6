# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"

# A variation may thin the surface, but the kick, snare, bass, chord and
# supplied melody carry the identity of the phrase and must survive every
# seed. The selection is seeded, so the same seed repeats the same take.
class TestDillaComposition < Minitest::Test
  def event(lane, time, vel: 0.7)
    Dilla::Event.new(time, 0.1, lane, 60, vel, nil)
  end

  def core
    {
      kick: [event(:kick, 0.0), event(:kick, 1.0)],
      snare: [event(:snare, 0.5)],
      bass: [event(:bass, 0.25)],
      chord: [event(:chord, 0.0)],
      melody: [event(:melody, 0.75)]
    }
  end

  def surface
    64.times.map { |index| event(:hats, index * 0.01) }
  end

  def test_variation_keeps_the_rhythmic_core
    form = Dilla::CompositionForm.new("arc", bars: 8)
    kept = form.apply(core.merge(hats: surface), bar_seconds: 2.0, seed: 99)

    core.each do |lane, notes|
      assert_equal notes.map(&:time), kept.fetch(lane).map(&:time), "#{lane} keeps every hit"
    end
    assert_operator kept.fetch(:hats).size, :<, surface.size, "the variation thins the surface"
  end

  def test_a_seed_repeats_the_same_variation
    form = Dilla::CompositionForm.new("arc", bars: 8)
    events = core.merge(hats: surface)

    first = form.apply(events, bar_seconds: 2.0, seed: 4242)
    second = form.apply(events, bar_seconds: 2.0, seed: 4242)

    assert_equal first.transform_values { |notes| notes.map(&:time) },
                 second.transform_values { |notes| notes.map(&:time) }
  end
end
