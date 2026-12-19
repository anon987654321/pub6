# frozen_string_literal: true

module Shared
  # One owner for the session policy. The tree writes three identity cookies:
  # the _app_session store cookie (config/initializers/session_store.rb), the
  # signed session_id cookie and the browser_fingerprint marker (both from the
  # Shared::Authentication and Shared::FingerprintsActions concerns). Each
  # writes the same flag shape from here, so the apex scope, the CSPR-free
  # HttpOnly+SameSite=Lax posture and the production-only Secure flag cannot
  # drift apart again.
  #
  # Expiry is owned here too: Session::MAX_AGE re-exports MAX_AGE, so the
  # read-time check in Shared::Authentication and the nightly prune in
  # Shared::PruneSessionsJob share one value. Rotation stays with
  # start_new_session_for and terminate_session in Shared::Authentication —
  # the only two places that reset_session.
  module SessionPolicy
    # Computed on call, not at load time: rails-shared.rb is required before
    # the environment is settled, so a load-time constant could freeze the
    # wrong production answer.
    def self.flags
      { domain: :all, same_site: :lax, httponly: true, secure: Rails.env.production? }
    end

    MAX_AGE = 30.days
  end
end
