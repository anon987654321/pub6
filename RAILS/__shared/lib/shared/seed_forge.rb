# frozen_string_literal: true

require "pathname"
require "yaml"
require "shared/contracts"

module Shared
  module SeedForge
    DEFAULT_SEED = 20_260_928

    class << self
      def boot!
        config = YAML.safe_load_file(config_path, permitted_classes: [], aliases: false)
        seed = ENV.fetch(config.fetch("policy").fetch("seed_env"), DEFAULT_SEED).to_i
        Kernel.srand(seed)
        Faker::Config.random = Random.new(seed) if defined?(Faker)
        seed
      end

      def config_path
        configured = ENV["SEED_FORGE_CONFIG"].to_s
        return Pathname(configured).expand_path if configured != ""

        # The engine-relative walk is wrong on the box (/home/<app>/__shared): it
        # landed outside the checkout and the seeds step died.
        Pathname(Shared::Contracts.root).join("RAILS", "__shared", "config", "seed_forge.yml")
      end
    end
  end
end
