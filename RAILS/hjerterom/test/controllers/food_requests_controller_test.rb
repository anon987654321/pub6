# frozen_string_literal: true

require "test_helper"

class FoodRequestsControllerTest < ActionDispatch::IntegrationTest
  PASSWORD = "correct horse battery staple"

  setup do
    owner = User.create!(email_address: "giver@example.com", password: PASSWORD)
    @listing = FoodListing.create!(user: owner, title: "Brød", quantity: 4, unit: "bags",
                                   status: "available", available_until: 2.days.from_now)
    @requester = User.create!(email_address: "taker@example.com", password: PASSWORD)
    post session_path, params: { email_address: @requester.email_address, password: PASSWORD }
  end

  test "the listing's request form posts the fields the controller permits" do
    get food_listing_path(@listing)

    assert_select "#food_request_form textarea[name='food_request[message]']"
    assert_select "#food_request_form input[name='food_request[pickup_time]']"
  end

  test "a requester can ask for a pickup" do
    assert_difference -> { @listing.food_requests.count } do
      post food_listing_food_requests_path(@listing), params: { food_request: { message: "Kan hente i kveld" } }
    end
    assert_redirected_to food_listing_path(@listing)
  end

  test "the listing owner sees and accepts a pickup request" do
    request = @listing.food_requests.create!(user: @requester, message: "Kan hente i kveld")
    delete session_path
    post session_path, params: { email_address: "giver@example.com", password: PASSWORD }

    get food_listing_path(@listing)
    assert_select "#food_request_#{request.id}", text: /Kan hente i kveld/

    patch food_listing_food_request_path(@listing, request), params: { status: "accepted" }
    assert_equal "accepted", request.reload.status
  end
end
