# frozen_string_literal: true

class Order < ApplicationRecord
  after_commit on: :create do
    OrderMailer.confirm(self).deliver_later
  end

  after_commit do
    NotifyJob.perform_later(id)
  end

  after_commit :send_welcome_email, on: :create

  after_save do
    self.fingerprint = Digest::SHA256.hexdigest(payload)
  end
end
