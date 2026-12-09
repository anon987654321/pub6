# frozen_string_literal: true

module Rails
  # Rails resolves this constant by bare name, so the class must exist in each
  # app; the app owns only the copy on its offline page.
  class PwaController < ApplicationController
    include Shared::PwaServing

    private

    def pwa_app_name = "BSDports"
    def pwa_storage_key = "bsdports"
  end
end
