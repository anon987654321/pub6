# frozen_string_literal: true

require "test_helper"

# The rules match English words and the owners write Norwegian.
class GarmentWordsTest < ActiveSupport::TestCase
  setup do
    @owner = User.create!(email_address: "ord-#{SecureRandom.hex(4)}@example.no", password: "password123")
  end

  test "a Norwegian material is the material the rules know" do
    { "ull" => "cold", "Merinoull" => "cold", "lin" => "warm", "bomull" => "mild", "semsket skinn" => "dry" }.each do |written, fit|
      assert_equal fit, GarmentTaxonomy.weather_fit(Item.new(material: written)), written
    end
  end

  test "words that only contain another are left alone" do
    assert_equal "gull gold", GarmentWords.english("Gull")
    assert_equal "bomull cotton", GarmentWords.english("bomull")
    assert_equal "full lining", GarmentWords.english("full lining")
  end

  test "a wool coat in Norwegian gets its care and its swatch" do
    item("Frakk", "Outerwear", material: "ull", color: "marineblå")

    assert_includes ClosetOrganization.new(@owner).tips.map(&:id), :material_wool
    assert_equal "#3c4858", ApplicationController.helpers.wardrobe_color_swatch("marineblå")
  end

  test "an occasion is found whichever language it is tagged in" do
    item("Dressjakke", "Outerwear", occasion_tags: "jobb, fest")
    item("Tights", "Bottoms", occasion_tags: "gym")

    assert_equal [ "Dressjakke" ], @owner.items.by_occasion("work").pluck(:title)
    assert_equal [ "Dressjakke" ], @owner.items.by_occasion("Jobb").pluck(:title)
    assert_equal [ "Tights" ], @owner.items.by_occasion("trening").pluck(:title)
  end

  test "undescribed garments are not duplicates of one another" do
    3.times { |n| item("Topp #{n}", "Tops") }
    assert_empty DuplicateDetector.new(@owner).groups

    2.times { |n| item("Hvit t-skjorte #{n}", "Tops", color: "hvit") }
    assert_equal 1, DuplicateDetector.new(@owner).groups.size
  end

  test "the dashboard scores a wardrobe without reading it once per garment" do
    4.times { |n| item("Skjorte #{n}", "Tops", color: "hvit") }
    few = queries { DeclutterDashboard.new(@owner).summary }
    12.times { |n| item("Bukse #{n}", "Bottoms", color: "sort") }

    assert_equal few, queries { DeclutterDashboard.new(@owner).summary }
  end

  test "cold weather adds a layer however it is written" do
    item("Topp", "Tops")
    item("Jakke", "Outerwear")

    [ "Regn, 12°C", "Klart, 3°C", "cold" ].each do |weather|
      titles = titles_for(weather)
      assert_includes titles, "Jakke", weather
    end
    assert_not_includes titles_for("Klart, 18°C"), "Jakke"
  end

  test "advice is in the reader's language" do
    garment = item("Genser", "Tops", color: "rød")
    answers = lambda do
      ai = WardrobeAi.new(@owner, client: nil)
      [ ai.analyze_joy(garment)["reason"], ai.natural_language_search("rød")["explanation"],
        ai.mood_board_match("rød")["description"], DeclutterActionRouter.new(garment).action[:copy],
        Weather.label({ description: "Partly cloudy" }), *ai.capsule_optimizer["items"].pluck("reason") ]
    end

    nb = I18n.with_locale(:nb) { answers.call }
    en = I18n.with_locale(:en) { answers.call }
    nb.zip(en).each { |norwegian, english| assert_not_equal norwegian, english }
    assert_no_match(/translation missing/i, (nb + en).join(" "))
  end

  private

  def titles_for(weather)
    outfit = OutfitGeneration.new(@owner).generate!(weather:)
    Item.where(id: OutfitItem.where(outfit:).select(:item_id)).pluck(:title)
  end

  def item(title, category, **attributes)
    Item.create!(user: @owner, title:, category:, **attributes)
  end

  def queries
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
    count
  end
end
