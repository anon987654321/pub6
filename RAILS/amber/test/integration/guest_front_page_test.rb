# frozen_string_literal: true

require "test_helper"

# The front page as a stranger meets it on a box where nothing was seeded,
# which is what production was: names without pictures and a bare mannequin.
class GuestFrontPageTest < ActionDispatch::IntegrationTest
  setup { Item.where(user: Amber::DemoWardrobe.user).destroy_all if Amber::DemoWardrobe.user }

  test "every look is dressed from the pictures the app ships" do
    Amber::HomeLooks.looks_for.each do |look|
      assert_operator look.garments.size, :>=, 4, look.name
      look.garments.each { |garment| assert_path_exists Rails.root.join("app/assets/images", garment.photo) }
    end

    get root_path
    assert_select ".amber_mannequin_outfit", 4
    assert_select ".amber_mannequin_garment img[src*='/assets/wardrobe/']:not([alt=''])", 16
    assert_select ".amber_look_placeholder", 0
    assert_select ".amber_generated_note"
  end

  test "it says what Amber is and links only to pages a guest can open" do
    get root_path
    assert_select ".amber_purpose", text: I18n.t("home.purpose")

    css_select(".amber_editorial_nav a").each do |link|
      get link["href"]
      assert_response :success, link["href"]
    end
  end

  test "no shipped garment borrows a brand" do
    rows = Amber::DressingRoom::FALLBACK.values.flatten + Amber::AmberDemoSeeder::ITEMS
    assert_empty rows.select { |row| row.key?(:brand) }
  end

  test "a post says its words once, as text and not as markup" do
    author = User.strict_loading(false).create!(email_address: "once@example.com", password: "password")
    long = "Regnjakke over ullgenseren i dag, og skoene som tåler vann, fordi det er Bergen og november igjen."
    author.posts.create!(body: "<p>#{long}</p><script>alert(1)</script>")

    get root_path
    assert_equal 1, css_select(".amber_home_posts").text.scan(long).size
    refute_includes css_select(".amber_home_posts").text, "<p>"
    assert_select ".amber_home_posts script", 0
    assert_select ".feed_card_byline a time"
  end

  test "the not-found page answers in both languages and leads somewhere open" do
    page = Nokogiri::HTML(Rails.public_path.join("404.html").read)
    assert_includes page.at_css("h1").text, "Siden finnes ikke"
    assert_includes page.at_css("h1 [lang=en]").text, "Page not found"
    page.css("nav a").each do |link|
      get link["href"]
      assert_includes [ 200, 301, 302 ], response.status, link["href"]
      refute_equal new_session_url, response.location
    end
  end
end
