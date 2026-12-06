# frozen_string_literal: true

class ApplicationController < ActionController::Base
  # The shared app setup as amber and bsdports use it: includes, helper
  # registrations, the browser floor, morph refreshes and the importmap
  # staleness key.
  #
  # Shared::ConsentHelper is not needed: shared/_ad_slot is an engine partial,
  # so the engine registers the helper for every app in
  # shared/lib/shared/engine.rb's "shared.consent_helper" initializer.
  include Shared::ApplicationSetup

  before_action :set_domain_context
  before_action :capture_s2s_attribution

  private

  # Retain incoming click ids in Rails' encrypted session until a real account
  # exists; then bind them to that account. No raw session id or IP is stored.
  def capture_s2s_attribution
    unless helpers.advertising_consent?
      forget_attribution
      return
    end

    incoming = incoming_click_ids
    session[:s2s_click_ids] = session[:s2s_click_ids].to_h.merge(incoming) if incoming.any?
    bind_attribution_to_account
  end

  # Consent withdrawn: the stored attribution goes with it.
  def forget_attribution
    Shared::S2sAttribution.where(user: Current.user).delete_all if Current.user.present?
    session.delete(:s2s_click_ids)
  end

  def incoming_click_ids
    click_id_params = %w[tracking_id trackingid mediago_trackingid rc_uuid]
    click_id_params.filter_map do |key|
      value = params[key]
      [ key, value ] if value.is_a?(String) && value.bytesize <= 500 && !value.match?(/[[:cntrl:]]/)
    end.to_h
  end

  def bind_attribution_to_account
    click_ids = session[:s2s_click_ids]
    return if click_ids.blank? || Current.user.blank? || Current.user.guest?

    Shared::S2sAttribution.capture!(user: Current.user, params: click_ids)
    session.delete(:s2s_click_ids)
  end

  # Someone who arrived on a "message me" link and had to sign in first lands in
  # the conversation they were invited to, not on the city feed. A sign-in asked
  # for by a page (the members-only post) goes back to it.
  def after_authentication_url
    back = local_return_path(params[:return_to])
    return back if back

    token = session.delete(:invite_token)
    return super if token.blank?

    invite_path(token: token)
  end

  # A path on this site only: an absolute or protocol-relative URL here would
  # make the sign-in form an open redirect.
  def local_return_path(path)
    path = path.to_s
    path if path.start_with?("/") && !path.start_with?("//", "/\\") && !path.match?(/[[:cntrl:]]/)
  end
  helper_method :local_return_path

  # Once a session, an account that may not post yet is told so before it
  # writes something, rather than at submit by require_verified_email.
  def verify_email_banner?
    user = Current.user
    return false if user.nil? || user.guest? || session[:verify_email_banner_shown]
    return false if user.email_verified? || verified_bankid_identity?(user)

    session[:verify_email_banner_shown] = true
  end
  helper_method :verify_email_banner?

  # The language of the domain the request came in on (brgen.no is nb).
  def site_locale(result = Brgen::DomainRegistry.resolve(request.host))
    Brgen::LocaleBridge.resolve(result.entry.locale)
  end

  # The account's chosen language, when the site still ships it.
  def account_locale
    chosen = Current.user&.try(:locale).presence&.to_sym
    chosen if chosen && I18n.available_locales.include?(chosen)
  end

  def set_domain_context
    result = Brgen::DomainRegistry.resolve(request.host)
    apply_domain_context(result)
    apply_locale_context(result)
    apply_tenant(result)
  rescue Brgen::DomainRegistry::UnknownHost, Brgen::DomainRegistry::UnknownSubdomain
    # The app's styled 404, not two words of text/plain. An unknown host is a
    # typo or a stale link far more often than an attack.
    render_http_error(:not_found, "unknown_host")
  end

  # City (and full branding) follows the request's domain; the city network
  # footer links peer apexes without changing tenant context.
  def apply_domain_context(result)
    Current.city = result.entry.city
    Current.country = result.entry.country
    Current.currency = result.entry.currency
    Current.domain = result.entry.domain
    Current.locale = result.entry.locale
    Current.subapp = result.subapp
    Current.city_record = result.city_record
  end

  # The domain's language, unless the signed-in account chose one on its
  # account page (account_languages#update); the page says which it is in.
  def apply_locale_context(result)
    chosen = account_locale
    I18n.locale = chosen || site_locale(result)
    Current.locale = chosen.to_s if chosen
  end

  # Row-level city scoping on models, when ActsAsTenant is in use.
  def apply_tenant(result)
    ActsAsTenant.current_tenant = result.city_record if defined?(ActsAsTenant) && result.city_record
  end
end
