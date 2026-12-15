# frozen_string_literal: true

require "openssl"

module Shared
  # What others see for a member who has chosen no name: "Medlem #A1B2", the
  # same four characters every time. Never any part of the email address, which
  # is often a person's full name and was shown to everyone as the fallback.
  # Keyed with the app's secret: a plain digest of the id let anyone who knew a
  # member's id work out which handle in an anonymous room was theirs.
  module AnonHandle
    def self.for(user) = I18n.t("chat.anon_handle", code: digest(user.id)[0, 4].upcase)

    def self.digest(*parts)
      key = Rails.application.key_generator.generate_key("shared/anon_handle", 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, parts.join(":"))
    end
  end
end
