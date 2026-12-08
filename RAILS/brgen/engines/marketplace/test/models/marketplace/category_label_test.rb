# frozen_string_literal: true

require "test_helper"

class Marketplace::CategoryLabelTest < ActiveSupport::TestCase
  test "a seeded category reads in the reader's language and keeps its stored name otherwise" do
    seeded = Marketplace::Category.new(name: "Furniture", slug: "furniture-chairs")
    custom = Marketplace::Category.new(name: "Antikk", slug: "antikk")

    I18n.with_locale(:nb) { assert_equal "Stoler", seeded.label }
    I18n.with_locale(:en) { assert_equal "Chairs", seeded.label }
    I18n.with_locale(:nb) { assert_equal "Antikk", custom.label }
  end
end
