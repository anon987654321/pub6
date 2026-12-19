# frozen_string_literal: true

require "test_helper"

class AmberEditorialSeedTest < ActiveSupport::TestCase
  test "seeds named creators with wardrobes, looks and threaded comments" do
    seeder = Amber::EditorialSeed.new(attach_media: false)
    seeder.seed!
    seeder.seed!

    emails = Amber::EditorialSeed::CREATORS.map { |row| row.fetch(:email) }
    assert_equal emails.size, User.where(email_address: emails).count, "a second seed must not duplicate creators"

    ingrid = User.find_by!(email_address: "ingrid.solberg@amber.local")
    assert_equal "Ingrid Solberg", ingrid.profile.display_name
    # The seed stores the enum's value ("public"); the reader answers the
    # enum's key (public_profile), so the assertion names the key.
    assert_equal "public_profile", ingrid.profile.visibility
    assert_operator ingrid.items.count, :>=, 4

    look = ingrid.outfits.find_by!(name: "Second-hand Saturday")
    assert_operator look.outfit_items.count, :>=, 3

    post = ingrid.posts.find_by!(outfit: look)
    assert_operator post.body.length, :>, 100
    assert_operator Comment.where(commentable: post).count, :>=, 2
    assert Comment.where(commentable: post).where.not(parent_id: nil).exists?,
           "editorial comments must carry a reply"
    assert Follow.where(follower: ingrid).exists?
  end
end
