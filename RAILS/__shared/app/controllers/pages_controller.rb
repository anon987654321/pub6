# frozen_string_literal: true

# Privacy / terms / cookies for every host app. Public by design — a privacy
# policy behind a login helps no one. Content lives in the views.
class PagesController < ApplicationController
  # config/routes/legal.rb draws a route for each (Shared::LEGAL_PAGES, in
  # shared/engine.rb, says why the list lives outside this class).
  PAGES = Shared::LEGAL_PAGES

  # The day the privacy, terms and cookies pages last changed, once for every
  # locale: each locale used to hand-type its own copy of the date.
  UPDATED_ON = Date.new(2026, 8, 12)

  helper Shared::Safety
  helper Shared::Rules

  allow_unauthenticated_access only: %i[show about] if respond_to?(:allow_unauthenticated_access)

  # A signed-out reader revalidates rather than caching for a day. A page held
  # for a day would keep the language, navigation and stylesheet address it was
  # served with after a deploy, and a CSRF token from a session that has since
  # ended. The ETag names everything the page is built from, so an unchanged
  # page is a 304 with no body and a changed one is sent whole. The default
  # Cache-Control fresh_when sends is private, max-age=0, must-revalidate:
  # nothing shared between people stores it. A signed-in reader's chrome
  # carries counts and links this key does not name, so it is always rendered.
  def show
    @page = params[:page].to_s
    raise ActionController::RoutingError, "no such page" unless PAGES.include?(@page)

    fresh_when(etag: page_etag, template: "pages/#{@page}") unless authenticated? || flash.any?
    render @page unless performed?
  end

  # Public copy lives in locale files, not in technical README content.
  def about
    @about_surface = helpers.legal_app_key
    if @about_surface == "brgen"
      @about_city = Current.city_name
      @about_surface = Current.subapp.to_s.presence || "brgen"
      @about_surface = "takeaway" if @about_surface == "marketplace" && request.path.start_with?("/food/")
      @about_surface = "brgen" if @about_surface == "ai"
    end

    locale = params[:locale].to_s
    locale = I18n.locale unless %w[en nb].include?(locale)
    I18n.with_locale(locale) do
      Current.locale = I18n.locale.to_s if @about_city
      render :about
    end
  end

  private

  def page_etag
    # form_authenticity_token stores the session's CSRF secret on a first visit, so
    # the key names it from the first response on: a page kept from a session
    # that has since ended carries a token that no longer verifies.
    form_authenticity_token
    [ @page, I18n.locale, request.host, UPDATED_ON, session[:_csrf_token], Current.user&.cache_key_with_version,
      helpers.asset_path("application.css"), Rails.application.try(:revision) ]
  end
end
