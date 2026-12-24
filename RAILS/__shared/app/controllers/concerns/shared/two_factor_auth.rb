# frozen_string_literal: true

module Shared
  module TwoFactorAuth
    extend ActiveSupport::Concern

    private

    # A verified code stays replayable for ±1 step (±90 s) unless the step it
    # verified is consumed. The marker lives in the app's shared cache store
    # (Solid Cache in this stack), so it is server-side and process-wide: a
    # code intercepted and replayed from another device or session fails. The
    # TTL covers the window's remaining life with margin — a marker evicted
    # early only re-opens a window that has all but closed.
    TOTP_STEP_TTL = 5.minutes
    # ROTP's drift arguments are SECONDS, not steps: the literal 1 this file
    # used for years read as "one second of drift", which accepts only the
    # current step and rejects every member whose authenticator clock is
    # skewed by half a minute — exactly the case drift exists for. One step
    # is 30 seconds (RFC 6238; ROTP's interval).
    TOTP_DRIFT_SECONDS = 30

    def verify_totp(user, code)
      return false if user.blank? || code.blank? || user.otp_secret.blank?

      step = ROTP::TOTP.new(user.otp_secret)
                       .verify(code.to_s.strip, drift_behind: TOTP_DRIFT_SECONDS,
                               drift_ahead: TOTP_DRIFT_SECONDS)
      return false if step.nil?

      key = "shared/totp/#{user.id}/step/#{step}"
      # One write decides, so two requests with the same code cannot both pass.
      Rails.cache.write(key, true, expires_in: TOTP_STEP_TTL, unless_exist: true) ? true : false
    end

    # The issuer is display metadata in authenticator apps, not security
    # state: entries keep verifying when it changes. Name the domain the
    # reader actually signed in on — one engine serves every app and every
    # city domain, and the old tree name said pub4.
    def otp_issuer
      request.host.presence || "brgen.no"
    end

    def generate_otp_provisioning_uri(user)
      return if user.blank? || user.otp_secret.blank?

      ROTP::TOTP.new(user.otp_secret, issuer: otp_issuer).provisioning_uri(user.email_address)
    end

    def require_two_factor!(user)
      return unless user&.two_factor_required?
      return if session[:two_factor_verified_at].to_i > 1.hour.ago.to_i

      # The host's route, named explicitly. Reached from inside a mounted engine
      # — which is where a seller lists their second item — the bare helper
      # resolves against the engine's own routes and raises
      # UrlGenerationError, so the guard 500'd instead of asking for the second
      # factor. two_factor_required? turns on once an account has an active
      # listing, so the first listing worked and the next one broke.
      redirect_to Rails.application.routes.url_helpers.two_factor_setup_path,
                  alert: t("shared.flash.two_factor_required")
    end
  end
end
