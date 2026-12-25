# frozen_string_literal: true

require "test_helper"

class AffiliateLinkTest < ActiveSupport::TestCase
  test "url accepts absolute http(s) destinations" do
    link = AffiliateLink.new(item: Item.new, merchant: "Example", url: "https://example.com/product")

    assert_predicate link, :valid?
  end

  test "url rejects script and data schemes before they reach an href" do
    link = AffiliateLink.new(item: Item.new, merchant: "Example", url: "javascript:alert(1)")

    assert_not_predicate link, :valid?
    assert_match(/http\(s\)/, link.errors[:url].join)

    data = AffiliateLink.new(item: Item.new, merchant: "Example", url: "data:text/html,hi")

    assert_not_predicate data, :valid?
  end

  # make_regexp is unanchored: a script URL that merely contains an http(s) URL
  # later in the string used to pass and render as the link's href.
  test "url rejects a script scheme that hides an http url behind it" do
    [ "javascript:alert(1)//http://example.com", "data:text/html,x http://example.com", " http://example.com", "http://example.com\njavascript:x" ].each do |url|
      link = AffiliateLink.new(item: Item.new, merchant: "Example", url: url)

      assert_not_predicate link, :valid?, "#{url.inspect} was accepted"
    end
  end

  test "url rejects bare relative values" do
    link = AffiliateLink.new(item: Item.new, merchant: "Example", url: "not-a-url")

    assert_not_predicate link, :valid?
  end
end
