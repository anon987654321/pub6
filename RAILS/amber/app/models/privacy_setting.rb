# frozen_string_literal: true

class PrivacySetting < ApplicationRecord
  belongs_to :user

  # One per user, which the unique index already enforces — as a 500 rather than
  # a rejected form, since User#ensure_identity_records calls
  # create_privacy_setting! on every signup.
  validates :user_id, uniqueness: true

  enum :wardrobe_visibility, { wardrobe_private: "private", wardrobe_followers: "followers", wardrobe_public: "public" }, default: :wardrobe_private, validate: true
  enum :analytics_visibility, { analytics_private: "private", analytics_aggregate: "aggregate", analytics_public: "public" }, default: :analytics_private

  def public_wardrobe? = wardrobe_public?

  # Sending a member's wardrobe to an outside model is a consent, and a consent is
  # a decision someone can later ask about. Each change of the switch leaves one
  # ConsentEvent. The column defaults to on, so a new row is a starting state, not a
  # decision, and leaves none; the first event is the member's own revoke.
  after_save :record_ai_consent, if: :saved_change_to_allow_ai_analysis?

  private

  def record_ai_consent
    ConsentEvent.create!(
      user_id: user_id, purpose: "ai_analysis",
      decision: allow_ai_analysis? ? "granted" : "revoked",
      metadata: { source: "privacy_settings" }
    )
  end
end
