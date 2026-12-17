# frozen_string_literal: true

# A venue may be absent, but a linked place must belong to this city's directory.
module CityDirectoryPlace
  extend ActiveSupport::Concern

  included do
    belongs_to :place, optional: true
    validate :place_in_city_directory
  end

  private

  def directory_place
    return unless place_id

    PlaceDirectory.for_city_id(city_id).find_by(id: place_id)
  end

  def place_in_city_directory
    return if place_id.nil? && !association(:place).target
    return if directory_place

    errors.add(:place, :invalid)
  end
end
