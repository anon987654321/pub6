# frozen_string_literal: true

class Session < ApplicationRecord
  # Shared::SessionPolicy owns the value: the read-time check in
  # Shared::Authentication and the nightly prune read the same policy.
  MAX_AGE = Shared::SessionPolicy::MAX_AGE

  belongs_to :user, inverse_of: :sessions

  validates :user, presence: true
end
