# frozen_string_literal: true

module Shared
  class OnboardingArtworkJob < ApplicationJob
    queue_as :bulk

    limits_concurrency to: 1,
      key: ->(surface:, city_name:) { "onboarding-artwork-#{surface}-#{city_name.to_s.downcase}" },
      duration: 15.minutes,
      on_conflict: :discard

    # The hour the enqueue claimed is left to run out. Releasing it here made
    # every visit after a failed attempt order, and pay for, another picture.
    def perform(surface:, city_name:)
      Shared::OnboardingArtwork.generate(surface:, city: city_name)
    end
  end
end
