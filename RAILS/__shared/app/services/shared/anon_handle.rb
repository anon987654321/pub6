# frozen_string_literal: true

require "digest"

module Shared
  # What others see for a member who has chosen no name: "Medlem #A1B2", the
  # same four characters every time. Never any part of the email address, which
  # is often a person's full name and was shown to everyone as the fallback.
  module AnonHandle
    def self.for(user)
      I18n.t("chat.anon_handle", code: Digest::SHA1.hexdigest(user.id.to_s)[0, 4].upcase)
    end
  end
end
