# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"

# Random timing may loosen a performance; it may not move a hit so far that
# the pocket disappears. The seeded stream stays reproducible.
class TestDillaRng < Minitest::Test
  def test_jitter_is_bounded_at_three_sigma
    rng = Dilla::Rng.new(12_345)
    values = 5_000.times.map { rng.jitter_ms(10.0) }

    assert(values.all? { |value| value.between?(-30.0, 30.0) }, "no draw escapes three sigma")
    assert(values.any? { |value| value.abs > 15.0 }, "the ordinary tail is still used")
  end

  def test_a_seed_repeats_the_same_jitter
    first = Dilla::Rng.new(777)
    second = Dilla::Rng.new(777)

    assert_equal 200.times.map { first.jitter_ms(6.0) }, 200.times.map { second.jitter_ms(6.0) }
  end

  def test_zero_sigma_is_exactly_zero
    assert_equal 0.0, Dilla::Rng.new(1).jitter_ms(0.0)
    assert_equal 0.0, Dilla::Rng.new(1).jitter_ms(-2.0)
  end
end
