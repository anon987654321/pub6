# frozen_string_literal: true

require "minitest/autorun"

# The carousel is stimulus-carousel over Swiper in cssMode (operator,
# 2026-12-08). Swiper needs [data-controller=carousel] > .swiper-wrapper (the
# scroller) > .swiper-slide; the scroll-snap shim it replaced took the scroller
# itself and its options. A view still in the old shape would load Swiper with
# no wrapper and throw.
class CarouselMarkupContractTest < Minitest::Test
  def self.test(name, &block) = define_method("test_#{name.gsub(/\W+/, "_")}", &block)

  ROOT = File.expand_path("..", __dir__)

  def views
    Dir.glob(File.join(ROOT, "**/app/views/**/*.erb")).reject { |path| path.delete_prefix(ROOT).include?("/tmp/") }
  end

  # The carousel controller as a whole token: wardrobe-carousel is another one.
  CAROUSEL = /data-controller="(?:[^"]*\s)?carousel(?:\s[^"]*)?"|controller: \("carousel"/

  def carousels(source)
    source.to_enum(:scan, CAROUSEL).map { Regexp.last_match.end(0) }
  end

  test "every carousel wraps a swiper-wrapper scroller" do
    found = 0
    views.each do |path|
      source = File.read(path).gsub(/<%#.*?%>/m, "")
      carousels(source).each do |offset|
        found += 1
        following = source[offset, 600]
        assert_match(/\bswiper-wrapper\b/, following, "#{path.delete_prefix("#{ROOT}/")}: carousel without a .swiper-wrapper child")
      end
    end
    assert_operator found, :>=, 8, "the carousels went missing from the views"
  end

  test "no view passes the retired scroll-snap shim's options" do
    offenders = views.select { |path| File.read(path).match?(/preserveSizing|scrollSnapType|slideSelector|manageStyles/) }
    assert_empty offenders.map { _1.delete_prefix("#{ROOT}/") }
  end
end
