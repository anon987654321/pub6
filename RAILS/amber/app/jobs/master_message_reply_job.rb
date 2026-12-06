# frozen_string_literal: true

class MasterMessageReplyJob < ApplicationJob
  queue_as :default

  HISTORY_LIMIT = 24

  def perform(message_id)
    message = Message.includes(:sender, :recipient).find_by(id: message_id)
    return unless message&.master_message?

    reply = Shared::MasterMessenger.new.reply(
      messages: conversation(message), sender: message.sender, message:,
      session_key: session_key(message), channel: "amber-messenger"
    )
    return if reply.blank?

    message.recipient.sent_messages.create!(recipient: message.sender, body: reply.first(2_000))
  end

  private

  # Both directions of the pair, oldest first: the master answers the thread,
  # not only the message that woke it.
  def conversation(message)
    participant_ids = [ message.sender_id, message.recipient_id ]
    Message.where(sender_id: participant_ids, recipient_id: participant_ids)
           .includes(:sender).order(:created_at).last(HISTORY_LIMIT)
  end

  # The sorted pair is the conversation's identity, so both sides share a key.
  def session_key(message)
    "amber:#{[ message.sender_id, message.recipient_id ].sort.join("-")}"
  end
end
