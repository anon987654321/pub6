# frozen_string_literal: true

require "test_helper"

# The brand mark's accessible name is the wordmark it shows (WCAG 2.5.3):
# an aria-label of "Home" or "Brgen hjem" replaced the visible word, so a
# speech-control user saying "brgen" found no link of that name.
class BrandMarkNameTest < ActionDispatch::IntegrationTest
  test "the brand mark is named by its visible wordmark" do
    %w[brgen.no lsangeles.com].each do |host|
      host! host
      get "/privacy"

      assert_response :success
      mark = css_select("a.brand_mark").first
      refute_nil mark, "#{host} renders the brand mark"
      assert_nil mark["aria-label"], "#{host}: an aria-label would replace the wordmark in the name"
      # The particle overlay repeats the label under aria-hidden; the name skips it.
      named = mark.css(".brand_text").first.xpath(".//text()[not(ancestor::*[@aria-hidden=\"true\"])]").text
      # The mark names the brand (operator, 2026-08-27): the city alone, no
      # TLD — the name still is the visible wordmark, which is the WCAG point.
      assert_equal host.split(".").first, named.strip
      icon = css_select('link[rel="icon"][type="image/svg+xml"]').first
      assert_equal "/tenant-icons/#{host.first}.svg", icon["href"]
      assert Rails.root.join("public", icon["href"].delete_prefix("/")).file?
    end
  end
end
