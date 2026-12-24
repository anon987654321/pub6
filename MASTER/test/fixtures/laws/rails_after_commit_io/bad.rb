# frozen_string_literal: true

class Order < ApplicationRecord
  after_create do
    OrderMailer.confirm(self).deliver_later
  end

  after_save do
    NotifyJob.perform_later(id)
  end

  after_create :send_welcome_email
end
