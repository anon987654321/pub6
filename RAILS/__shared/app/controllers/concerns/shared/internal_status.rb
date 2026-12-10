# frozen_string_literal: true

module Shared
  # The serving process identifies its running revision independently of the
  # deploy stamp. App-specific status counters remain with their controllers.
  module InternalStatus
    extend ActiveSupport::Concern
    include Shared::InternalTokenAuth
    include Shared::BuildInfoHelper

    def version
      render json: internal_status_metadata.merge(revision: app_revision)
    end

    private

    def internal_status_metadata
      { app: internal_app_name, generated_at: Time.now.utc.iso8601 }
    end
  end
end
