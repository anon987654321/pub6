# frozen_string_literal: true

module Shared
  # TradeDoubler Conversions API receiver (POST subscription).
  #
  # Configure at TradeDoubler with receiverUrl pointing here and attributes such
  # as ${transactionId}, ${orderNumber}, ${messageTypeId}, ${publisherCommission},
  # ${epi}, ${epi2}, ${orderValue}, ${currencyId}, ${programId}.
  #
  # Auth: shared token in query (?token=) or header X-Tradedoubler-Token matching
  # TRADEDOUBLER_WEBHOOK_SECRET (or CONVERSIONS token). Fail closed when unset.
  class TradedoublerPostbacksController < ActionController::Base
    skip_forgery_protection
    include Shared::WriteThrottle
    self.write_throttle_limit = 300

    def create
      return head(:unauthorized) unless authorized?

      payload = request.request_parameters.presence || parse_body
      return head(:unprocessable_entity) unless payload.is_a?(Hash) || payload.respond_to?(:to_unsafe_h)

      expected_site = Shared::Tradedoubler.publisher_site_id
      site = payload["siteId"] || payload["site_id"]
      return head(:forbidden) if expected_site.present? && site.to_s != expected_site

      record = Shared::AffiliateConversion.record_from_postback!(payload)
      return head(:unprocessable_entity) if record.nil?

      head :ok
    rescue ActiveRecord::RecordInvalid, ArgumentError
      head :unprocessable_entity
    rescue JSON::ParserError
      head :bad_request
    end

    private

    def authorized?
      secret = ENV["TRADEDOUBLER_WEBHOOK_SECRET"].presence ||
               ENV["TRADEDOUBLER_CONVERSIONS_TOKEN"].presence
      return false if secret.blank?

      provided = request.headers["X-Tradedoubler-Token"].to_s.presence || params[:token].presence
      return false unless provided.is_a?(String) && provided.present?

      return false unless secret.bytesize == provided.bytesize

      ActiveSupport::SecurityUtils.secure_compare(secret, provided)
    end

    def parse_body
      raw = request.body.read
      return ActionController::Parameters.new({}) if raw.blank?

      JSON.parse(raw)
    end
  end
end
