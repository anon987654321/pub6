# frozen_string_literal: true

require "test_helper"

class CityPlacesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync!
    @city = City.find_by!(domain: "brgen.no")
    host! "maps.brgen.no"
  end

  test "every live city has a snapshot of real, credited places" do
    Brgen::DomainRegistry::LIVE_DOMAINS.each do |domain|
      data = JSON.parse(Brgen::CityPlaces.snapshot(domain).read)

      assert_equal "© OpenStreetMap contributors", data.fetch("credit"), domain
      assert_operator data.fetch("places").size, :>=, 20, domain
      kinds = data["places"].pluck("kind").uniq
      %i[nb en].each { |locale| kinds.each { |kind| assert I18n.exists?("maps.kinds.#{kind}", locale), "#{locale} #{kind}" } }
    end
  end

  test "an import repeats without duplicates and leaves entered places alone" do
    first = JSON.parse(Brgen::CityPlaces.snapshot("brgen.no").read).fetch("places").first
    entered = Place.create!(city: @city, name: first["name"], kind: "attraction", address: "Entered by hand",
                            latitude: first["latitude"], longitude: first["longitude"])

    count = Brgen::CityPlaces.new(@city).import!
    assert_no_difference -> { Place.count } do
      assert_equal count, Brgen::CityPlaces.new(@city).import!
    end

    assert_equal "Entered by hand", entered.reload.address
    assert_equal 1, Place.where(city: @city, name: first["name"]).count
  end

  test "the list and the place page credit OpenStreetMap" do
    Brgen::CityPlaces.new(@city).import!
    place = Place.find_by!(city: @city, source: "openstreetmap")

    [ "/places", "/places/#{place.to_param}" ].each do |path|
      get path
      assert_response :success
      assert_select "a[href=?]", "https://www.openstreetmap.org/copyright", text: "© OpenStreetMap contributors"
    end
  end

  test "a closed or unnamed element is not a place" do
    element = { "type" => "node", "id" => 1, "lat" => 60.1, "lon" => 5.1, "tags" => { "tourism" => "museum", "name" => "Old" } }

    assert Brgen::CityPlaces.row(element)
    assert_nil Brgen::CityPlaces.row(element.deep_merge("tags" => { "disused" => "yes" }))
    assert_nil Brgen::CityPlaces.row(element.merge("tags" => { "tourism" => "museum" }))
  end
end
