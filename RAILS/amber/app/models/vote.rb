# frozen_string_literal: true

class Vote < ApplicationRecord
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

  def apply_score_delta
    klass = votable_type.to_s.safe_constantize
    return unless klass.respond_to?(:column_names) && klass.column_names.include?("score")

    delta =
      if destroyed?
        -value.to_i
      else
        before, after = saved_change_to_value
        after.to_i - before.to_i
      end
    return if delta.zero?

    klass.where(id: votable_id).update_all([ "score = COALESCE(score, 0) + ?", delta ])
  end
end
