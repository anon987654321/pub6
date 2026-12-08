# frozen_string_literal: true

require "securerandom"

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

    # Local fixtures share one known password; a deployed account must not.
    def self.account_password(environment: Rails.env.to_s)
      %w[development test].include?(environment.to_s) ? "password123" : SecureRandom.alphanumeric(32)
    end
  end
end
