# frozen_string_literal: true

class InternalController < ApplicationController
  include Shared::InternalStatus

  def status
    render json: internal_status_metadata.merge(
      ports: Port.count,
      categories: Category.count,
      platforms: Platform.count,
      advisories: (defined?(SecurityAdvisory) ? SecurityAdvisory.count : 0),
      master_client: Contracts::MasterClient.configured?,
    )
  end

  private

  def internal_app_name = "bsdports"
end
