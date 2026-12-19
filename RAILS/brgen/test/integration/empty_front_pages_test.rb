# frozen_string_literal: true

require "test_helper"

# What a city says before anybody has joined in: true sentences, one next step,
# and no controls for a list that does not exist.
class EmptyFrontPagesTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.with_tenant(@city) { Post.delete_all }
  end

  def place(name, **attributes)
    Place.create!(city: @city, name:, kind: "park", latitude: 60.39, longitude: 5.32,
                  source: "openstreetmap", external_id: "node/#{name}", **attributes)
  end

  test "an empty feed shows five places as places, credited, and no rejected one" do
    7.times { |n| place("Park #{n}") }
    rejected = place("Feil sted", verification_state: "rejected")
    host! "brgen.no"
    get "/"

    assert_select ".city_places h2", text: "Steder i #{@city.name}"
    assert_select ".city_places li a[href*='//maps.brgen.no/places/']", count: 5
    assert_select ".city_places li span", text: /Park/
    assert_select ".city_places a[href='https://www.openstreetmap.org/copyright']"
    refute_includes response.body, rejected.name
  end

  test "places leave once a search is made" do
    place("Nygårdsparken")
    host! "brgen.no"
    get "/", params: { q: "ingenting" }
    assert_select ".city_places", count: 0
  end

  test "takeaway without kitchens invites one and ranks nothing" do
    Takeaway::Restaurant.delete_all
    host! "takeaway.brgen.no"
    get "/"

    assert_select ".empty_state_title", text: "Ingen kjøkken i #{@city.name} er med ennå"
    assert_select ".empty_state_action", text: "Legg til kjøkkenet ditt"
    assert_select "#takeaway-restaurants-heading, .store_pills, .store_shortcut_well", count: 0
    refute_match(/demo|prøvebestilling/i, css_select("main").text)

    get "/", params: { cuisine: "thai" }
    assert_select ".store_shortcut_well", minimum: 2
  end

  test "marketplace without listings shows no filters and no empty frame" do
    Marketplace::Listing.delete_all
    host! "markedsplass.brgen.no"
    get "/"

    assert_select ".listing_filters, .bol_market_hero_media, .deal_cats", count: 0
    assert_select ".empty_state_action"
  end

  test "tv with nothing to show says so once, with one thing to do" do
    Tv::Video.delete_all
    Tv::LiveStream.delete_all
    host! "tv.brgen.no"
    get "/"

    assert_select "main h1.visually_hidden", text: "TV"
    assert_select ".empty_state", count: 1
    assert_select ".empty_state_action", count: 1
  end

  FRONT_PAGES = { nil => "/", "tv" => "/", "takeaway" => "/", "markedsplass" => "/", "maps" => "/", "playlist" => "/" }.freeze

  test "no public page prints a note meant for us" do
    each_front_page do |name|
      refute_match(/git dig|\bpub[2-6]\b|do_not_restore|tracks\.yml|\bTODO\b|\bFIXME\b|translation missing/i, css_select("body").text, name)
    end
    assert_select ".playlist_outside_note[hidden]"
  end

  test "every site describes itself in its own words" do
    descriptions = []
    each_front_page { descriptions << css_select("meta[name=description]").first["content"] }

    assert_equal descriptions.uniq, descriptions
    descriptions.each { |words| assert_includes words, @city.name }
  end

  private

  def each_front_page
    FRONT_PAGES.each do |sub, path|
      name = [ sub, "brgen.no" ].compact.join(".")
      host! name
      get path
      assert_response :success, name
      yield name
    end
  end
end
