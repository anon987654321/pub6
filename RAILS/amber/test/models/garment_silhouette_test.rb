# frozen_string_literal: true

require "test_helper"

# A garment's shape decides where the mannequin wears it.
class GarmentSilhouetteTest < ActiveSupport::TestCase
  test "the shape comes from what the title says the garment is" do
    assert_equal :coat, Amber::GarmentSilhouette.shape_for(title: "Camel wool wrap coat", category: "Outerwear")
    assert_equal :blazer, Amber::GarmentSilhouette.shape_for(title: "Navy oversized blazer", category: "Outerwear")
    assert_equal :boots, Amber::GarmentSilhouette.shape_for(title: "Black pointed-toe ankle boots", category: "Shoes")
    assert_equal :trainers, Amber::GarmentSilhouette.shape_for(title: "White leather trainers", category: "Shoes")
  end

  # Category alone cannot tell trousers from a skirt, and "Bottoms" holds both.
  test "category is the fallback, not the answer" do
    assert_equal :skirt, Amber::GarmentSilhouette.shape_for(title: "Sage pleated midi skirt", category: "Bottoms")
    assert_equal :jeans, Amber::GarmentSilhouette.shape_for(title: "Indigo straight-leg jeans", category: "Bottoms")
    assert_equal :trousers, Amber::GarmentSilhouette.shape_for(title: "Something unnameable", category: "Bottoms")
  end

  test "a scarf is worn at the neck" do
    assert_equal :scarf, Amber::GarmentSilhouette.shape_for(title: "Silk square scarf", category: "Accessories")
  end
end
