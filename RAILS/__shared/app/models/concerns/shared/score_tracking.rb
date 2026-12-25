# frozen_string_literal: true

module Shared
  # Keep a votable's materialized score true, for the tables that have one.
  #
  # update_all rather than a reload-and-write: two people voting on the same post
  # in the same second must both count, and a read-modify-write loses one of
  # them. The database does the addition.
  #
  # The delta is the change this save made, not the value — an up-vote flipped to
  # a down-vote moves the score by -2, and saved_change_to_value gives both ends
  # of that without another query.
  module ScoreTracking
    private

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
end
