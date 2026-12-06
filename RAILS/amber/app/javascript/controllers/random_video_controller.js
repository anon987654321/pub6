import { Controller } from "@hotwired/stimulus"
import { createConsumer } from "@rails/actioncable"

// The stranger video room's peer wiring. The server signals only: this
// controller carries the WebRTC dance between the two browsers through the
// RandomVideoChannel, mints the media with the browser's own RTCPeerConnection
// and asks the server for TURN credentials so pairs behind hostile NATs still
// meet. Neither the SDP nor the candidate ever carries meaning to the server.
export default class extends Controller {
  static targets = ["status", "local", "remote"]
  static values = { turnUrl: String, channel: String }

  connect() {
    this.cable = createConsumer()
    this.subscription = this.cable.subscriptions.create(
      { channel: this.channelValue },
      {
        connected: () => this.start(),
        received: (message) => this.receive(message),
        disconnected: () => this.say("peer_left"),
      },
    )
  }

  disconnect() {
    this.stop()
    this.cable?.disconnect()
  }

  leave() {
    this.stop()
  }

  async start() {
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ video: true, audio: true })
      this.localTarget.srcObject = stream
      this.peer = new RTCPeerConnection({ iceServers: await this.iceServers() })
      stream.getTracks().forEach((track) => this.peer.addTrack(track, stream))
      this.peer.ontrack = (event) => { this.remoteTarget.srcObject = event.streams[0] }
      this.peer.onicecandidate = (event) => {
        if (event.candidate) this.subscription.perform("relay", { type: "ice", payload: event.candidate })
      }
      this.peer.onconnectionstatechange = () => this.say(this.peer.connectionState)
      const offer = await this.peer.createOffer()
      await this.peer.setLocalDescription(offer)
      this.subscription.perform("relay", { type: "offer", payload: offer })
    } catch {
      this.say("denied")
    }
  }

  async receive(message) {
    if (message.event === "peer_left") return this.say("peer_left")
    if (!this.peer || message.sender === undefined) return

    // Only the message the current signalling state expects: the channel
    // echoes our own relay back, and applying our own offer or answer throws.
    const { type, payload } = message
    if (type === "offer" && this.peer.signalingState === "stable") {
      await this.peer.setRemoteDescription(payload)
      const answer = await this.peer.createAnswer()
      await this.peer.setLocalDescription(answer)
      this.subscription.perform("relay", { type: "answer", payload: answer })
    } else if (type === "answer" && this.peer.signalingState === "have-local-offer") {
      await this.peer.setRemoteDescription(payload)
    } else if (type === "ice") {
      await this.peer.addIceCandidate(payload)
    }
  }

  // The server's TURN REST answer needs no refresh inside one session: the
  // credential's hour outlives the stranger chat that asks for it. A lookup
  // that hangs would strand the room, so it gives up after five seconds and
  // the pair connects on its host candidates alone.
  async iceServers() {
    const cancel = new AbortController()
    const timeout = window.setTimeout(() => cancel.abort(), 5_000)
    try {
      const reply = await fetch(this.turnUrlValue, { signal: cancel.signal })
      const { urls, username, credential } = await reply.json()
      return urls?.length ? [{ urls, username, credential }] : []
    } catch {
      return []
    } finally {
      window.clearTimeout(timeout)
    }
  }

  stop() {
    this.peer?.close()
    this.peer = null
    this.localTarget.srcObject?.getTracks().forEach((track) => track.stop())
  }

  say(state) {
    this.statusTarget.textContent = state
  }
}
