# frozen_string_literal: true

require "test_helper"

class FoodListingTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(email_address: "giver@example.com", password: "correct horse battery staple")
    Geocoder::Lookup::Test.add_stub("Kaigaten 1, Bergen", [ { "coordinates" => [ 60.39, 5.33 ] } ])
  end

  teardown { Geocoder::Lookup::Test.delete_stub("Kaigaten 1, Bergen") }

  def listing(**attributes)
    FoodListing.create!(user: @user, title: "Brød", quantity: 2, unit: "bags",
                        available_until: 1.day.from_now, pickup_address: "Kaigaten 1, Bergen", **attributes)
  end

  test "an address alone is geocoded" do
    geocoded = listing
    assert_equal [ 60.39, 5.33 ], [ geocoded.latitude, geocoded.longitude ]
  end

  test "coordinates given with the address are kept" do
    kept = listing(latitude: 60.4, longitude: 5.3).reload
    assert_equal [ 60.4, 5.3 ], [ kept.latitude, kept.longitude ]
  end
end
