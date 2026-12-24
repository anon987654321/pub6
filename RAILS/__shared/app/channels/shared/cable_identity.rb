# frozen_string_literal: true

module Shared
  # Identifies an ActionCable connection from the signed session cookie.
  #
  # Every app had the same connect/set_current_user pair. brgen additionally
  # accepts soft guests, so set_current_user is written to be overridden with a
  # `super` call — it returns true/false rather than the assignment's value so
  # an override can tell "found" from "keep looking".
  module CableIdentity
    extend ActiveSupport::Concern

    included do
      identified_by :current_user
    end

    def connect
      set_current_user || allow_anonymous_connection? || reject_unauthorized_connection
    end

    private

    # An app whose public pages are live (brgen's front page and post pages)
    # answers true and keeps its private streams to itself in the channel; the
    # default refuses a connection with nobody behind it.
    def allow_anonymous_connection? = false

    def set_current_user
      # The user loads with the session, as Shared::Authentication loads it;
      # strict loading refuses the lazy read the next line makes.
      # A sign-in that still owes its code gets no live stream either.
      session_record, awaiting_code = Session.from_cookie(cookies.signed[:session_id])
      return false if session_record.nil? || awaiting_code

      self.current_user = session_record.user
      true
    end
  end
end
