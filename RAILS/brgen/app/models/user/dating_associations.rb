# frozen_string_literal: true

class User
  module DatingAssociations
    extend ActiveSupport::Concern

    included do
      has_many :dating_dislikes, class_name: "Dating::Dislike", foreign_key: :disliker_id, dependent: :destroy,
               inverse_of: :disliker
      has_many :dating_likes, class_name: "Dating::Like", foreign_key: :liker_id, dependent: :destroy,
               inverse_of: :liker
      has_many :dating_matches_as_initiator, class_name: "Dating::Match", foreign_key: :initiator_id,
               dependent: :destroy, inverse_of: :initiator
      has_many :dating_matches_as_receiver, class_name: "Dating::Match", foreign_key: :receiver_id, dependent: :destroy,
               inverse_of: :receiver
      has_many :dating_likes_received, class_name: "Dating::Like", foreign_key: :likee_id, dependent: :destroy,
               inverse_of: :likee
      has_many :dating_dislikes_received, class_name: "Dating::Dislike", foreign_key: :dislikee_id,
               dependent: :destroy, inverse_of: :dislikee
      has_many :dating_daily_picks, class_name: "Dating::DailyPick", dependent: :destroy
      has_many :reviewed_dating_verifications, class_name: "Dating::Verification", foreign_key: :reviewed_by_id,
               dependent: :nullify, inverse_of: :reviewed_by
      has_one :dating_profile, class_name: "Dating::Profile", dependent: :destroy
    end
  end
end
