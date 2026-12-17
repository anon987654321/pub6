# frozen_string_literal: true

namespace :brgen do
  namespace :places do
    desc "Development only: refresh config/places from OpenStreetMap for the live cities"
    task fetch: :environment do
      abort "Fetch on a development machine; production reads the committed snapshot." if Rails.env.production?

      rows = Brgen::CitySeed::ROWS.select { |row| Brgen::DomainRegistry::LIVE_DOMAINS.include?(row.domain) }
      rows.each do |row|
        snapshot = Brgen::CityPlaces.snapshot(row.domain)
        next if snapshot.file? && snapshot.mtime > 1.day.ago

        puts "#{row.name}: #{Brgen::CityPlaces.new(row).fetch!} places"
        sleep 5
      end
    end

    desc "Put the committed OpenStreetMap places on each live city's map"
    task import: :environment do
      City.where(domain: Brgen::DomainRegistry::LIVE_DOMAINS).order(:name).each do |city|
        puts "#{city.name}: #{Brgen::CityPlaces.new(city).import!} places"
      end
    end
  end
end
