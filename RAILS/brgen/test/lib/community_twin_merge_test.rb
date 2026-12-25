# frozen_string_literal: true

require "test_helper"

# The /posts/new picker offered "Food" and "Mat", "Music" and "Musikk" as
# separate entries because older seeders created English-slug communities that
# the localized naming then duplicated. The merge folds seed twins into their
# canonical sibling and must not touch a person's real community that happens
# to share the name.
class CommunityTwinMergeTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @admin = User.create!(email_address: "admin@#{@city.domain}", password: "password123",
                          username: "admin_#{@city.slug}", city: @city, seed_origin: "test_seed")
    @poster = User.create!(email_address: "poster-#{SecureRandom.hex(3)}@brgen.no",
                           password: "password123", username: "poster_#{SecureRandom.hex(3)}", city: @city)
  end
  teardown { ActsAsTenant.current_tenant = nil }

  def seed_community(slug:, name:, owner:, city: @city)
    Community.create!(slug: slug, name: name, user: owner, city: city,
                      description: "#{name} i #{@city.name}")
  end

  test "an English alias slug folds into the canonical sibling, content and all" do
    canonical = seed_community(slug: "mat", name: "Mat", owner: @admin)
    twin = seed_community(slug: "food", name: "Food", owner: @admin)
    post = Post.create!(user: @poster, community: twin, title: "T", content: "C")
    membership = CommunityMembership.create!(user: @poster, community: twin)
    ban = CommunityBan.create!(community: twin, user: @poster, banned_by: @admin, reason: "spam")
    page = CommunityWikiPage.create!(community: twin, slug: "about", updated_by: @admin, title: "About", body: "x")

    Brgen::CommunityTwinMerge.run!

    assert_not Community.exists?(twin.id)
    assert_equal canonical.id, post.reload.community_id
    assert_equal canonical.id, membership.reload.community_id
    assert_equal canonical.id, ban.reload.community_id
    assert_equal canonical.id, page.reload.community_id
    assert_equal 1, CommunityMembership.where(community_id: canonical).count
  end

  test "same-name seed twins collapse into the oldest record" do
    older = seed_community(slug: "mat", name: "Mat", owner: @admin)
    newer = seed_community(slug: "mat2", name: "Mat", owner: @admin)

    Brgen::CommunityTwinMerge.run!

    assert Community.exists?(older.id)
    assert_not Community.exists?(newer.id)
  end

  test "a twin whose last owner also owns the keeper folds without tripping the owner guard" do
    canonical = seed_community(slug: "mat", name: "Mat", owner: @admin)
    twin = seed_community(slug: "food", name: "Food", owner: @admin)
    CommunityMembership.create!(user: @admin, community: canonical, role: "owner")
    CommunityMembership.create!(user: @admin, community: twin, role: "owner")

    Brgen::CommunityTwinMerge.run!

    assert_not Community.exists?(twin.id)
    assert_equal 1, CommunityMembership.where(community_id: canonical.id, user_id: @admin.id).count
    assert_equal 1, canonical.reload.members_count
  end

  test "a person's community sharing the seeded name is left alone" do
    seeded = seed_community(slug: "mat", name: "Mat", owner: @admin)
    theirs = seed_community(slug: "mat-og-drikke", name: "Mat", owner: @poster)

    Brgen::CommunityTwinMerge.run!

    assert Community.exists?(seeded.id)
    assert Community.exists?(theirs.id)
  end

  test "a member who picks an admin-looking name is not seed provenance" do
    seed_community(slug: "mat", name: "Mat", owner: @admin)
    impostor = User.create!(email_address: "admin@impostor.example", password: "password123",
                            username: "admin_impostor", city: @city)
    theirs = seed_community(slug: "food", name: "Food", owner: impostor)

    Brgen::CommunityTwinMerge.run!

    assert Community.exists?(theirs.id),
      "an admin-shaped name without a seed stamp is a member's community, not a seed row"
  end

  test "a twin adopted by a member is not merged; provenance is the seed account" do
    seed_community(slug: "mat", name: "Mat", owner: @admin)
    adopted = seed_community(slug: "food", name: "Food", owner: @poster)

    Brgen::CommunityTwinMerge.run!

    assert Community.exists?(adopted.id)
  end

  test "cities stay separate: a twin in another city folds into its own canonical" do
    other = City.find_by!(domain: "cardff.uk")
    canonical = nil
    twin_id = nil
    post_id = nil
    ActsAsTenant.with_tenant(other) do
      other_admin = User.create!(email_address: "admin@#{other.domain}", password: "password123",
                                 username: "admin_#{other.slug}", city: other, seed_origin: "test_seed")
      canonical = seed_community(slug: "mat", name: "Mat", owner: other_admin, city: other)
      twin = seed_community(slug: "food", name: "Food", owner: other_admin, city: other)
      twin_id = twin.id
      post_id = Post.create!(user: other_admin, community: twin, title: "T", content: "C").id
    end

    Brgen::CommunityTwinMerge.run!

    # run! works without a tenant; the lookup must bypass the current city's
    # scope to see the other city's records at all.
    assert_not Community.unscoped.exists?(twin_id)
    assert_equal canonical.id, Post.unscoped.find(post_id).community_id
  end
end
