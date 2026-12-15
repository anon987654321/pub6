# frozen_string_literal: true

# WebRTC signaling for a paired stranger video chat. Rails carries only the
# dance - offer, answer, ICE candidates - between the two browsers of one
# encounter; the video itself flows peer-to-peer, and coturn relays the
# pairs that cannot connect directly. One room per pair, torn down the
# moment either peer unsubscribes: a stranger chat has no afterlife.
#
# The pairing itself is Encounter's job (waiting → matched); a subscription
# to this channel demands a live pairing and an age-verified account. The
# room is settled then, once, so a call is not cut off when the pairing ages.
class RandomVideoChannel < ApplicationCable::Channel
  def subscribed
    encounter = Encounter.live_pairing(current_user) if current_user&.adult_confirmed?
    return reject unless encounter

    @room = encounter.room
    stream_from @room
    tell(event: "peer_joined", user_id: current_user.id)
  end

  def unsubscribed
    tell(event: "peer_left", user_id: current_user.id) if @room
  end

  # Relay one signalling message to the other peer. The server never reads
  # the SDP or the candidate; it addresses them.
  def relay(data)
    tell(sender: current_user.id, **data.slice("type", "payload")) if @room
  end

  private

  def tell(message) = ActionCable.server.broadcast(@room, message)
end
