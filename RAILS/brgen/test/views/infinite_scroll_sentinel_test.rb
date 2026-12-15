# frozen_string_literal: true

require "test_helper"

# shared/_infinite_scroll_sentinel pages every feed. It paged only for a reader
# who scrolled to the bottom edge, announced "Laster mer…" on every page load
# (its loading text sat inside an aria-live region from the start), and when
# the list ran out it ended without a word.
class InfiniteScrollSentinelTest < ActionView::TestCase
  Page = Struct.new(:next, :page)

  def sentinel(pagy)
    render partial: "shared/infinite_scroll_sentinel",
           locals: { pagy:, list: "posts-feed", sentinel_id: "posts-sentinel" }
    Nokogiri::HTML5.fragment(rendered)
  end

  test "the next page is an ordinary link a keyboard, a crawler or a reader without JavaScript can follow" do
    link = sentinel(Page.new(2, 1)).at_css("#posts-sentinel a[rel=next]")

    assert_equal I18n.t("status.load_more"), link.text.strip
    assert_equal "infinite-scroll#follow", link["data-action"]
    assert_match(/\?page=2\z/, link["href"])
  end

  test "the next page keeps the search, the sort and every filter" do
    controller.request.env["QUERY_STRING"] = "q=sofa&category_id=3&page=2&host=example.com"

    href = sentinel(Page.new(3, 2)).at_css("a[rel=next]")["href"]

    assert href.start_with?("/") || href.start_with?("?"), "a host in the query string moved the link: #{href}"
    assert_equal({ "q" => "sofa", "category_id" => "3", "page" => "3", "host" => "example.com" },
                 Rack::Utils.parse_query(href.split("?").last))
  end

  test "the loading text is not on the page until a page is loading" do
    html = sentinel(Page.new(2, 1))

    status = html.at_css(".infinite_scroll_sentinel [role=status][data-infinite-scroll-target=status]")
    refute_nil status, "the sentinel has no status target for the loading text"
    assert_equal "", status.text.strip, "the status announces on page load"
    assert_nil html.at_css(".infinite_scroll_sentinel[aria-live]"),
               "the whole sentinel is a live region again, link and all"
    assert_equal I18n.t("status.loading_more"),
                 html.at_css(".infinite_scroll_sentinel")["data-infinite-scroll-loading-value"]
  end

  test "the last page of a paged list says it is the end" do
    html = sentinel(Page.new(nil, 3))

    assert_nil html.at_css(".infinite_scroll_sentinel")
    assert_equal I18n.t("status.end_of_list"), html.at_css("p.infinite-scroll-end")&.text&.strip
  end

  test "a list that fits on one page carries no end line" do
    assert_nil sentinel(Page.new(nil, 1)).at_css(".infinite-scroll-end")
  end
end
