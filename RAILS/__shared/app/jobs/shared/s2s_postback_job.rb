# frozen_string_literal: true

require "net/http"
require "uri"
require_relative "../../services/shared/outbound_http"

module Shared
  class S2sPostbackJob < ApplicationJob
    class RetryableResponse < StandardError; end

    queue_as :default
    retry_on Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNRESET, RetryableResponse,
             wait: :polynomially_longer, attempts: 5

    MEDIAGO_URL = "https://sync.mediago.io/api/bidder/postback"
    REVCONTENT_URL = "https://trends.revcontent.com/api/v1/conversion.php"

    def perform(conversion_id)
      conversion = S2sConversion.find(conversion_id)
      attribution = S2sAttribution.find_by(user_id: conversion.user_id)
      return unless attribution

      results = conversion.postback_results.to_h.stringify_keys
      # Each provider is sent once: a retry after one succeeded and the other
      # failed repeats only the one that failed.
      {
        "mediago" => [MEDIAGO_URL, mediago_parameters(conversion, attribution)],
        "revcontent" => [REVCONTENT_URL, revcontent_parameters(conversion, attribution)],
      }.each do |provider, (url, parameters)|
        next if parameters.nil? || results.key?(provider)

        results[provider] = dispatch(url, parameters)
        conversion.update!(postback_results: results)
      end

      # No eligible/configured provider is not a failed delivery. Keep the row
      # queued so missing account configuration or currency can be corrected
      # without writing a false provider result.
      return conversion if results.empty?

      conversion.update!(postback_results: results, status: delivery_state(results))
    end

    private

    # Only in the account's configured currency: MediaGo books the price as given.
    def mediago_parameters(conversion, attribution)
      currency = ENV["MEDIAGO_CURRENCY"].to_s.strip.upcase
      return unless attribution.mediago_tracking_id.present? && ENV["MEDIAGO_ACCOUNT_NAME"].present? &&
                    currency.present? && currency == conversion.currency.to_s.upcase

      { trackingid: attribution.mediago_tracking_id, conversiontype: 8,
        conversionprice: decimal_price(conversion.amount_cents),
        includeintotalconversion: 1, accountname: ENV.fetch("MEDIAGO_ACCOUNT_NAME") }
    end

    # Revcontent documents amount as a non-zero whole-dollar value. Do not
    # turn NOK/EUR/etc. into an apparent USD amount; no FX rate is available
    # here, and inventing one would corrupt the advertiser's ROAS.
    def revcontent_parameters(conversion, attribution)
      # Whole dollars from the integer minor units: (cents + 50) / 100 rounds
      # the half dollar up with no Float on the path. Conversions are positive
      # commissions, and the guard below refuses the rest.
      amount = (conversion.amount_cents.to_i + 50) / 100
      return unless attribution.revcontent_rc_uuid.present? && ENV["REVCONTENT_API_KEY"].present? &&
                    conversion.currency.to_s.upcase == "USD" && amount.positive?

      { api_key: ENV.fetch("REVCONTENT_API_KEY"), rc_uuid: attribution.revcontent_rc_uuid, amount: }
    end

    # The exact decimal string for a minor-unit amount: integer arithmetic
    # only, because a Float half-unit can land on either side of the second
    # decimal depending on the binary representation, which is not a rounding
    # rule.
    def decimal_price(cents)
      cents = cents.to_i
      magnitude = cents.abs
      format("%s%d.%02d", cents.negative? ? "-" : "", magnitude / 100, magnitude % 100)
    end

    def delivery_state(results)
      delivered = results.values.map { |result| result.fetch("code", 500).between?(200, 299) }
      if delivered.all? then "sent"
      elsif delivered.any? then "partial"
      else "failed"
      end
    end

    def dispatch(endpoint, parameters)
      uri = URI(endpoint)
      uri.query = URI.encode_www_form(parameters)
      response = Shared::OutboundHttp.request(
        uri, headers: { "User-Agent" => "Brgen-S2S-Attribution/1.0" },
        max_body: 16_384, open_timeout: 3, read_timeout: 5, write_timeout: 3
      )
      code = response.code.to_i
      raise RetryableResponse, "S2S provider returned HTTP #{code}" if code == 429 || code >= 500

      { "code" => code }
    end
  end
end
