# frozen_string_literal: true

class Session < ApplicationRecord
  MAX_AGE = 30.days

  belongs_to :user, inverse_of: :sessions

  validates :user, presence: true
end
