# frozen_string_literal: true

require "application_system_test_case"

# Page two has to arrive for everyone who can read page one, land in the list,
# and follow from it. The StimulusReflex version of this did none of the three:
# the reflex channel refuses a signed-out visitor, and for a signed-in one
# nothing set Current.user or the city's tenant on the socket.
class InfiniteScrollPagingTest < ApplicationSystemTestCase
  include CityHostSystemTest

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    @city = City.find_by!(domain: "brgen.no")
    @owner = User.strict_loading(false).create!(
      email_address: "paging-#{SecureRandom.hex(4)}@brgen.no", password: "password123", city: @city,
      username: "paging_#{SecureRandom.hex(3)}", guest: false
    )
    @club = ActsAsTenant.with_tenant(@city) do
      club = Community.create!(name: "Lag #{SecureRandom.hex(3)}", user: @owner, privacy: "public")
      club.community_memberships.create!(user: @owner, role: "owner")
      27.times { |n| Post.create!(user: @owner, city: @city, community: club, title: "Innlegg #{n}", content: "Tekst") }
      club
    end
  end

  test "a signed-out visitor gets page two in the same list" do
    assert_second_page_arrives
  end

  test "a signed-in member does too" do
    sign_in_on_city(@owner)
    assert_second_page_arrives
  end

  private

  def assert_second_page_arrives
    visit_city(nil, community_path(@club))
    answer_first_visit
    assert_selector "#community-posts > li", count: 25
    page.execute_script("document.querySelector('#community-posts-sentinel').scrollIntoView()")

    assert_selector "#community-posts > li", count: 27, wait: 10
    assert_no_selector "#community-posts-sentinel"
    assert_selector ".infinite-scroll-end", text: I18n.t("status.end_of_list")
  end
end
