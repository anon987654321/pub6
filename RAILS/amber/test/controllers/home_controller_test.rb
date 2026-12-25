# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class HomeControllerTest < ActionDispatch::IntegrationTest
  # Shared::ApplicationSetup declares morph refreshes with the scroll kept, and
  # the page is what has to carry that to Turbo.
  def test_the_page_tells_turbo_to_morph_refreshes_and_keep_the_scroll
    get root_url
    assert_select "head meta[name='turbo-refresh-method'][content='morph']", 1
    assert_select "head meta[name='turbo-refresh-scroll'][content='preserve']", 1
  end

  # The welcome popup was dropped from amber: it covered the first screen of the
  # shop window. Brgen keeps it; amber must not render it again.
  def test_the_home_page_opens_with_no_welcome_popup
    get root_url
    assert_response :success
    assert_select ".welcome_onboarding", 0
  end

  def test_legal_pages_are_public
    %w[/privacy /terms /cookies /safety /rules].each do |path|
      get path
      assert_response :success, path
      assert_includes response.body, "legal_prose"
    end
  end

  def test_the_guest_footer_links_the_amber_legal_pages
    get root_url
    # amber's own footer, not the shared one: safety and rules were missing here.
    body = response.body
    [ privacy_path, safety_path, rules_path ].each { |path| assert_includes body, %(href="#{path}") }
  end

  # Preserve the four-look introduction; contribution is one closed disclosure.
  def test_guest_root_is_the_mark_four_looks_community_and_footer
    get root_url
    assert_response :success
    assert_select ".amber_masthead__home .amber_logo_home", 1
    assert_select ".amber_corner a[href=?]", new_session_path
    # Through the key, so it follows the locale amber resolves to (nb by default).
    assert_select "h1", text: I18n.t("home.looks.title")
    assert_select ".amber_mannequin[data-controller=mannequin][hidden]", 1 do
      assert_select "canvas[aria-hidden=true]", 1
      assert_select ".amber_mannequin_carousel[data-controller=carousel] .swiper-slide", 4
      assert_select "a[href=?]", root_path(master: 1)
      assert_select "button[data-action=\"mannequin#toggle\"][hidden]", 1
    end
    assert_select "form[action=?]", stylist_messages_path, count: 0
    assert_select ".amber_look", 4
    # Every look is named: an outfit's own name, else the name for its place.
    css_select(".amber_look_title").each { |title| assert_predicate title.text.strip, :present? }
    assert_includes response.body, I18n.t("home.looks.names.morning")
    assert_select ".amber_look_position", minimum: 8
    # Each look opens on the whole outfit, then one slide per garment.
    assert_select ".amber_look:first-of-type .amber_look_slide:first-child figcaption", /\A#{Regexp.escape(I18n.t("home.looks.whole"))}/
    refute_includes response.body, "look-zone"
    # A garment name reaches the page whether or not a demo wardrobe is seeded.
    assert_includes response.body, "Gold hoop earrings"
    assert_select ".sidebar, .widgets", 0
    assert_select ".encounter_cta .button", 1
    assert_not_includes response.body, 'class="master_embed_frame"'
  end

  def test_guest_root_offers_the_folded_anonymous_composer
    get root_url
    assert_select "details.amber_compose_disclosure:not([open])", 1 do
      assert_select "summary", text: /#{Regexp.escape(I18n.t("amber.feed.compose_prompt"))}/
      assert_select "form[action=?]", posts_path do
        assert_select "textarea[name='post[body]']", 1
        assert_select "input[name='post[anonymous]'][value='true']", 1
        assert_select ".amber_compose_footer[hidden]", 0
        assert_select "input[type=submit]", 1
      end
    end
  end

  def test_the_footer_links_only_to_routes_that_answer
    get root_url
    hrefs = css_select(".amber_footer a[href]").map { |a| a["href"] }.reject { |href| href.start_with?("mailto:") }
    assert_operator hrefs.size, :>=, 25

    hrefs.uniq.each do |href|
      get href
      assert_includes [ 200, 302 ], response.status, "#{href} answered #{response.status}"
    end
  end

  def test_guest_frontpage_lists_recent_public_posts
    author = User.strict_loading(false).create!(email_address: "frontpage-post@example.com", password: "password")
    post = author.posts.create!(body: "<p>A thoughtful outfit note from the community.</p>")

    get root_url

    assert_response :success
    assert_select ".amber_home_posts" do
      assert_select "h2", text: I18n.t("pages.community")
      assert_select "article#post_#{post.id}.feed_card.post_reading_card", 1
      assert_select "#post_#{post.id} .post_reading_layout", 1
      assert_select "#post_#{post.id} .post_vote_rail", 1
      assert_select "a[href=?]", posts_path
    end
  end

  def test_guest_root_can_open_master_embed
    get root_url(master: 1)
    assert_response :success
    assert_includes response.body, 'class="master_embed_frame"'
    assert_includes response.body, Rails.application.config.x.master_web_url
  end

  # There was no signed-in test for this page at all, which is how a query
  # against a `price` column that does not exist survived: every authenticated
  # dashboard raised SQLite3::SQLException. Item stores price_cents.
  def test_signed_in_dashboard_renders_with_priced_items
    user = sign_in_as("dashboard@example.com")
    user.items.create!(title: "Gala dress", category: "Dresses", price_cents: 90_000, times_worn: 2)

    stub_weather { get root_url }

    assert_response :success
    assert_select "ul.cpw_list > li.cpw_row", text: /Gala dress/
    assert_select ".amber_mannequin", 1
    assert_select ".amber_mannequin_carousel .swiper-slide", 4
    assert_select "form[action=?]", stylist_messages_path do
      assert_select "textarea[name=question][required]"
      assert_select "input[name=wardrobe_consent][required]:not([checked])"
    end
  end

  def test_signed_in_dashboard_offers_a_look_for_today
    user = sign_in_as("dashboard-look@example.com")
    user.items.create!(title: "Linen shirt", category: "Tops", material: "linen")
    user.items.create!(title: "Wide trousers", category: "Bottoms")
    user.items.create!(title: "Loafers", category: "Shoes", material: "leather")
    user.items.create!(title: "Wool coat", category: "Outerwear")

    stub_weather(temp: 3.0, description: "Snowy") { get root_url }

    assert_response :success
    assert_select "#today-look-title"
    assert_select ".amber_mannequin_outfit:first-child[aria-label*=\"Linen shirt\"]", 1
    # Cold and snowy, so the assistant reaches for the coat.
    assert_select ".today_look_pick", text: /Wool coat/
    # Saving posts to the same endpoint the dressing room uses.
    assert_select "form[action=?]", save_look_outfits_path
  end

  # Utilisation counted `updated_at`, so any background write to an item made
  # the front page claim it had been worn.
  def test_utilisation_counts_wears_not_touches
    user = sign_in_as("dashboard-utilisation@example.com")
    touched = user.items.create!(title: "Never worn but re-tagged", category: "Tops", times_worn: 4)
    worn = user.items.create!(title: "Actually worn", category: "Tops")
    worn.wear!(worn_on: Date.current)
    touched.update!(analysis_status: "complete") # bumps updated_at, not a wear

    stub_weather { get root_url }

    assert_response :success
    # One of two garments, not two of two.
    assert_select ".dash_stats dd", text: "50%"
  end

  def test_utilisation_excludes_future_wears
    user = sign_in_as("dashboard-future-wear@example.com")
    item = user.items.create!(title: "Not yet worn", category: "Tops", last_worn_on: Date.tomorrow)
    WearLog.create!(user: user, item: item, worn_on: Date.tomorrow)

    stub_weather { get root_url }

    assert_response :success
    assert_select ".dash_stats dd", text: "0%"
  end

  # The week's plan formats a Date with :day, which existed only under
  # time.formats, so the dashboard raised as soon as anything was planned.
  def test_signed_in_dashboard_shows_the_week_plan
    user = sign_in_as("dashboard-plan@example.com")
    outfit = user.outfits.create!(name: "Fredagsantrekk")
    user.planned_outfits.create!(outfit:, planned_date: Date.current)

    stub_weather { get root_url }

    assert_response :success
    assert_select ".plan_date", text: I18n.l(Date.current, format: :day)
    assert_select "ul.plan_list > li.plan_row a", text: "Fredagsantrekk"
  end

  # The dashboard named no place and kept its own 10/20 °C thresholds; the
  # outfits page gave no dressing note at all. Both now say StyleAssistant's.
  def test_the_dashboard_and_outfits_page_give_the_same_weather_advice
    sign_in_as("dashboard-weather@example.com")
    advice = I18n.t("home.wear_layers")

    stub_weather(temp: 4.0, description: "Rainy") { get root_url }
    assert_select ".weather_bar", text: /Bergen.*Regn.*4.*#{Regexp.escape(advice)}/m
    assert_select ".weather_bar svg"

    stub_weather(temp: 4.0, description: "Rainy") { get outfits_url }
    assert_includes response.body, advice
  end

  def test_signed_in_dashboard_survives_an_empty_wardrobe
    sign_in_as("dashboard-empty@example.com")

    stub_weather { get root_url }

    assert_response :success
    assert_select "#today-look-title", 0
  end

  private

  def sign_in_as(email)
    user = User.strict_loading(false).create!(email_address: email, password: "password")
    post session_path, params: { email_address: user.email_address, password: "password" }
    user
  end

  # Weather.today reaches open-meteo over the network; tests must not.
  def stub_weather(temp: nil, description: nil, &block)
    forecast = temp && { temp: temp, code: 0, wind: 0.0, description: description }
    Weather.stub(:today, forecast, &block)
  end
end
