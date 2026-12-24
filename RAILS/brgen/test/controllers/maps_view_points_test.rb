# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# The maps page embedded its points once and never asked again, however far the
# reader panned; and the canvas's circles were the only way to reach a point.
class MapsViewPointsTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @bryggen = Place.create!(city: @city, name: "Bryggen", kind: "attraction", latitude: 60.3974, longitude: 5.3244)
    @floyen = Place.create!(city: @city, name: "Fløyen", kind: "attraction", latitude: 60.3950, longitude: 5.3430)
    host! "maps.brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "the map asks for the points in a new view as JSON, through the bbox" do
    get "/", params: { sw_lat: 60.396, sw_lng: 5.320, ne_lat: 60.399, ne_lng: 5.330 }, as: :json

    assert_response :success
    titles = response.parsed_body.map { _1["title"] }
    assert_includes titles, "Bryggen"
    refute_includes titles, "Fløyen"
  end

  test "bounding boxes reveal only the public precision of a place" do
    private_pin = Place.create!(city: @city, name: "Coarse pin", kind: "attraction",
                                latitude: 60.3974, longitude: 5.3244, location_precision: "city")
    get "/", params: { sw_lat: 60.399, sw_lng: 5.319, ne_lat: 60.401, ne_lng: 5.321 }, as: :json
    assert_response :success
    pin = response.parsed_body.find { |row| row["title"] == private_pin.name }
    assert_equal [ 60.4, 5.32 ], pin&.values_at("lat", "lng")

    get "/", params: { sw_lat: 60.397, sw_lng: 5.324, ne_lat: 60.398, ne_lng: 5.325 }, as: :json
    assert_response :success
    refute_includes response.parsed_body.map { |row| row["title"] }, private_pin.name
  end

  test "two cached map views do not share the same bounding box" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      get "/", params: { sw_lat: 60.396, sw_lng: 5.320, ne_lat: 60.399, ne_lng: 5.330 }, as: :json
      assert_response :success
      assert_includes response.parsed_body.map { _1["title"] }, "Bryggen"

      get "/", params: { sw_lat: 60.394, sw_lng: 5.340, ne_lat: 60.396, ne_lng: 5.350 }, as: :json
      assert_response :success
      titles = response.parsed_body.map { _1["title"] }
      assert_includes titles, "Fløyen"
      refute_includes titles, "Bryggen"
    end
  end

  test "the page says where to refetch and carries the list the HUD fills" do
    get "/"

    assert_select "section[data-controller~=map][data-map-points-url-value='/']"
    assert_select ".map_hud details.map_point_list summary", /#{I18n.t("maps.point_list")}/
    assert_select ".map_hud details.map_point_list ul[data-map-target=list]"
  end
end
