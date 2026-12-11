# frozen_string_literal: true

require "test_helper"

# The privacy, terms and cookies pages carry one "last updated" date, read
# from PagesController::UPDATED_ON and written out per locale, so the
# Norwegian and English pages cannot name different days. Each page's own
# nav of the other legal pages is labelled, apart from the footer's.
class LegalPagesDateTest < ActionDispatch::IntegrationTest
  ISO = PagesController::UPDATED_ON.iso8601

  test "about follows the city and vertical and offers both languages" do
    host! "brgen.no"
    get "/about"
    assert_response :success
    assert_select "article h1", text: "Om Bergen"
    assert_select "footer a[href='/about']"
    get "/about", params: { locale: "en" }
    assert_select "article h1", text: "About Bergen"

    host! "dating.lsangeles.com"
    get "/about"
    assert_response :success
    assert_select "article h1", text: "Dating in Los Angeles"

    host! "marketplace.lsangeles.com"
    get "/food/about"
    assert_response :success
    assert_select "article h1", text: "Takeaway in Los Angeles"
    assert_select "link[rel=canonical][href=?]", food_about_url(locale: "en")
    assert_select "link[rel=alternate][hreflang=nb][href=?]", food_about_url(locale: "nb")
    assert_select "footer a[href='/food/about']"
  end

  test "every legal page dates itself from the one constant, in both languages" do
    { "brgen.no" => /12\. august 2026/, "lsangeles.com" => /August 12, 2026|12 August 2026/ }.each do |host, words|
      host! host
      %w[/privacy /terms /cookies].each do |path|
        get path

        assert_response :success
        assert_select "p.legal_updated time[datetime='#{ISO}']", text: words
      end
    end
  end

  test "brgen's terms are a social network's, not the ports catalogue's" do
    host! "brgen.no"
    get "/terms"

    assert_select "h2", text: I18n.t("legal.terms_page.acceptable_heading", locale: :nb)
    assert_select "h2", text: I18n.t("legal.terms_page.catalogue_heading", locale: :nb), count: 0
  end

  test "the legal pages' own nav has a name of its own" do
    host! "brgen.no"
    %w[/privacy /terms /cookies].each do |path|
      get path

      assert_select "article.legal_prose nav[aria-label=?]", "Andre juridiske sider"
    end
  end
end
