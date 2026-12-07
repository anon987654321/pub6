# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../lib/shared/seed_forge"

class SeedForgeTest < Minitest::Test
  def test_boots_without_reading_master_and_repeats_its_draws
    assert_equal Shared::SeedForge::DEFAULT_SEED, Shared::SeedForge.boot!(env: {})
    first = Array.new(3) { rand(1_000) }
    Shared::SeedForge.boot!(env: {})
    assert_equal first, Array.new(3) { rand(1_000) }
  end

  def test_the_environment_overrides_the_seed
    assert_equal 7, Shared::SeedForge.boot!(env: { "SEED_FORGE_SEED" => "7" })
    assert_raises(ArgumentError) { Shared::SeedForge.boot!(env: { "SEED_FORGE_SEED" => "seven" }) }
  end
end
