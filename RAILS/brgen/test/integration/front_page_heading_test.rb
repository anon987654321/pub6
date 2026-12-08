# frozen_string_literal: true

require "test_helper"

# The front page's hidden heading said "Hjem" while its current tab said
# "Forsiden", so a screen reader named one page two ways.
class FrontPageHeadingTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "brgen.no"
  end

  test "the front page heading is its current tab's name" do
    %w[nb en].each do |locale|
      get root_path(locale:)

      assert_response :success
      current = css_select("#nav_sections a[aria-current=page]").first
      refute_nil current, "#{locale}: no current tab"
      label = current.children.find(&:text?).text.strip
      assert_select "main h1", text: label, count: 1
    end
  end
end
