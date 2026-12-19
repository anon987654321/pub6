# frozen_string_literal: true

module Shared
  module FingerprintsActions
    extend ActiveSupport::Concern

    def create
      fingerprint = params[:fingerprint].to_s.downcase
      return head :bad_request unless fingerprint.match?(/\A[0-9a-f]{64}\z/)

      # The fingerprint is an identity-family cookie: it now writes the one
      # session policy shape, so anonymous attribution is apex-scoped like the
      # session cookies it belongs to instead of host-only.
      cookies.signed.permanent[:browser_fingerprint] = {
        value: fingerprint, **Shared::SessionPolicy.flags,
      }
      head :no_content
    end
  end
end
