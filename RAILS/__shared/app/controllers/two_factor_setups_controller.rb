# frozen_string_literal: true

# AN207: TOTP two-factor setup and verification

class TwoFactorSetupsController < ::ApplicationController
  include Shared::TwoFactorAuth

  before_action :require_real_user
  # Three codes are valid at any moment, so the shared ceiling of 60 writes a
  # minute would let a script with the password walk the million codes in days.
  rate_limit to: 10, within: 10.minutes, only: %i[create update verify], name: "two_factor_code",
             by: -> { "u#{Current.user&.id}" },
             with: -> { redirect_to two_factor_setup_path, alert: t("shared.flash.rate_limited") }

  def show
    @user = Current.user
    # Login-challenge and setup share this page. A member who has confirmed a
    # device needs the code form; only one still setting up is shown the secret.
    @two_factor_pending = session[:two_factor_pending].present?
    @two_factor_enabled = @user.otp_enabled?
    return if @two_factor_enabled

    @user.start_otp_setup!
    @qr = build_qr(generate_otp_provisioning_uri(@user))
  end

  def create
    if verify_totp(Current.user, params[:code].to_s)
      Current.user.confirm_otp!
      session[:two_factor_verified_at] = Time.current.to_i
      session.delete(:two_factor_pending)
      redirect_to account_path, notice: t("shared.flash.two_factor_enabled")
    else
      redirect_to two_factor_setup_path, alert: t("shared.flash.invalid_code")
    end
  end

  def update
    if verify_totp(Current.user, params[:code].to_s)
      Current.user.disable_otp!
      session.delete(:two_factor_verified_at)
      session.delete(:two_factor_pending)
      redirect_to account_path, notice: t("shared.flash.two_factor_disabled")
    else
      redirect_to two_factor_setup_path, alert: t("shared.flash.invalid_code")
    end
  end

  def verify
    if verify_totp(Current.user, params[:code].to_s)
      session[:two_factor_verified_at] = Time.current.to_i
      session.delete(:two_factor_pending)
      redirect_to after_authentication_url, notice: t("shared.flash.verified")
    else
      redirect_to two_factor_setup_path, alert: t("shared.flash.invalid_code")
    end
  end

  private

  # Required here, not at boot: only this page draws a QR code.
  def build_qr(uri)
    require "rqrcode"

    RQRCode::QRCode.new(uri).as_svg(module_size: 4)
  end
end
