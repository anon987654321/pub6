# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../lib/melody"
require_relative "../dilla"

class TestMelodyGrammar < Minitest::Test
  def grid(length = 32, notes: nil)
    Array.new(length) { |index| notes ? [notes] : [60 + (index % 12)] }
  end

  def test_profiles_load
    assert Dilla.melody_profile("dilla").cells.any?
    assert Dilla.melody_profile("techno").cells.any?
  end

  def test_generation_is_deterministic_and_bounded
    profile = Dilla.melody_profile("dilla")
    keys = grid
    left = Dilla::Melody.generate(profile:, keys_midi: keys, cycles: 2, step_s: 0.125, rng: Random.new(7))
    right = Dilla::Melody.generate(profile:, keys_midi: keys, cycles: 2, step_s: 0.125, rng: Random.new(7))

    assert_equal left, right
    refute_empty left
    assert left.all? { |event| event[:start] >= 0 && event[:dur] > 0 && event[:midi].between?(24, 96) && event[:vel].between?(0.05, 1.0) }
    assert left.any? { |event| event[:meta][:answer] }
  end

  def test_notes_fall_back_to_the_nearest_grid_slot
    profile = Dilla.melody_profile("dilla")
    keys = Array.new(16)
    keys[4] = [62]
    keys[11] = [67]

    events = Dilla::Melody.generate(profile:, keys_midi: keys, cycles: 1, step_s: 0.25, rng: Random.new(3))

    refute_empty events
    assert events.all? { |event| event[:start] < 16 * 0.25 }
  end

  def test_techno_loops_use_non_sixteen_step_cycles
    techno = Dilla.send(:techno_progressions).select { |piece| piece["source"] == "techno" }

    refute_empty techno
    assert techno.all? { |piece| piece["drum_grid"].is_a?(Hash) }
    assert techno.any? { |piece| (piece["loop_bars"] * 16).to_i != 16 }
  end
end