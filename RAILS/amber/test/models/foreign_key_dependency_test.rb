# frozen_string_literal: true

require "test_helper"
require "shared/foreign_key_examples"

# Choosing between destroy and nullify is a statement about what a record means
# once its parent is gone. The cases below are the ones a reader can reach.
class ForeignKeyDependencyTest < ActiveSupport::TestCase
  setup do
    @user = User.strict_loading(false).create!(email_address: "fk@amber.test", password: "password123")
    @outfit = Outfit.create!(user: @user, name: "Rain day")
    @item = Item.create!(user: @user, title: "Wool coat", category: "Outerwear")
  end

  test "an outfit that has been worn can be deleted" do
    WearLog.create!(user: @user, item: @item, outfit: @outfit, worn_on: Date.current)

    assert_nothing_raised { @outfit.destroy! }
  end

  # A wear happened. Deleting the outfit deletes the grouping, not the history —
  # the garment's times_worn already counts it.
  test "deleting an outfit keeps the wear history and releases it" do
    log = WearLog.create!(user: @user, item: @item, outfit: @outfit, worn_on: Date.current)

    assert_no_difference "WearLog.count" do
      @outfit.destroy!
    end
    assert_nil log.reload.outfit_id, "the wear log still points at an outfit that is gone"
  end

  test "an outfit that has been planned can be deleted" do
    PlannedOutfit.create!(user: @user, outfit: @outfit, planned_date: Date.current)

    assert_difference "PlannedOutfit.count", -1 do
      assert_nothing_raised { @outfit.destroy! }
    end
  end

  test "a garment on a packing list can be deleted" do
    list = PackingList.create!(user: @user, name: "Oslo", starts_on: Date.current, ends_on: Date.current)
    PackingListItem.create!(packing_list: list, item: @item)

    assert_difference "PackingListItem.count", -1 do
      assert_nothing_raised { @item.destroy! }
    end
    assert PackingList.exists?(list.id), "losing a garment deleted the whole trip"
  end

  test "a garment leaves the showcase, its care record and its suggestions with it" do
    WardrobeItem.create!(user: @user, item: @item, condition: "good")
    profile = CreatorProfile.create!(user: @user, display_name: "Vera", handle: "vera-#{SecureRandom.hex(3)}")
    CreatorWardrobeItem.create!(creator_profile: profile, item: @item)
    Recommendation.create!(user: @user, item: @item, kind: "repair", reason: "Loose button")
    post = Post.create!(user: @user, item: @item, body: "My coat")

    Item.find(@item.id).destroy!

    assert_equal [ 0, 0, 0 ], [ WardrobeItem, CreatorWardrobeItem, Recommendation ].map(&:count)
    assert_nil post.reload.item_id, "what somebody wrote outlives the garment"
  end

  test "an outfit leaves its posts and challenges behind and takes its suggestions" do
    Recommendation.create!(user: @user, outfit: @outfit, kind: "outfit", reason: "Rain")
    challenge = DeclutterChallenge.create!(user: @user, item: @item, outfit: @outfit)
    post = Post.create!(user: @user, outfit: @outfit, body: "Rain day")

    Outfit.find(@outfit.id).destroy!

    assert_equal 0, Recommendation.count
    assert_nil challenge.reload.outfit_id
    assert_nil post.reload.outfit_id
  end

  # An entry here is a statement that someone looked and left it.
  KNOWN_GAPS = [
    # Framework-owned: Blob#purge removes these itself.
    "ActiveStorage::Blob <- active_storage_attachments.blob_id",
    "ActiveStorage::Blob <- active_storage_variant_records.blob_id",
    # The ledger is append-only and user_id is NOT NULL, so neither destroy nor
    # nullify can be the answer.
    "User <- commerce_ledger_entries.actor_id",
    "User <- commerce_ledger_entries.user_id",
  ].freeze

  include Shared::ForeignKeyExamples
end
