# frozen_string_literal: true

require "test_helper"

# The root is the 2024 search page: the wordmark, one field and a way to
# browse. /ports, and the root with any query, filter or order, is the listing.
class PortsLandingTest < ActionDispatch::IntegrationTest
  setup do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "devel", slug: "devel")
    @port = Port.create!(platform:, category:, name: "git", version: "2.45", pkgpath: "devel/git")
  end

  test "the root is a search page with no listing" do
    get root_path

    assert_response :success
    assert_select "section.ports_landing h1", text: "bsdports", count: 1
    assert_select "section.ports_landing [role=search] form[action=?]", ports_path
    # The menu over the page already leads to the list and the categories.
    assert_select "nav a[href=?]", ports_path
    assert_select "section.ports_landing a[href=?], section.ports_landing a[href=?]", ports_path, categories_path, count: 0
    assert_select "li.port_row", count: 0
    assert_select "header.page_header", count: 0
  end

  test "the listing stays at /ports and under any query on the root" do
    get ports_path
    assert_select "section.ports_landing", count: 0
    assert_select "li.port_row", minimum: 1

    get root_path(q: "git", sort: "updated")
    assert_select "section.ports_landing", count: 0
    assert_select "li.port_row", minimum: 1
  end
end
