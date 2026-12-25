# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    include Shared::CableIdentity
    include Shared::GuestCableIdentity

    private

    # Signed-out visitors read the front page and post pages live too. They
    # connect as nobody, and PublicStreams lets them subscribe to those pages'
    # streams and to nothing else.
    def allow_anonymous_connection? = true
  end
end
