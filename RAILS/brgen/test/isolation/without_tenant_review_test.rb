# frozen_string_literal: true

require "test_helper"

# D1 review items from MASTER/COUNCIL_LOGS/d1_without_tenant_audit_20261220.md.
# These tests do not close concurrent load isolation; they pin the three
# medium-risk without_tenant sites so a regression fails loudly.
class WithoutTenantReviewTest < ActiveSupport::TestCase
  setup do
    Rails.cache.clear
    Brgen::CitySeed.sync! if City.table_exists?
    @bergen = City.find_by!(domain: "brgen.no")
    @oshlo = City.find_by(domain: "oshlo.no") || City.create!(
      name: "Oshlo", slug: "oshlo", domain: "oshlo.no"
    )
  end

  teardown do
    ActsAsTenant.current_tenant = nil
    Rails.cache.clear
  end

  # --- #1 / #2: message preload under cleared tenant must not leak cities ---

  test "for_thread_render under without_tenant only returns messages for that conversation" do
    skip "second city unavailable" unless @oshlo

    bergen_room = ActsAsTenant.with_tenant(@bergen) do
      Conversation.find_or_create_channel("brgen", city: @bergen)
    end
    oshlo_room = ActsAsTenant.with_tenant(@oshlo) do
      Conversation.find_or_create_channel("brgen", city: @oshlo)
    end

    bergen_human = ActsAsTenant.with_tenant(@bergen) do
      User.create!(email_address: "iso-b-#{SecureRandom.hex(3)}@brgen.no", password: "password123", city: @bergen)
    end
    oshlo_human = ActsAsTenant.with_tenant(@oshlo) do
      User.create!(email_address: "iso-o-#{SecureRandom.hex(3)}@oshlo.no", password: "password123", city: @oshlo)
    end

    bergen_line = ActsAsTenant.with_tenant(@bergen) do
      bergen_room.messages.create!(sender: bergen_human, message_type: "text", content: "bergen-only-line-#{SecureRandom.hex(2)}")
    end
    oshlo_line = ActsAsTenant.with_tenant(@oshlo) do
      oshlo_room.messages.create!(sender: oshlo_human, message_type: "text", content: "oshlo-only-line-#{SecureRandom.hex(2)}")
    end

    # Reproduce channels_controller / nearby_controller: tenant cleared, then
    # conversation.messages.for_thread_render.
    ActsAsTenant.current_tenant = @bergen
    loaded = ActsAsTenant.without_tenant do
      bergen_room.messages.for_thread_render.order(:created_at).to_a
    end

    ids = loaded.map(&:id)
    assert_includes ids, bergen_line.id
    refute_includes ids, oshlo_line.id, "cleared tenant must not surface another city's channel messages via association"
    assert loaded.all? { |m| m.conversation_id == bergen_room.id }
  end

  test "for_thread_render under without_tenant with wrong ambient tenant stays on conversation" do
    skip "second city unavailable" unless @oshlo

    bergen_room = ActsAsTenant.with_tenant(@bergen) do
      Conversation.find_or_create_channel("brgen", city: @bergen)
    end
    oshlo_room = ActsAsTenant.with_tenant(@oshlo) do
      Conversation.find_or_create_channel("brgen", city: @oshlo)
    end

    oshlo_human = ActsAsTenant.with_tenant(@oshlo) do
      User.create!(email_address: "iso-o2-#{SecureRandom.hex(3)}@oshlo.no", password: "password123", city: @oshlo)
    end
    oshlo_line = ActsAsTenant.with_tenant(@oshlo) do
      oshlo_room.messages.create!(sender: oshlo_human, message_type: "text", content: "oshlo-channel-line")
    end

    ActsAsTenant.current_tenant = @bergen
    loaded = ActsAsTenant.without_tenant do
      oshlo_room.messages.for_thread_render.to_a
    end

    assert_includes loaded.map(&:id), oshlo_line.id
    assert loaded.all? { |m| m.conversation_id == oshlo_room.id }
    refute loaded.any? { |m| m.conversation_id == bergen_room.id }
  end

  # --- #5: bot reply_to write path under without_tenant ---

  test "channel bot reply_to creates message only on the given channel" do
    channel = ActsAsTenant.with_tenant(@bergen) do
      Conversation.find_or_create_channel("brgen", city: @bergen)
    end
    human = ActsAsTenant.with_tenant(@bergen) do
      User.create!(email_address: "bot-iso-#{SecureRandom.hex(3)}@brgen.no", password: "password123", city: @bergen)
    end
    channel.join!(human)
    bots = Array(Conversation::CHANNELS.dig("brgen", :bots)).presence || %w[host echo]
    ChannelBot.seat_bots(channel, bots)

    other = ActsAsTenant.with_tenant(@bergen) do
      Conversation.find_or_create_channel("dating", city: @bergen)
    end

    question = channel.messages.create!(sender: human, message_type: "text", content: "anyone know a good cafe?")
    before_other = other.messages.count

    ActsAsTenant.current_tenant = @bergen
    assert_difference -> { channel.messages.count }, 1 do
      ChannelBot.reply_to(question)
    end

    assert_equal before_other, other.messages.count, "bot reply must not write into a different channel"
    reply = channel.messages.order(:id).last
    assert reply.sender.bot?, "reply must come from a bot"
    assert_equal channel.id, reply.conversation_id
  end

  test "channel bot reply_to is a no-op for bot-authored lines" do
    channel = ActsAsTenant.with_tenant(@bergen) do
      Conversation.find_or_create_channel("brgen", city: @bergen)
    end
    ChannelBot.seat_bots(channel, %w[host echo])
    bot = ActsAsTenant.without_tenant { channel.participants.where(bot: true).first }
    skip "no bot seated" unless bot

    line = channel.messages.create!(sender: bot, message_type: "text", content: "already a bot")
    assert_no_difference -> { channel.messages.count } do
      ChannelBot.reply_to(line)
    end
  end

  # --- #12: community_twin_merge must not be request-facing ---

  test "community_twin_merge is not referenced from controllers" do
    roots = [ Rails.root.join("app/controllers"), Rails.root.join("engines") ]
    hits = []
    roots.each do |root|
      next unless root.exist?
      Dir[root.join("**/*controller*.rb")].each do |path|
        text = File.read(path)
        hits << path if text.match?(/CommunityTwinMerge|community_twin_merge/)
      end
    end
    assert_empty hits, "community_twin_merge must not be invoked from controllers: #{hits.join(', ')}"
  end
end
