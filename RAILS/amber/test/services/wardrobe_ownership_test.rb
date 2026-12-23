# frozen_string_literal: true

require "test_helper"

# What has been sold or given away stays on record and out of every suggestion.
class WardrobeOwnershipTest < ActiveSupport::TestCase
  setup do
    @owner = User.strict_loading(false).create!(email_address: "ownership@example.com", password: "password")
    @owner.items.destroy_all
  end

  def garment(title, category, **attributes) = @owner.items.create!(title:, category:, **attributes)

  test "a sold coat leaves a gap for a coat" do
    coat = garment("Frakk", "Outerwear", color: "black")
    refute_includes gap_keys, "category:Outerwear"

    coat.update!(lifecycle_state: "sold")

    assert_includes gap_keys, "category:Outerwear"
    assert_includes gap_keys, "connector:weather_layer"
  end

  test "a capsule is built from garments still in rotation" do
    kept = garment("Skjorte", "Tops", spark_joy: true)
    garment("Solgt", "Tops", spark_joy: true, lifecycle_state: "sold", times_worn: 40)
    garment("I esken", "Shoes", spark_joy: true, lifecycle_state: "declutter_box")

    assert_equal [ kept ], CapsuleBuilder.new(@owner).build
  end

  test "wearing a look does not bring back a garment that was sold" do
    shirt = garment("Skjorte", "Tops")
    sold = garment("Solgt", "Bottoms")
    outfit = @owner.outfits.create!(name: "Hverdag")
    [ shirt, sold ].each { |item| outfit.outfit_items.create!(item:) }
    sold.update!(lifecycle_state: "sold")

    Outfit.includes(:items).find(outfit.id).wear!

    assert_equal 1, shirt.reload.times_worn.to_i
    assert_equal [ "sold", 0 ], [ sold.reload.lifecycle_state, sold.times_worn.to_i ]
  end

  private

  def gap_keys = WardrobeGap.new(@owner).gaps.map { |gap| gap[:key] }
end
