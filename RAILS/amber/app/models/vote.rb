# frozen_string_literal: true

class Vote < ApplicationRecord
  include Shared::ScoreTracking
  belongs_to :user
  belongs_to :votable, polymorphic: true

  VALUES = [ -1, 1 ].freeze

  # The one list: the validation and the controller's early refusal read it.
  def self.values_allowed = VALUES

  validates :value, inclusion: { in: VALUES }
  validates :user_id, uniqueness: { scope: [ :votable_type, :votable_id ] }

  after_save :apply_score_delta
  after_destroy :apply_score_delta
  after_commit :broadcast_post_counts

  private

  def broadcast_post_counts
    return unless votable_type == "Post"

    Post.find_by(id: votable_id)&.broadcast_live_counts
  end

end
