# frozen_string_literal: true

require_relative "../../../__shared/app/services/shared/outbound_http"

class Weather
  BERGEN_LAT = 60.39
  BERGEN_LNG = 5.32
  API_URL = "https://api.open-meteo.com/v1/forecast"

  # The dashboard asks for this on every authenticated render. Uncached and
  # untimed it was a synchronous round trip to open-meteo in front of amber's
  # front page, on a 1 vCPU box — a slow upstream stalled the page and a hung
  # one held the Falcon fibre until the socket gave up on its own.
  CACHE_KEY = "amber:weather:bergen"
  CACHE_TTL = 15.minutes
  OPEN_TIMEOUT = 2
  READ_TIMEOUT = 3

  class << self
    def today
      # Negative caching matters as much as positive: without it an upstream
      # outage means one failed HTTP call per page view, which is the load
      # pattern that turns a degraded dependency into a degraded app. The
      # sentinel distinguishes "fetched, and it failed" from "not fetched".
      cached = Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL) { fetch || :unavailable }
      cached == :unavailable ? nil : cached
    rescue StandardError => e
      Rails.logger.warn("Weather cache: #{e.message}")
      nil
    end

    def fetch
      uri = URI("#{API_URL}?latitude=#{BERGEN_LAT}&longitude=#{BERGEN_LNG}" \
                "&current=temperature_2m,weathercode,windspeed_10m" \
                "&forecast_days=1")
      observe(JSON.parse(get(uri))["current"])
    rescue StandardError => error
      Rails.logger.warn("Weather: #{error.message}")
      nil
    end

    # The named stage between the API's payload and the app's forecast: one
    # reading turned into the four numbers the wardrobe screens show.
    def observe(current)
      return unless current.is_a?(Hash)

      code, temp, wind = current.values_at("weathercode", "temperature_2m", "windspeed_10m")
      # An absent field is not a clear, windless day at zero degrees.
      return unless code.is_a?(Integer) && code.between?(0, 99)
      return unless [ temp, wind ].all? { |value| value.is_a?(Numeric) && value.finite? } && wind >= 0

      { temp: temp.to_f, code: code, wind: wind.to_f, description: decode_weather(code) }
    end

    # The forecast in the reader's language. The description itself stays the
    # English word the rules read, and is what the cache holds.
    def label(weather)
      description = weather[:description].to_s
      I18n.t("advice.weather.#{description.parameterize(separator: "_")}", default: description)
    end

    def decode_weather(code)
      case code
      when 0 then "Clear"
      when 1..3 then "Partly cloudy"
      when 45, 48 then "Foggy"
      when 51..67 then "Rainy"
      when 71..77 then "Snowy"
      when 80..82 then "Showers"
      when 95..99 then "Thunderstorm"
      else "Mixed"
      end
    end

    private

    # Net::HTTP.get takes no timeout options, which is why the old call had
    # none. Going through start/request is the only way to bound it.
    def get(uri)
      response = Shared::OutboundHttp.request(
        uri, max_body: 64_000,
        open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT, write_timeout: OPEN_TIMEOUT
      )
      raise "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response.body
    end
  end
end
