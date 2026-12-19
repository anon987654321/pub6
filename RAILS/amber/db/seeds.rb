# frozen_string_literal: true

# Production: credible demo capsule only. Dev/test: Faker flood for local work.

if defined?(Shared::AffiliateProduct) && Shared::AffiliateProduct.table_exists? && !Shared::Tradedoubler.configured?
  placed = Shared::AffiliatePlaceholders.seed!
  puts "Affiliate: #{placed} placeholder product(s) (TRADEDOUBLER_TOKEN unset - flagged placeholder: true)"
end

if Rails.env.production?
  Amber::AmberDemoSeeder.new.seed!
  puts "ok demo items=#{Amber::DemoWardrobe.items.count} outfits=#{Amber::DemoWardrobe.outfits.count}"
  exit 0
end

require "faker"
require "shared/seed_forge"

Shared::SeedForge.boot!

puts "Seeding Amber with female fashion fictive data..."

seed_job_adapter = ActiveJob::Base.queue_adapter
ActiveJob::Base.queue_adapter = :inline

was_strict = ApplicationRecord.strict_loading_by_default
ApplicationRecord.strict_loading_by_default = false

scale = (ENV['SEED_SCALE'] || (Rails.env.production? ? 1 : 5)).to_i.clamp(1, 50)

if Rails.env.development? || Rails.env.test?
  User.destroy_all
  Item.destroy_all
  Outfit.destroy_all
  Post.destroy_all
end

num_users = (20 * scale).clamp(5, 500)
users = num_users.times.map do
  User.strict_loading(false).create!(
    email_address: Amber::FashionFaker.user_email,
    password: (password = Shared::SeedForge.account_password),
    password_confirmation: password
  ).tap do |user|
    profile = user.profile || user.create_profile!
    profile.update!(display_name: Amber::FashionFaker.user_display_name) if profile.display_name.blank?
  end
end

puts "Created #{users.size} users"

items = users.flat_map do |user|
  (8 * scale).clamp(2, 20).times.map do
    attrs = Amber::FashionFaker.item_attributes
    Item.create!(attrs.merge(user: user))
  end
end

puts "Created #{items.size} wardrobe items"

outfits = users.flat_map do |user|
  (3 * scale).clamp(1, 10).times.map do
    outfit_items = user.items.sample(rand(3..5))
    outfit = Outfit.create!(
      user: user,
      name: Amber::FashionFaker.outfit_name,
      description: Amber::FashionFaker.outfit_description,
      occasion: Item::OCCASIONS.sample,
      season: Item::SEASONS.sample
    )
    outfit_items.each { |item| outfit.outfit_items.create!(item: item) }
    outfit
  end
end

puts "Created #{outfits.size} outfits"

posts = users.flat_map do |user|
  (5 * scale).clamp(1, 20).times.map do
    Post.create!(
      user: user,
      body: Amber::FashionFaker.post_body,
      outfit: user.outfits.sample,
      item: user.items.sample,
      likes_count: Amber::FashionFaker.likes_count
    )
  end
end

puts "Created #{posts.size} posts"

posts.sample(30 * scale).each do |post|
  liker = users.sample
  post.reactions.create!(user: liker, kind: %w[like love].sample) if post.respond_to?(:reactions)
end

# Named creators with a real wardrobe, real looks and threads under them. The
# flood above is volume; this is what a demo actually opens. Development only,
# for the same reason as the demo wardrobe below: bin/ci seeds the test
# database, and these rows would join every counting test.
if Rails.env.development? || ENV["SEED_EDITORIAL"] == "1"
  Amber::EditorialSeed.new.seed!
  looks = Amber::EditorialSeed::LOOKS.values.sum(&:size)
  puts "Editorial: #{Amber::EditorialSeed::CREATORS.size} creators, #{looks} looks with comments"
end

puts "Seeded Amber fictive data successfully."
puts "Users: #{User.count}, Items: #{Item.count}, Outfits: #{Outfit.count}, Posts: #{Post.count}"

# The /demo route ships in every environment and only worked in one. The
# production branch above runs AmberDemoSeeder and exits, so nothing outside
# production ever made DemoWardrobe.available? true — and DemoWardrobeController
# redirects to the root when it is false. A locally booted amber therefore
# answered 302 at /demo, which is what function_layout_test measures and what it
# has been reporting.
#
# After the Faker flood, because that block opens with User.destroy_all. The
# seeder is idempotent — find_or_create_by! on the demo address, then
# find_or_initialize_by per item — so reseeding does not duplicate it.
#
# Development only. bin/ci seeds the test database as its last step, and an
# extra user there is a row every counting test would then have to know about.
# The suite's own demo tests seed what they need themselves.
if Rails.env.development?
  Amber::AmberDemoSeeder.new.seed!
  puts "Demo wardrobe: items=#{Amber::DemoWardrobe.items.count}, outfits=#{Amber::DemoWardrobe.outfits.count}"
end

ApplicationRecord.strict_loading_by_default = was_strict
ActiveJob::Base.queue_adapter = seed_job_adapter
