# frozen_string_literal: true

class ApplicationController < ActionController::Base
  # The five shared includes, the two shared helper registrations, the browser
  # floor, morph refreshes and the importmap staleness key are one concern that
  # amber and bsdports already use. brgen inlined the same list beside a comment
  # pointing at that concern while the concern's comment pointed back here.
  #
  # Shared::ConsentHelper is not in it and is not needed: shared/_ad_slot is an
  # engine partial, so the engine registers the helper for every app in
  # shared/lib/shared/engine.rb's "shared.consent_helper" initializer.
  include Shared::ApplicationSetup

  prepend_around_action :isolate_request_tenant
  before_action :set_domain_context
  before_action :capture_s2s_attribution

  private

  # A reused execution context must never inherit or retain a request's city.
  def isolate_request_tenant
    ActsAsTenant.current_tenant = nil
    yield
  ensure
    ActsAsTenant.current_tenant = nil
  end

  # Retain incoming click ids in Rails' encrypted session until a real account
  # exists; then bind them to that account. No raw session id or IP is stored.
  def capture_s2s_attribution
    unless helpers.advertising_consent?
      # Asked first: a DELETE takes SQLite's one write lock even with no row to
      # remove, and this runs on every page a signed-in reader opens.
      stored = Shared::S2sAttribution.where(user: Current.user) if Current.user.present?
      stored.delete_all if stored&.exists?
      session.delete(:s2s_click_ids)
      return
    end

    keys = %w[tracking_id trackingid mediago_trackingid rc_uuid]
    incoming = keys.filter_map do |key|
      value = params[key]
      [ key, value ] if value.is_a?(String) && value.bytesize <= 500 && !value.match?(/[[:cntrl:]]/)
    end.to_h
    session[:s2s_click_ids] = session[:s2s_click_ids].to_h.merge(incoming) if incoming.any?
    click_ids = session[:s2s_click_ids]
    return if click_ids.blank? || Current.user.blank? || Current.user.guest?

    Shared::S2sAttribution.capture!(user: Current.user, params: click_ids)
    session.delete(:s2s_click_ids)
  end

  # Someone who arrived on a "message me" link and had to sign in first lands in
  # the conversation they were invited to, not on the city feed. Without this the
  # link works only for people who already have an account, which is every person
  # except the one it was sent to.
  #
  # A sign-in asked for by a page (the members-only post) goes back to it.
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
    return false if session[:verify_email_banner_shown]
    return false unless email_verification_required?(Current.user)

    session[:verify_email_banner_shown] = true
  end
  helper_method :verify_email_banner?

  # The language of the domain the request came in on (brgen.no is nb).
  def site_locale(result = Brgen::DomainRegistry.resolve(request.host))
    Brgen::LocaleBridge.resolve(result.entry.locale)
  end

  def account_locale
    chosen = Current.user&.try(:locale).presence&.to_sym
    chosen if chosen && I18n.available_locales.include?(chosen)
  end

  def set_domain_context
    # City (and full branding/locale) is resolved automatically from the request's TLD/domain.
    # The city network footer links peer apexes without changing tenant context.
    result = Brgen::DomainRegistry.resolve(request.host)

    Current.city = result.entry.city
    Current.country = result.entry.country
    Current.currency = result.entry.currency
    Current.domain = result.entry.domain
    Current.locale = result.entry.locale
    Current.subapp = result.subapp
    Current.city_record = result.city_record

    # The domain's language, unless the signed-in account chose one on its
    # account page (account_languages#update).
    preferred_locale = account_locale
    I18n.locale = preferred_locale || site_locale(result)
    # The page says which language it is in: the chosen one when there is one.
    Current.locale = preferred_locale.to_s if preferred_locale

    # A recognized host without its city row is unavailable, not global.
    # Clear any previous tenant before refusing the request.
    ActsAsTenant.current_tenant = result.city_record
    unless result.city_record
      Rails.logger.warn("brgen: city context unavailable for #{result.entry.domain}")
      head :service_unavailable
    end
  rescue Brgen::DomainRegistry::UnknownHost, Brgen::DomainRegistry::UnknownSubdomain => error
    ActsAsTenant.current_tenant = nil
    # mail.brgen.no names the mail server and shares its certificate; a person
    # who opens it in a browser wants the city.
    if error.is_a?(Brgen::DomainRegistry::UnknownSubdomain) && error.message == "mail"
      return redirect_to("https://#{request.host.delete_prefix('mail.')}/", status: :moved_permanently, allow_other_host: true)
    end

    # The app's styled 404, not two words of text/plain. An unknown host is a
    # typo or a stale link far more often than an attack.
    render_http_error(:not_found, "unknown_host")
  end
end
