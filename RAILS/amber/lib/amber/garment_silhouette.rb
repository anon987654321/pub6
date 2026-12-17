# frozen_string_literal: true

module Amber
  # What shape a garment is, read from its title and then its category. HomeLooks
  # dresses the mannequin by it.
  module GarmentSilhouette
    # Shape per garment, chosen by what the title says it is. Category alone is
    # too coarse — "Bottoms" is trousers, jeans, a skirt and shorts, and they do
    # not share an outline.
    SHAPE_BY_KEYWORD = {
      "slip dress" => :dress, "shirtdress" => :shirtdress, "dress" => :dress,
      "wrap coat" => :coat, "coat" => :coat, "blazer" => :blazer,
      "cashmere" => :sweater, "crew neck" => :sweater, "blouse" => :blouse,
      "tee" => :tee, "trousers" => :trousers, "jeans" => :jeans,
      "shorts" => :shorts, "skirt" => :skirt, "boots" => :boots,
      "trainers" => :trainers, "crossbody" => :bag, "earrings" => :earrings,
      "scarf" => :scarf, "beanie" => :beanie, "sunglasses" => :sunglasses
    }.freeze

    SHAPE_BY_CATEGORY = {
      "Dresses" => :dress, "Outerwear" => :coat, "Tops" => :sweater,
      "Bottoms" => :trousers, "Shoes" => :boots, "Accessories" => :bag
    }.freeze

    module_function

    def shape_for(title:, category: nil)
      key = title.to_s.downcase
      SHAPE_BY_KEYWORD.each { |word, shape| return shape if key.include?(word) }
      SHAPE_BY_CATEGORY.fetch(category.to_s, :sweater)
    end
  end
end
