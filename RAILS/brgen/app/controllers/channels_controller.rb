# frozen_string_literal: true

# Public IRC-style rooms. A channel is a group Conversation resolved by slug
# (see Conversation::CHANNELS); posting reuses MessagesController. Guests and
# signed-in users both write — humans show as anonymous handles, bots as personas.
class ChannelsController < ApplicationController
  # A channel is a room in the same window as a DM, so it needs the same rail.
  # Signed-out readers get the channel list without an inbox, which is what they
  # have.
  before_action :load_rail, only: :show

  def index
    @city = Current.city_record
    rooms = Conversation.channels.where(city_id: @city&.id).to_a
    @channels = rooms.index_by(&:slug)
    # Two queries for the whole list rather than two per room.
    @message_counts = Conversation.message_counts_for(rooms)
    @active_counts = Conversation.active_counts_for(rooms)
  end

  def show
    @conversation = find_channel
    return redirect_to(channels_path, alert: t("flash.no_such_channel")) unless @conversation

    join_channel
    @messages = recent_messages
    @message = Message.new
  end

  private

  # A geo room is never created from a URL-guessed slug: NearbyController#room
  # creates it from the visitor's own stored location.
  def find_channel
    return Conversation.find_by(slug: params[:slug], city_id: nil) if Conversation.geo_room_slug?(params[:slug])

    Conversation.find_or_create_channel(params[:slug], city: Current.city_record)
  end

  # A GET that writes. ensure_guest_user! persists a soft guest that is still
  # unsaved on a first visit; a no-op for everyone else.
  def join_channel
    return unless Current.user

    me = ensure_guest_user!
    @conversation.join!(me)
    @conversation.mark_read_for!(me)
  end

  # The reads messages/_message makes: sender, receipts, link preview, reactions,
  # parent sender, the conversation and the attachment.
  def recent_messages
    ActsAsTenant.without_tenant do
      @conversation.messages.visible.unexpired
                   .includes(:sender, :message_receipts, :link_preview, :reactions, :conversation,
                             parent: :sender).with_attached_attachment
                   .order(:created_at).last(100).to_a
    end
  end

  def load_rail
    reader = Current.user
    return unless reader

    @rail_conversations = Conversation.for_user(reader)
                                      .where(slug: nil)
                                      .includes(:participants)
                                      .order(Conversation::INBOX_ORDER)
                                      .limit(30)
    ids = @rail_conversations.map(&:id)
    @rail_last_messages = Conversation.last_messages_for(ids)
    @rail_pinned, @rail_muted = ConversationParticipant.flag_sets_for(reader, ids)
    @rail_unread = Conversation.unread_counts_for(reader)
  end
end
