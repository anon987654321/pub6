# frozen_string_literal: true

# The IndexNow key file, served at the root so a search engine can prove this
# host controls the key it submits with. The value is public by design; see
# Shared::IndexNow.
class IndexNowKeysController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    key = Shared::IndexNow.key
    return head :not_found if key.nil?
    return head :not_found unless ActiveSupport::SecurityUtils.secure_compare(params[:key].to_s, key)

    render plain: "#{key}\n", content_type: "text/plain"
  end
end
