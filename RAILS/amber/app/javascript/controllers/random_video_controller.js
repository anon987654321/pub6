import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

// The stranger video room's peer wiring. The server only relays signalling
// through the RandomVideoChannel; the video runs between the two browsers,
// with TURN credentials for pairs that cannot connect directly.
//
// Both browsers hear everything said in the room, their own messages too, so
// each message is checked for its sender. The member with the lower id makes
// the one offer: two offers crossing each other leave neither side connected.
export default class extends Controller {
  static targets = ["status", "local", "remote"]
  static values = { turnUrl: String, channel: String, member: Number, messages: Object }

  async connect() {
    this.left = false
    this.offered = false
    this.candidates = []
    this.ready = this.prepare()
    // One at a time, and none before the camera and peer exist.
    this.queue = this.ready
    this.channel = await cable.subscribeTo(
      { channel: this.channelValue },
      { received: (message) => this.enqueue(message), rejected: () => this.say("closed") },
    )
    if (this.left) this.channel.unsubscribe()
  }

  disconnect() {
    this.leave()
  }

  leave() {
    this.left = true
    this.channel?.unsubscribe()
    this.peer?.close()
    this.peer = null
    this.stopCamera()
  }

  async prepare() {
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ video: true, audio: true })
      const iceServers = await this.iceServers()
      // Left while the browser was still asking: the camera must not stay on.
      if (this.left) return this.stopCamera()

      this.localTarget.srcObject = this.stream
      this.peer = new RTCPeerConnection({ iceServers })
      this.stream.getTracks().forEach((track) => this.peer.addTrack(track, this.stream))
      this.peer.ontrack = (event) => { this.remoteTarget.srcObject = event.streams[0] }
      this.peer.onicecandidate = (event) => {
        if (event.candidate) this.relay("ice", event.candidate)
      }
      this.peer.onconnectionstatechange = () => this.say(this.peer?.connectionState)
    } catch {
      this.stopCamera()
      if (!this.left) this.say("denied")
    }
  }

  enqueue(message) {
    this.queue = this.queue.then(() => this.receive(message)).catch(() => this.say("failed"))
  }

  async receive(message) {
    const from = message.sender ?? message.user_id
    if (!this.peer || from === undefined || from === this.memberValue) return
    if (message.event === "peer_left") return this.say("closed")
    if (message.event === "peer_joined") return this.greet(from)

    const { type, payload } = message
    if (type === "ready") {
      await this.offer(from)
    } else if (type === "offer") {
      await this.accept(payload)
      await this.peer.setLocalDescription(await this.peer.createAnswer())
      this.relay("answer", this.peer.localDescription)
    } else if (type === "answer") {
      await this.accept(payload)
    } else if (type === "ice") {
      if (this.peer.remoteDescription) await this.peer.addIceCandidate(payload)
      else this.candidates.push(payload)
    }
  }

  // Whoever came first hears the other arrive, and only they do. If the offer
  // is not theirs to make, they say they are here.
  greet(other) {
    if (this.memberValue < other) return this.offer(other)
    this.relay("ready", {})
  }

  async offer(other) {
    if (this.offered || this.memberValue > other) return
    this.offered = true
    await this.peer.setLocalDescription(await this.peer.createOffer())
    this.relay("offer", this.peer.localDescription)
  }

  async accept(description) {
    await this.peer.setRemoteDescription(description)
    const waiting = this.candidates.splice(0)
    for (const candidate of waiting) await this.peer.addIceCandidate(candidate)
  }

  relay(type, payload) {
    this.channel?.perform("relay", { type, payload })
  }

  // The credential outlives the stranger chat that asks for it.
  async iceServers() {
    try {
      const reply = await fetch(this.turnUrlValue, { headers: { Accept: "application/json" } })
      const { urls, username, credential } = await reply.json()
      return urls?.length ? [{ urls, username, credential }] : []
    } catch {
      return []
    }
  }

  stopCamera() {
    this.stream?.getTracks().forEach((track) => track.stop())
    this.stream = null
  }

  // Only the states the reader is told about; the rest leave the line as it is.
  say(state) {
    const text = this.messagesValue[state]
    if (text) this.statusTarget.textContent = text
  }
}
