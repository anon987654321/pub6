# frozen_string_literal: true

# What every dating surface needs to know: who the reader is on this vertical,
# and who they could be shown.
class Dating::BaseController < ApplicationController
  IDENTITY_PROVIDERS = { "vipps" => "Vipps", "bankid" => "BankID" }.freeze

  private

  # A profile is shown to strangers, so the account behind it has to be a
  # person. A verified identity proves it: Vipps Login (a verified Norwegian
  # phone number) or BankID at LOA 4, both of which OmniauthCallbacksController
  # records as assurance "verified". Vipps MobilePay owns BankID; BankID is
  # billed per use and a Vipps Login is not, so either is accepted where
  # configured. The gate fails closed: with no verifier configured the writing
  # surfaces lock until the operator sets DATING_IDENTITY_BYPASS=demo in env.
  def require_verified_identity
    return if Current.user&.identity_verified?
    return if identity_bypassed?

    redirect_to sign_in_path, alert: t("dating.vipps_required")
  end

  # Prefer Vipps on the splash when configured; retain the BankID-only fallback.
  def identity_provider_name
    slugs = Rails.application.config.x.oauth_provider_slugs.to_a
    IDENTITY_PROVIDERS.find { |slug, _name| slugs.include?(slug) }&.last
  end
  helper_method :identity_provider_name

  def identity_bypassed?
    identity_provider_name.nil? && ENV["DATING_IDENTITY_BYPASS"].to_s.strip == "demo"
  end

  def current_dating_profile
    return nil unless Current.user

    @current_dating_profile ||= Dating::Profile.find_by(user_id: Current.user.id)
  end

  # A swipe arrives as a JSON fetch from the deck or as a plain form post; the
  # refusal message is the only part that differs.
  def respond_to_swipe(alert: nil)
    return head(alert ? :unprocessable_entity : :no_content) if request.format.json?

    options = { fallback_location: root_path }
    options[:alert] = alert if alert
    redirect_back(**options)
  end

  def dating_blocked_users
    Block.counterparts_for(Current.user)
  end

  # One rule for the deck and the swipe gate: nobody is shown or offered their
  # own profile, so a client cannot like the reader's own user id.
  def without_current_user(scope)
    Current.user ? scope.where.not(user_id: Current.user.id) : scope
  end

  def swipe_subjects
    scope = without_current_user(Dating::Profile.visible.with_photos)
    return scope unless Current.user

    scope = scope.where.not(user_id: dating_blocked_users)
    current_dating_profile ? scope.oriented_for(current_dating_profile).compatible_ages_for(current_dating_profile) : scope
  end

  def candidate_scope
    scope = swipe_subjects.includes(:user, :neighborhood, :prompts, photos_attachments: :blob)
    return scope unless Current.user

    profile = current_dating_profile
    # NOT EXISTS rather than plucked ids: someone who has swiped for a year would
    # otherwise send every answer back to the database as a literal list.
    profile_user_id = Dating::Profile.arel_table[:user_id]
    liked = Dating::Like.where(liker_id: Current.user.id).where(Dating::Like.arel_table[:likee_id].eq(profile_user_id))
    disliked = Dating::Dislike.where(disliker_id: Current.user.id).where(Dating::Dislike.arel_table[:dislikee_id].eq(profile_user_id))
    scope = scope.where(liked.arel.exists.not).where(disliked.arel.exists.not)
    if (neigh = profile&.neighborhood)
      scope = scope.in_neighborhood(neigh)
    end
    if profile&.latitude && profile&.longitude
      scope = scope.nearby(profile.latitude, profile.longitude, 20)
    end
    scope
  end
end
