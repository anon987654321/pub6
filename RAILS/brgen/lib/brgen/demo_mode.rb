# frozen_string_literal: true

require "securerandom"

module Brgen
  # Synthetic community activity is for development/test or a visibly disclosed
  # demo deployment. Production does not opt in by default.
  module DemoMode
    module_function

    def disclosure_enabled?(env: ENV)
      env["BRGEN_DEMO_MODE"] == "1" &&
        env["BRGEN_DEMO_NOTICE"] == "1"
    end

    def seed_allowed?(environment: Rails.env.to_s, env: ENV)
      %w[development test].include?(environment.to_s) || disclosure_enabled?(env:)
    end

    # Local fixtures share one known password; a deployed demo account must not.
    def account_password(environment: Rails.env.to_s)
      %w[development test].include?(environment.to_s) ? "password123" : SecureRandom.base58(32)
    end
  end
end
