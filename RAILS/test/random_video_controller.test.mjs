import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import test from "node:test"

// Two strangers in amber's video room, each with its own copy of the
// controller, joined by a room that echoes everything to everyone, as the
// cable does. Neither ever reached the other before.
const source = (await readFile(new URL("../amber/app/javascript/controllers/random_video_controller.js", import.meta.url), "utf8"))
  .replace(/^import .*$/gm, "")
  .replace("export default class extends Controller", "return class extends Controller")

class Peer {
  constructor() { this.log = [] }
  addTrack() {}
  async createOffer() { return { type: "offer" } }
  async createAnswer() {
    assert.equal(this.remoteDescription?.type, "offer", "answered without an offer")
    return { type: "answer" }
  }
  async setLocalDescription(description) {
    this.localDescription = description
    this.onicecandidate({ candidate: { from: description.type } })
  }
  async setRemoteDescription(description) {
    if (description.type === "offer") assert.equal(this.localDescription, undefined, "two offers crossed")
    this.remoteDescription = description
  }
  async addIceCandidate(candidate) {
    assert.ok(this.remoteDescription, "a candidate before the description")
    this.log.push(candidate)
  }
  close() { this.closed = true }
}

const settle = () => new Promise((resolve) => setTimeout(resolve, 20))

function room() {
  const members = []
  const broadcast = (message) => members.forEach((member) => member.received(structuredClone(message)))
  return {
    cable: (id) => ({
      async subscribeTo(_channel, mixin) {
        members.push(mixin)
        broadcast({ event: "peer_joined", user_id: id })
        return {
          perform: (_action, data) => broadcast({ sender: id, ...data }),
          unsubscribe: () => {
            members.splice(members.indexOf(mixin), 1)
            broadcast({ event: "peer_left", user_id: id })
          },
        }
      },
    }),
  }
}

function browser(shared, id, { camera } = {}) {
  const tracks = [{ stopped: false, stop() { this.stopped = true } }]
  const stream = { getTracks: () => tracks }
  const navigator = { mediaDevices: { getUserMedia: camera || (async () => stream) } }
  const fetch = async () => ({ json: async () => ({ urls: [] }) })
  const Room = new Function("Controller", "cable", "navigator", "RTCPeerConnection", "fetch", source)(
    class {}, shared.cable(id), navigator, Peer, fetch)
  const it = new Room()
  Object.assign(it, {
    statusTarget: {}, localTarget: {}, remoteTarget: {}, memberValue: id, channelValue: "RandomVideoChannel", turnUrlValue: "/turn",
    messagesValue: { connected: "connected", closed: "closed", failed: "failed", denied: "denied" },
  })
  return { it, tracks, stream }
}

for (const order of [[1, 2], [2, 1]]) {
  test(`member ${order[0]} arriving first connects with member ${order[1]}`, async () => {
    const shared = room()
    const [first, second] = order.map((id) => browser(shared, id))
    await first.it.connect()
    await settle()
    await second.it.connect()
    await settle()

    const peers = [first, second].map(({ it }) => it.peer)
    assert.deepEqual(peers.map((peer) => peer.remoteDescription?.type).sort(), ["answer", "offer"])
    peers.forEach((peer) => assert.equal(peer.log.length, 1))
    assert.equal(first.it.statusTarget.textContent, undefined)
  })
}

test("two arriving at once still make one offer", async () => {
  const shared = room()
  const pair = [1, 2].map((id) => browser(shared, id))
  await Promise.all(pair.map(({ it }) => it.connect()))
  await settle()

  assert.deepEqual(pair.map(({ it }) => it.peer.remoteDescription?.type), ["answer", "offer"])
})

test("leaving tells the other and turns the camera off", async () => {
  const shared = room()
  const [first, second] = [1, 2].map((id) => browser(shared, id))
  await first.it.connect()
  await second.it.connect()
  await settle()
  first.it.disconnect()
  await settle()

  assert.equal(second.it.statusTarget.textContent, "closed")
  assert.ok(first.tracks[0].stopped)
})

test("a camera granted after leaving does not stay on", async () => {
  let grant
  const asked = new Promise((resolve) => { grant = resolve })
  const { it, tracks, stream } = browser(room(), 1, { camera: () => asked })
  await it.connect()
  it.disconnect()
  grant(stream)
  await settle()

  assert.ok(tracks[0].stopped)
  assert.equal(it.peer, null)
})

test("a refused camera is said in words", async () => {
  const { it } = browser(room(), 1, { camera: async () => { throw new Error("NotAllowedError") } })
  await it.connect()
  await settle()

  assert.equal(it.statusTarget.textContent, "denied")
})
