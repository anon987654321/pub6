# frozen_string_literal: true

require "digest"

module Shared
  module UserAuthExtensions
    extend ActiveSupport::Concern

    REMEMBER_DURATION = 30.days
    MAGIC_LINK_DURATION = 15.minutes

    included do
      has_many :device_logins, dependent: :destroy if defined?(::DeviceLogin)
    end

    class_methods do
      # The mail carries the raw token; the row keeps only its SHA-256 digest.
      # A leaked database copy cannot be replayed as a sign-in, and the digest
      # is deterministic, so the unique index on the column still serves the
      # lookup by digest.
      def magic_link_digest(token)
        Digest::SHA256.hexdigest(token.to_s)
      end

      def find_departing(token)
        user = find_signed(token.to_s, purpose: :keep_account)
        user if user&.deletion_pending?
      end
    end

    def generate_remember_token!
      ensure_auth_column!(:remember_token, :remember_token_expires_at)
      token = SecureRandom.urlsafe_base64(32)
      update!(
        remember_token: token,
        remember_token_expires_at: REMEMBER_DURATION.from_now,
      )
      token
    end

    def remember_token_valid?
      return false unless has_attribute?(:remember_token) && has_attribute?(:remember_token_expires_at)

      remember_token.present? &&
        remember_token_expires_at.present? &&
        remember_token_expires_at > Time.current
    end

    def invalidate_remember_token!
      ensure_auth_column!(:remember_token, :remember_token_expires_at)
      update!(remember_token: nil, remember_token_expires_at: nil)
    end

    def generate_magic_link_token!
      ensure_auth_column!(:magic_link_token, :magic_link_expires_at)
      token = SecureRandom.urlsafe_base64(32)
      update!(magic_link_token: self.class.magic_link_digest(token),
              magic_link_expires_at: MAGIC_LINK_DURATION.from_now)
      token
    end

    def magic_link_valid?
      return false unless has_attribute?(:magic_link_token) && has_attribute?(:magic_link_expires_at)

      magic_link_token.present? &&
        magic_link_expires_at.present? &&
        magic_link_expires_at > Time.current
    end

    def clear_magic_link!
      ensure_auth_column!(:magic_link_token, :magic_link_expires_at)
      update!(magic_link_token: nil, magic_link_expires_at: nil)
    end

    def schedule_deletion!
      ensure_auth_column!(:deletion_scheduled_at, :deleted_at)
      update!(deletion_scheduled_at: 30.days.from_now, deleted_at: Time.current)
    end

    # The link that keeps an account scheduled for deletion. It dies on the day
    # the account does, and opens nothing once the deletion is cancelled.
    def keep_account_token = signed_id(purpose: :keep_account, expires_at: deletion_scheduled_at)

    def deletion_pending?
      return false unless has_attribute?(:deletion_scheduled_at)

      deletion_scheduled_at.present? && deletion_scheduled_at > Time.current
    end

    def two_factor_required?
      two_factor_enabled_for_auth? || marketplace_seller? || dating_profile_active?
    end

    def marketplace_seller?
      respond_to?(:marketplace_listings) && marketplace_listings.active.exists?
    rescue StandardError
      false
    end

    def dating_profile_active?
      respond_to?(:dating_profile) && dating_profile&.active?
    rescue StandardError
      false
    end

    # The secret alone asks nothing of a sign-in. Only a code made from it does,
    # or a reader who opened the setup page and left would be asked next time
    # for a code no device of theirs can produce.
    def start_otp_setup!
      ensure_auth_column!(:otp_secret, :two_factor_enabled)
      update!(otp_secret: ROTP::Base32.random) if otp_secret.blank?
    end

    def confirm_otp!
      ensure_auth_column!(:otp_secret, :two_factor_enabled)
      update!(two_factor_enabled: true)
    end

    def otp_enabled?
      two_factor_enabled_for_auth? && otp_secret.present?
    end

    def disable_otp!
      ensure_auth_column!(:otp_secret, :two_factor_enabled)
      update!(otp_secret: nil, two_factor_enabled: false)
    end

    private

    def two_factor_enabled_for_auth?
      has_attribute?(:two_factor_enabled) && self[:two_factor_enabled]
    end

    def ensure_auth_column!(*columns)
      missing = columns.reject { |column| has_attribute?(column) }
      return if missing.empty?

      raise ActiveRecord::StatementInvalid, "missing shared auth user columns: #{missing.join(', ')}"
    end
  end
end
