# frozen_string_literal: true

module Shared
  class AffiliateHealthJob < ApplicationJob
    queue_as :bulk

    def perform
      snapshot = Shared::AffiliateHealth.snapshot
      return unless Shared::AffiliateHealth.alert?(snapshot:)

      message = Shared::AffiliateHealth.message(app:, snapshot:)
      Rails.logger.warn(message)
      Shared::EventEmitter.call("affiliate.catalog.health", message:, **snapshot) if defined?(Shared::EventEmitter)
    end

    private

    def app = Rails.application.class.module_parent_name.downcase
  end
end
