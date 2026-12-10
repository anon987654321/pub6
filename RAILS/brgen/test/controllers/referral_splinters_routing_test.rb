# frozen_string_literal: true

require "test_helper"

class ReferralSplintersRoutingTest < ActionDispatch::IntegrationTest
  TOKEN = "splinter_iv.tag.ciphertext"

  test "creates referral splinters from the collection route" do
    assert_routing(
      { method: "post", path: "/referral_splinters" },
      { controller: "referral_splinters", action: "create" }
    )
  end

  test "shows the complete opaque token rather than treating its dots as a format" do
    assert_routing(
      { method: "get", path: "/referral_splinters/#{TOKEN}" },
      { controller: "referral_splinters", action: "show", token: TOKEN }
    )
  end

  test "redeems the complete opaque token" do
    assert_routing(
      { method: "post", path: "/referral_splinters/#{TOKEN}/redeem" },
      { controller: "referral_splinters", action: "redeem", token: TOKEN }
    )
  end
  # The page drew its own <main> inside the layout's, so a screen reader met
  # two main landmarks. It is a section of the one main now.
  test "a shared invitation page has one main landmark" do
    referrer = User.create!(email_address: "splinter-#{SecureRandom.hex(4)}@example.test", password: "password123")
    token = Shared::ReferralSplinter.generate!(referrer:, vertical: "playlist")

    host! "brgen.no"
    get referral_splinter_path(token)

    assert_response :success
    assert_select "main", 1
    assert_select "main#main-content .brgen_splinter_card", 1
  end
end
