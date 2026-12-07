# frozen_string_literal: true

module Shared
  # Seeds draw from one pinned random source, so a recorded route contract
  # reproduces against the next fresh seed. SEED_FORGE_SEED overrides the seed.
  module SeedForge
    DEFAULT_SEED = 20_260_928
    SEED_ENV = "SEED_FORGE_SEED"

    def self.boot!(env: ENV)
      seed = Integer(env.fetch(SEED_ENV, DEFAULT_SEED))
      Kernel.srand(seed)
      Faker::Config.random = Random.new(seed) if defined?(Faker)
      seed
    end
  end
end
