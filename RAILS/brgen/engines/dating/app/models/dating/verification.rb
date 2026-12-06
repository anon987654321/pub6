# frozen_string_literal: true

# Proof that the person in the photos is the person holding the phone.
#
# A selfie in a pose the app picks, reviewed by a human. Not automatic: face
# matching is the kind of thing that fails on exactly the people it should not,
# and a wrong "not verified" on a dating profile is worse than a slow one.
class Dating::Verification < ApplicationRecord
  include Shared::Notifiable
  include Shared::StrictSafeAssociations

  STATUSES = %w[pending verified rejected].freeze
  # Drawn per request, and stored. Asking everybody for the same gesture makes a
  # single stolen photo enough to pass forever.
  POSES = %w[peace_sign hand_on_head thumbs_up palm_out point_up].freeze

  belongs_to :profile, class_name: "Dating::Profile"
  belongs_to :reviewed_by, class_name: "User", optional: true
  has_one_attached :selfie

  validates :status, inclusion: { in: STATUSES }
  validates :pose, inclusion: { in: POSES }
  validate :selfie_must_be_attached
  validate :one_pending_request_per_profile, on: :create

  scope :pending, -> { where(status: "pending") }

  def self.pose_for_request = POSES.sample

  def pending? = status == "pending"

  def approve!(by:, note: nil)
    reviewed_at = Time.current
    record_review!(status: "verified", by:, note:, reviewed_at:, verified_at: reviewed_at)
    notify(I18n.t("dating.verification_approved_title"), I18n.t("dating.verification_approved_body"))
    record_trust_signal
  end

  def reject!(by:, note: nil)
    record_review!(status: "rejected", by:, note:, reviewed_at: Time.current, verified_at: nil)
    notify(I18n.t("dating.verification_rejected_title"), note.presence || I18n.t("dating.verification_rejected_body"))
  end

  private

  # Both decisions share one shape: lock the pending row, stamp the review, and
  # mirror verified_at onto the profile that every deck card reads.
  def record_review!(status:, by:, note:, reviewed_at:, verified_at:)
    with_lock do
      raise ActiveRecord::RecordNotFound unless pending?

      update!(status:, reviewed_by: by, reviewed_at:, review_note: note.presence)
      Dating::Profile.where(id: profile_id).update_all(verified_at:)
    end
    Shared::Audit.record!(action: "dating.verification.#{status}", actor: by, target: self,
                          metadata: { note: note.presence })
  end

  def notify(title, body)
    deliver_notification(profile_owner, title:, body:, source: self, kind: "alert")
  end

  # A reviewed photo match is evidence about the person, so it counts toward
  # their reputation as phone or BankID verification does. One signal per
  # approved request: the unique (user, kind, source) index holds a repeat.
  def record_trust_signal
    owner = profile_owner
    return unless owner

    kind = "dating_photo_verified"
    owner.trust_signals.create_or_find_by!(kind:, source: "dating_verification:#{id}") do |signal|
      signal.weight = TrustScore::SIGNAL_WEIGHTS.fetch(kind)
    end
    TrustScore.new(user: owner).call
  end

  def profile_owner = User.find_by(id: Dating::Profile.where(id: profile_id).pick(:user_id))

  def selfie_must_be_attached
    errors.add(:selfie, :blank) unless selfie.attached?
  end

  def one_pending_request_per_profile
    return if profile_id.blank?

    errors.add(:base, :already_pending) if self.class.pending.where(profile_id: profile_id).exists?
  end
end
