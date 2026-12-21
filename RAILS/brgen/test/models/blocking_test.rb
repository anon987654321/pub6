# frozen_string_literal: true

require "test_helper"
class BlockingTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @me = User.create!(email_address: "me-#{SecureRandom.hex(4)}@brgen.no", password: "password12345", username: "me_#{SecureRandom.hex(3)}", city: @city)
    @them = User.create!(email_address: "them-#{SecureRandom.hex(4)}@brgen.no", password: "password12345", username: "them_#{SecureRandom.hex(3)}", city: @city)
  end
  teardown { ActsAsTenant.current_tenant = nil }

  test "blocking hides the blocked user's posts from the feed" do
    theirs = Post.create!(user: @them, title: "hi from them", content: "x")
    assert_includes Brgen::HomeFeed.scope(authenticated: true, user: @me).to_a, theirs
    @me.block!(@them)
    assert @me.blocking?(@them)
    assert_not_includes Brgen::HomeFeed.scope(authenticated: true, user: @me.reload).to_a, theirs
    @me.unblock!(@them)
    assert_includes Brgen::HomeFeed.scope(authenticated: true, user: @me.reload).to_a, theirs
  end

  test "cannot block yourself" do
    assert_nil @me.block!(@me)
    assert_not @me.blocking?(@me)
  end

  # Left standing, a follow across a block kept the blocked person following
  # and notified.
  test "blocking ends follows in both directions" do
    Follow.create!(follower: @me, followed: @them)
    Follow.create!(follower: @them, followed: @me)

    @me.block!(@them)

    refute Follow.exists?(follower: @me, followed: @them)
    refute Follow.exists?(follower: @them, followed: @me)
  end

  test "blocking and unblocking leave an append-only evidence trail" do
    block = nil
    assert_difference -> { Shared::AuditEvent.where(action: "user.block.created").count }, 1 do
      block = @me.block!(@them)
    end

    created = Shared::AuditEvent.where(action: "user.block.created").last
    assert_equal @me.id, created.actor_id
    assert_equal "User", created.target_type
    assert_equal @them.id, created.target_id
    assert_equal block.id, created.metadata["block_id"]
    assert_equal "#{@me.display_name} blocked an account", I18n.with_locale(:en) { created.summary }

    assert_no_difference -> { Shared::AuditEvent.where(action: "user.block.created").count } do
      assert_equal block, @me.block!(@them), "pressing block twice is not a second action"
    end

    assert_difference -> { Shared::AuditEvent.where(action: "user.block.lifted").count }, 1 do
      @me.unblock!(@them)
    end
    lifted = Shared::AuditEvent.where(action: "user.block.lifted").last
    assert_equal @me.id, lifted.actor_id
    assert_equal @them.id, lifted.target_id
    assert_equal block.id, lifted.metadata["block_id"], "the evidence must name the destroyed block"
    assert_equal "#{@me.display_name} opphevet en kontoblokkering", I18n.with_locale(:nb) { lifted.summary }

    assert_no_difference -> { Shared::AuditEvent.where(action: "user.block.lifted").count } do
      assert_nil @me.unblock!(@them), "lifting an absent block is not an action"
    end
  end
end
