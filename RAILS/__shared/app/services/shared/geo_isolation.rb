# frozen_string_literal: true

module Shared
  # The rounded point a nearby search starts from: four decimals, about 11 m.
  # Pure arithmetic, so no lock: every nearby search used to queue on one mutex.
  class GeoIsolation
    def self.compute_isolated_bounds(coordinates)
      raise ArgumentError, "Malformed coordinate matrix" unless coordinates.is_a?(Hash)

      lat = Float(coordinates[:latitude])
      lng = Float(coordinates[:longitude])
      raise ArgumentError, "Coordinates outside geographic bounds" unless lat.between?(-90, 90) && lng.between?(-180, 180)

      { status: :secure, bounds: [ lat.round(4), lng.round(4) ] }
    rescue StandardError => e
      { status: :error, message: e.message }
    end
  end
end
