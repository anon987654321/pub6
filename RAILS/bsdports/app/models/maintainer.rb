# frozen_string_literal: true

class Maintainer < ApplicationRecord
  include Shared::Notifiable
  include Shared::Reactable
  has_many :ports, dependent: :nullify

  # The importer resolves a maintainer per port from a free-text field, so a
  # repeat is ordinary: without this the unique index raises RecordNotUnique,
  # a 500 instead of a form error.
  validates :name, presence: true, uniqueness: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true

  scope :active, -> { where(active: true) }

  def label
    email.present? ? "#{name} <#{email}>" : name
  end
end
