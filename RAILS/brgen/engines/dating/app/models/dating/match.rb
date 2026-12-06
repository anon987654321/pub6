# frozen_string_literal: true

class Dating::Match < ApplicationRecord
  # Engine-ized Shared (tranche10)
  include Shared::Notifiable
  include Shared::StrictSafeAssociations
  tracks_activity created: "DatingMatch", source_vertical: "dating", visibility: "private", actor: :initiator

  belongs_to :initiator, class_name: "User"
  belongs_to :receiver,  class_name: "User"
  validates :initiator_id, uniqueness: { scope: :receiver_id }
  validates :status, inclusion: { in: %w[pending matched unmatched] }

  scope :active, -> { where(status: "matched") }
  scope :visible_to, ->(viewer) {
    blocked = Block.counterparts_for(viewer)
    where("initiator_id = ? OR receiver_id = ?", viewer.id, viewer.id)
      .where.not(initiator_id: blocked).where.not(receiver_id: blocked)
  }

  # One registration covers both transitions: Rails identifies a callback by
  # its filter, so declaring :announce_match for create and update separately
  # replaces rather than adds the first. previously_new_record? separates a row
  # that arrived already matched from a pending row that just changed.
  after_commit :announce_match, on: %i[create update],
               if: -> { status == "matched" && (previously_new_record? || saved_change_to_status?) }

  # Either direction: uniqueness is initiator+receiver, so A→B and B→A are
  # different rows. Mutual likes create one of those; rematch must find it.
  def self.between(user_a, user_b)
    a_id = id_of(user_a)
    b_id = id_of(user_b)
    where(initiator_id: a_id, receiver_id: b_id)
      .or(where(initiator_id: b_id, receiver_id: a_id))
      .first
  end

  # Views and mailers pass a User; jobs and callbacks pass an id.
  def self.id_of(user_or_id) = user_or_id.respond_to?(:id) ? user_or_id.id : user_or_id

  def involves?(user)
    user_id = self.class.id_of(user)
    initiator_id == user_id || receiver_id == user_id
  end

  # Called from views and from announce_match, on matches found by id: nothing
  # is preloaded and ApplicationRecord is strict_loading, so the plain
  # association read raised. Same shape as Marketplace::Order#seller.
  def other_user(user)
    initiator_id == self.class.id_of(user) ? strict_safe(:receiver) : strict_safe(:initiator)
  end

  # Status exists so a match can end without deleting the row. The likes have
  # to go with it: uniqueness on liker+likee would otherwise make rematch
  # impossible, and check_mutual_match only runs after_create.
  def unmatch!
    return false unless status == "matched"

    transaction do
      Dating::Like.where(
        "(liker_id = :a AND likee_id = :b) OR (liker_id = :b AND likee_id = :a)",
        a: initiator_id, b: receiver_id
      ).delete_all
      update!(status: "unmatched")
    end
    true
  end

  private

  def announce_match
    return unless status == "matched"

    initiator_user = strict_safe(:initiator)
    receiver_user = strict_safe(:receiver)
    return if initiator_user.nil? || receiver_user.nil?

    conversation = Conversation.find_or_create_direct(initiator_user, receiver_user)
    [ [ initiator_user, receiver_user ], [ receiver_user, initiator_user ] ].each do |user, counterpart|
      announce_to(user, counterpart, conversation)
    end
  end

  def announce_to(user, counterpart, conversation)
    Notification.create!(user:, actor: counterpart, kind: "match", notifiable: conversation)
    Turbo::StreamsChannel.broadcast_append_to(
      "brgen:matches:#{user.id}",
      target: "match-overlays",
      partial: "dating/matches/overlay",
      locals: { match: self, current_user: user, other_user: counterpart, conversation: }
    )
  end
end
