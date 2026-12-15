# frozen_string_literal: true

require "application_system_test_case"

# A page that never arrives must not stop the feed: the status line says it
# failed, and the link becomes the way to try again.
class InfiniteScrollRecoveryTest < ApplicationSystemTestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    city = City.find_by!(domain: "brgen.no")

    owner = User.strict_loading(false).create!(
      email_address: "scroll-#{SecureRandom.hex(4)}@brgen.no", password: "password123", city:,
      username: "scroll_#{SecureRandom.hex(3)}", guest: false
    )
    @club = ActsAsTenant.with_tenant(city) do
      club = Community.create!(name: "Lag #{SecureRandom.hex(3)}", user: owner, privacy: "public")
      club.community_memberships.create!(user: owner, role: "owner")
      26.times { |n| Post.create!(user: owner, city:, community: club, title: "Innlegg #{n}", content: "Tekst") }
      club
    end
  end

  test "a page that never arrives says so and leaves the link as an ordinary one" do
    visit community_path(@club)
    answer_first_visit

    good = page.evaluate_script("document.querySelector('#community-posts-sentinel a').href")
    page.execute_script("document.querySelector('#community-posts-sentinel a').href = '/no-such-page'")
    within("#community-posts-sentinel") { click_link I18n.t("status.load_more") }
    assert_selector "#community-posts-sentinel [role=status]", text: I18n.t("status.load_more_failed"), wait: 25

    page.execute_script("document.querySelector('#community-posts-sentinel a').href = arguments[0]", good)
    within("#community-posts-sentinel") { click_link I18n.t("status.load_more") }
    assert_current_path(/page=2/, url: true)
    assert_selector "#community-posts > li", count: 1
  end
end
