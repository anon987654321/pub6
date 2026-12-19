# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"

class TestSampleMotif < Minitest::Test
  def synthetic_samples(seconds = 1.2)
    n = (seconds * Dilla::SAMPLE_RATE).to_i
    rng = Random.new(7)
    Array.new(n) { rng.rand * 0.2 - 0.1 }
  end

  def test_build_motif_stays_inside_the_degree_range
    motif = Dilla::SampleFlip.build_motif(Random.new(3))
    assert motif.any?
    motif.each do |note|
      assert_operator Dilla::SampleFlip::DEGREE_FLOOR, :<=, note[:degree]
      assert_operator note[:degree], :<=, Dilla::SampleFlip::DEGREE_CEILING
      assert_includes [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], note[:step]
    end
  end

  def test_answer_differs_from_the_call
    Dilla::SampleFlip::FIGURES.each do |figure|
      refute_equal figure, Dilla::SampleFlip.answer(figure)
    end
  end

  def test_plan_phrases_is_deterministic_and_in_range
    slice_data = Dilla::SampleFlip.slices_for(synthetic_samples, 4)
    chords = [[0, 4, 7], [5, 9, 0], [0, 3, 5], [7, 11, 2]]
    left = Dilla::SampleFlip.plan_phrases(slice_data, chords, bars: 8, seed: 123)
    right = Dilla::SampleFlip.plan_phrases(slice_data, chords, bars: 8, seed: 123)

    refute_empty left
    assert_equal left, right
    left.each do |event|
      assert_operator event[:slice_index], :>=, 0
      assert_operator event[:slice_index], :<, 4
      assert_includes (0...8), event[:bar]
      assert_includes (0...16), event[:step]
      assert_operator event[:gain], :>, 0
    end
  end

  def test_plan_phrases_does_not_repeat_a_slice_immediately
    slice_data = Dilla::SampleFlip.slices_for(synthetic_samples, 4)
    chords = [[0, 4, 7], [5, 9, 0], [0, 3, 5], [7, 11, 2]]
    events = Dilla::SampleFlip.plan_phrases(slice_data, chords, bars: 8, seed: 99)

    events.each_cons(2) do |previous, current|
      refute_equal previous[:slice_index], current[:slice_index]
    end
  end
end