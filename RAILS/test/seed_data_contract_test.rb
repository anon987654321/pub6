# frozen_string_literal: true

require "minitest/autorun"

# The curated demo seed is data, not code, and data fails quietly: a renamed
# handle, a reply_to pointing at nothing, a look naming an item its own
# wardrobe does not hold. The seeders would raise on the first of those at
# db:seed time and nobody would notice until a demo did. This contract loads
# the same files on a bare Ruby and checks the invariants the seeders rely on,
# so a broken row is red at push time instead of at the next demo.
class SeedDataContractTest < Minitest::Test
  RAILS_ROOT = File.expand_path("..", __dir__)
  BRGEN = File.join(RAILS_ROOT, "brgen/lib/brgen")
  AMBER = File.join(RAILS_ROOT, "amber/lib")
  WARDROBE = File.join(RAILS_ROOT, "amber/app/assets/images/wardrobe")

  # Mirrors Marketplace::Listing::CONDITIONS. A condition outside this list is
  # a validation error the seeder would raise halfway through the run.
  CONDITIONS = %w[new_with_tags new_without_tags very_good good satisfactory].freeze

  def self.seed_data
    @seed_data ||= begin
      $LOAD_PATH.unshift File.join(RAILS_ROOT, "__shared/lib")
      %w[bergen_demo_featured_posts bergen_demo_posts bergen_demo_vertical_listings
         bergen_demo_editorial_posts bergen_demo_data].each do |name|
        load File.join(BRGEN, "#{name}.rb")
      end
      load File.join(AMBER, "amber/editorial_seed.rb")
      true
    end
  end

  def setup
    self.class.seed_data
  end

  def test_editorial_posts_name_a_seeded_user_and_carry_a_real_thread
    handles = Brgen::BergenDemoData::USERS.map(&:last)
    posts = Brgen::BergenDemoData::EDITORIAL_POSTS

    refute_empty posts
    posts.each do |row|
      assert_includes handles, row[:user], "#{row[:title]} names an author the seed never creates"
      assert_operator row[:content].length, :>, 400, "#{row[:title]} is too short to be long-form"
      assert_operator Array(row[:comments]).size, :>=, 3, "#{row[:title]} has no conversation under it"

      Array(row[:comments]).each_with_index do |comment, index|
        body = comment.is_a?(Hash) ? comment[:body] : comment
        assert_kind_of String, body
        refute_empty body.strip
        next unless comment.is_a?(Hash)

        reply_to = comment[:reply_to]
        assert_operator reply_to, :>=, 0, "#{row[:title]} comment #{index} has a negative reply_to"
        assert_operator reply_to, :<, index,
                        "#{row[:title]} comment #{index} replies to a comment that does not precede it"
      end
    end
  end

  def test_listings_name_a_seeded_user_a_leaf_category_and_a_graded_condition
    handles = Brgen::BergenDemoData::USERS.map(&:last)

    refute_empty Brgen::BergenDemoData::LISTINGS
    Brgen::BergenDemoData::LISTINGS.each do |row|
      assert_includes handles, row[:user], "#{row[:title]} names a seller the seed never creates"
      assert_match(/\A[a-z]+(-[a-z]+)+\z/, row[:category].to_s, "#{row[:title]} needs a leaf category slug")
      assert_includes CONDITIONS, row[:condition] if row[:condition]
      assert_operator row[:description].to_s.length, :>, 80, "#{row[:title]} has placeholder copy"
      assert_kind_of Integer, row[:price_cents]
    end
  end

  def test_amber_looks_reference_their_own_items_and_ship_their_photograph
    seed = Amber::EditorialSeed

    seed::CREATORS.each do |creator|
      assert seed::ITEMS.key?(creator[:key]), "#{creator[:name]} has no wardrobe"
      assert seed::LOOKS.key?(creator[:key]), "#{creator[:name]} has no looks"
    end

    seed::ITEMS.each_value do |items|
      items.each do |item|
        assert_path_exists File.join(WARDROBE, "#{item[:image]}.webp"),
                           "#{item[:title]} names a photograph the app does not ship"
      end
    end

    seed::LOOKS.each do |key, looks|
      titles = seed::ITEMS.fetch(key).map { |item| item[:title] }
      looks.each do |look|
        look[:items].each do |title|
          assert_includes titles, title, "#{look[:name]} wears an item its wardrobe does not hold"
        end
        assert_operator look[:post].length, :<=, 500, "#{look[:name]} exceeds the post body limit"
        assert_operator look[:comments].size, :>=, 2, "#{look[:name]} has no conversation under it"
      end
    end
  end

  def test_the_editorial_layer_stays_out_of_the_test_seed
    seeder = File.read(File.join(BRGEN, "bergen_demo_seeder.rb"))

    assert_includes seeder, "editorial? ? EDITORIAL_POSTS : []",
                    "seed_posts must gate the long-form layer on editorial?"
    assert_match(/def editorial\?\n\s+!Rails\.env\.test\? \|\| ENV\["SEED_EDITORIAL"\] == "1"/, seeder,
                 "editorial? must stay off in test unless SEED_EDITORIAL=1")
  end
end
