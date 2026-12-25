# frozen_string_literal: true

require "test_helper"

# A partner is credited for a person who clicked. A chat preview, a crawler or a
# hover prefetch reaches the shop, and earns nothing.
class PartnerClicksTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    owner = person("pc_owner")
    @partner = person("pc_partner")
    store = Marketplace::Store.create!(owner:, name: "Boden", slug: "boden-#{SecureRandom.hex(3)}", active: true)
    program = Partner::Program.create!(store:, city: @city, name: "Vennskap", status: "open", commission_model: "cpa_percent",
                                       commission_rate: 550, attribution_hours: 24, hold_days: 7)
    @membership = Partner::Membership.create!(program:, user: @partner)
    @membership.approve!
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(handle)
    handle = "#{handle}_#{SecureRandom.hex(3)}"
    User.strict_loading(false).create!(email_address: "#{handle}@brgen.no", password: "password123", username: handle,
                                       guest: false, city: @city)
  end

  test "a person's click is recorded and redirected" do
    assert_difference -> { Partner::Click.count }, 1 do
      get partner_click_path(@membership.token), headers: { "User-Agent" => "Mozilla/5.0 (iPhone)" }
    end
    assert_response :redirect
  end

  test "a crawler still reaches the shop but earns no click" do
    assert_no_difference -> { Partner::Click.count } do
      get partner_click_path(@membership.token), headers: { "User-Agent" => "Slackbot-LinkExpanding 1.0" }
    end
    assert_response :redirect
  end

  test "a prefetch still reaches the shop but earns no click" do
    assert_no_difference -> { Partner::Click.count } do
      get partner_click_path(@membership.token),
          headers: { "User-Agent" => "Mozilla/5.0 (iPhone)", "Sec-Purpose" => "prefetch" }
    end
    assert_response :redirect
  end
end
