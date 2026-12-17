# frozen_string_literal: true

require "json"

module Brgen
  # Real named places for each live city, from OpenStreetMap.
  #
  # fetch! runs on a development machine and writes a reviewed snapshot under
  # config/places; import! reads it. A production host never queries Overpass.
  # Data © OpenStreetMap contributors, ODbL 1.0; the place pages carry the credit.
  class CityPlaces
    DIRECTORY = Rails.root.join("config/places")
    ENDPOINT = URI("https://overpass-api.de/api/interpreter")
    SOURCE = "openstreetmap"
    RADIUS = 6_000
    LIMIT = 150
    # A place already on the map under the same name this close is the same one.
    SAME_PLACE_KM = 0.4

    # [OSM key, value, kind]. The first that matches names the place.
    KINDS = [
      %w[tourism museum museum], %w[tourism gallery gallery], %w[amenity theatre venue],
      %w[amenity arts_centre venue], %w[amenity concert_hall venue], %w[amenity cinema cinema],
      %w[amenity library library], %w[amenity marketplace market], %w[tourism viewpoint viewpoint],
      %w[tourism zoo attraction], %w[tourism aquarium attraction], %w[historic castle attraction],
      %w[historic fort attraction], %w[leisure swimming_area swimming], %w[leisure park park],
      %w[leisure garden park], %w[leisure sports_centre sports], %w[tourism attraction attraction]
    ].freeze

    def self.snapshot(domain) = DIRECTORY.join("#{domain}.json")

    def initialize(city) = @city = city

    def fetch!
      places = self.class.rows(elements)
      DIRECTORY.mkpath
      self.class.snapshot(@city.domain).write("#{JSON.pretty_generate(licence: "ODbL 1.0", credit: "© OpenStreetMap contributors", retrieved_on: Date.current.iso8601, places:)}\n")
      places.size
    end

    def self.rows(elements)
      found = elements.filter_map { |element| row(element) }.uniq { |place| place[:name].downcase }
      found.sort_by { |place| [ place.delete(:notable) ? 0 : 1, place[:name] ] }.first(LIMIT).sort_by { |place| place[:name] }
    end

    def self.row(element)
      tags = element.fetch("tags", {})
      point = element["center"] || element
      kind = KINDS.find { |key, value, _kind| tags[key] == value }&.last
      return unless kind && tags["name"].present? && point["lat"] && !closed?(tags)

      { id: "#{element["type"]}/#{element["id"]}", name: tags["name"].split(";").first.strip, kind:, address: address(tags),
        latitude: point["lat"].round(6), longitude: point["lon"].round(6), notable: tags.key?("wikidata") }.compact
    end

    def self.closed?(tags) = tags.keys.any? { |key| key.start_with?("disused", "abandoned", "demolished") } || tags["access"] == "private"

    def self.address(tags)
      street = tags["addr:street"]
      [ street, tags["addr:housenumber"] ].compact.join(" ") if street
    end

    # Upserts by OSM identity. A place someone entered by hand keeps its own
    # words, and a rejected one stays rejected.
    def import!
      path = self.class.snapshot(@city.domain)
      return 0 unless path.file?

      data = JSON.parse(path.read)
      observed = Date.iso8601(data.fetch("retrieved_on"))
      mine = Place.where(city_id: @city.id)
      imported = mine.where(source: SOURCE).index_by(&:external_id)
      entered = mine.where.not(source: SOURCE).to_a
      data.fetch("places").count do |row|
        next if entered.any? { |place| same?(place, row) }

        place = imported[row["id"]] || Place.new(city: @city, source: SOURCE, external_id: row["id"])
        place.update!(row.slice("name", "kind", "address", "latitude", "longitude").merge("last_observed_at" => observed))
      end
    end

    private

    # The public server sheds load with an error page; it asks callers to wait.
    def elements
      4.times do |attempt|
        sleep attempt * 30
        response = Shared::OutboundHttp.request(ENDPOINT, method: :post, headers: { "Content-Type" => "application/x-www-form-urlencoded", "User-Agent" => "city-places/1.0" },
                                                          body: URI.encode_www_form(data: query), read_timeout: 120, max_body: 20.megabytes)
        return JSON.parse(response.body).fetch("elements") if response.code == "200"
      rescue Shared::OutboundHttp::DeadlineExceeded, Net::ReadTimeout
        next
      end
      raise "OpenStreetMap did not answer for #{@city.name}"
    end

    def same?(place, row)
      place.name.casecmp?(row["name"]) &&
        Place.haversine(place.latitude, place.longitude, *row.values_at("latitude", "longitude")) < SAME_PLACE_KM
    end

    def query
      around = "(around:#{RADIUS},#{@city.latitude},#{@city.longitude})"
      selectors = KINDS.group_by(&:first).map do |key, rows|
        "nwr[\"#{key}\"~\"^(#{rows.map { |row| row[1] }.join("|")})$\"][\"name\"]#{around};"
      end
      "[out:json][timeout:90];(#{selectors.join});out center tags;"
    end
  end
end
