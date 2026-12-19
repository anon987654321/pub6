# frozen_string_literal: true

class Comment < ApplicationRecord
  include Shared::Reactable
  include Shared::Notifiable
  include Shared::CommentThreading

  # The kind-first entry (posting-flows council, F8): what a comment is
  # changes what its reader expects from it, so the kind is the first
  # question on the form, not a tag added afterwards. Existing rows are
  # notes via the column default; the migration names that decision.
  KINDS = %w[note port report announcement].freeze

  belongs_to :user
  belongs_to :port

  validates :content, presence: true, length: { maximum: 5000 }
  validates :kind, inclusion: { in: KINDS }
  validate { errors.add(:parent_id, "does not match port") if parent && parent.port_id != port_id }
end
