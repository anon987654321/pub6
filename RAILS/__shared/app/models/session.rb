# frozen_string_literal: true

class Session < ApplicationRecord
  # Shared::SessionPolicy owns the value: the read-time check in
  # Shared::Authentication and the nightly prune read the same policy.
  MAX_AGE = Shared::SessionPolicy::MAX_AGE

  belongs_to :user, inverse_of: :sessions

  validates :user, presence: true

  AWAITING_CODE = ":awaiting_code"

  # What the signed cookie holds. A sign-in still owed its second factor says so
  # in the cookie itself: a note kept beside it could be deleted by whoever
  # holds the password, and the session would pass as complete.
  def cookie_value(awaiting_code: false) = awaiting_code ? "#{id}#{AWAITING_CODE}" : id

  # [session, awaiting_code] for a signed cookie value.
  def self.from_cookie(value)
    awaiting = value.to_s.end_with?(AWAITING_CODE)
    [ includes(:user).find_by(id: value.to_s.delete_suffix(AWAITING_CODE)), awaiting ]
  end
end
