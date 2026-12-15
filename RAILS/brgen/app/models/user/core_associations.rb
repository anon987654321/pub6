# frozen_string_literal: true

class User
  module CoreAssociations
    extend ActiveSupport::Concern

    included do
      has_many :account_merges, dependent: :destroy
      has_many :account_merges_as_guest, class_name: "AccountMerge", foreign_key: :guest_user_id,
               dependent: :destroy, inverse_of: :guest_user
      has_many :activity_events, foreign_key: :actor_id, dependent: :nullify, inverse_of: :actor
      has_many :comments, dependent: :destroy
      has_many :encounters, dependent: :delete_all
      has_many :encounters_as_partner, class_name: "Encounter", foreign_key: :partner_id,
                                         dependent: :nullify, inverse_of: :partner
      has_many :communities
      has_many :conversation_participants, dependent: :destroy
      has_many :conversations, through: :conversation_participants
      # Every table with an FK to users needs a has_many here with an explicit
      # dependent:, or User#destroy fails in SQLite rather than in Rails.
      #
      # message_receipts and typing_indicators both carry an FK to users and were
      # declared only on Message and Conversation, never here — so destroying a
      # user who had ever been in a conversation raised
      # SQLite3::ConstraintException: FOREIGN KEY constraint failed, from the
      # database rather than from Rails, with no association in the model to
      # explain it.
      #
      # That made account deletion impossible for any user with chat history —
      # the users table carries deletion_scheduled_at and deleted_at for exactly
      # that flow — and it is why PruneGuestUsersJob had never removed a row.
      # Measured 2026-08-13: guests owned 194,295 message_receipts, and the prune
      # died on the first batch that contained one.
      has_many :message_receipts, dependent: :destroy
      has_many :typing_indicators, dependent: :destroy
      has_many :external_identities, dependent: :destroy
      has_many :identity_assurances, dependent: :destroy
      has_many :moderation_flags, dependent: :destroy
      has_many :moderation_reports, dependent: :destroy
      has_many :notifications, dependent: :destroy
      has_many :notifications_as_actor, class_name: "Notification", foreign_key: :actor_id,
               dependent: :nullify, inverse_of: :actor
      has_many :posts, dependent: :destroy
      has_many :push_subscriptions, dependent: :destroy
      has_many :native_push_tokens, dependent: :destroy
      has_many :reputation_scores, dependent: :destroy
      has_many :sessions, dependent: :destroy
      has_many :trust_signals, dependent: :destroy
      has_many :votes, dependent: :destroy
      has_many :reposts, dependent: :destroy
      has_many :reposted_posts, through: :reposts, source: :post
      has_many :events, dependent: :destroy
      has_many :event_rsvps, dependent: :destroy
      has_many :attending_events, through: :event_rsvps, source: :event
      has_many :reactions, dependent: :destroy
      has_many :stories, dependent: :destroy
      has_many :story_views, dependent: :destroy
      has_many :search_recents, dependent: :destroy
      has_many :story_streaks_started, class_name: "StoryStreak", foreign_key: :user_a_id, dependent: :destroy,
               inverse_of: :user_a
      has_many :story_streaks_joined, class_name: "StoryStreak", foreign_key: :user_b_id, dependent: :destroy,
               inverse_of: :user_b
      has_many :mentions_received, class_name: "Mention", foreign_key: :mentioned_user_id, dependent: :destroy,
               inverse_of: :mentioned_user
      has_many :place_check_ins, dependent: :destroy
      has_many :community_bans, dependent: :destroy
      # A wiki page is the community's and a block is the site's, whoever wrote it.
      has_many :updated_wiki_pages, class_name: "CommunityWikiPage", foreign_key: :updated_by_id,
               dependent: :nullify, inverse_of: :updated_by
      has_many :wiki_revisions, class_name: "CommunityWikiRevision", dependent: :nullify, inverse_of: :user
      has_many :fedi_blocks_created, class_name: "FediBlock", foreign_key: :created_by_id, dependent: :nullify,
               inverse_of: :created_by
      has_many :reviewed_business_verifications, class_name: "BusinessVerification", foreign_key: :reviewed_by_id,
               dependent: :nullify, inverse_of: :reviewed_by
    end
  end
end
