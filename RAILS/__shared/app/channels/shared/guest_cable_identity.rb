# frozen_string_literal: true

module Shared
  # A soft guest holds a live cable connection: the session carries
  # guest_user_id without a signed Session row. Apps that serve guests over
  # ActionCable include this after Shared::CableIdentity; the signed-session
  # check stays there, and `super` runs it first.
  module GuestCableIdentity
    private

    def set_current_user
      return true if super

      guest_id = request.session[:guest_user_id]
      return false unless guest_id

      guest = User.find_by(id: guest_id, guest: true)
      return false unless guest

      self.current_user = guest
      true
    end
  end
end
