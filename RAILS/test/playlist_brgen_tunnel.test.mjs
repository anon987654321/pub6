import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { resolve, dirname } from "node:path"
import { fileURLToPath } from "node:url"
import vm from "node:vm"
import test from "node:test"

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..")
const OPENING_TRACK_ID = "9EGHwkDix78"

async function loadPlaylistModes() {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_modes.js"), "utf8")
  return vm.runInNewContext(`${source.replace(/^export\s+/gm, "")}\n({ MODES, TAU, modeAfterStep })`)
}

test("22 named shapes stay finite and bounded, quiet or loud, and the first leaves the throat alone", async () => {
  const { MODES, TAU } = await loadPlaylistModes()
  assert.equal(MODES.length, 22)
  assert.equal(new Set(Array.from(MODES, mode => mode.name)).size, 22)
  for (const heard of [{ bass: 0, mid: 0, high: 0, beat: 0 }, { bass: 1, mid: 1, high: 1, beat: 1 }]) {
    for (const [index, mode] of MODES.entries()) {
      for (let angle = 0; angle < TAU; angle += 0.4) for (const depth of [0, 40, 125]) {
        const offset = mode.shape(angle, depth, 7.3, heard)
        assert.ok(Number.isFinite(offset) && Math.abs(offset) <= 75, `${mode.name}: ${offset}`)
        if (index === 0) assert.equal(offset, 0)
      }
    }
  }
})

test("playlist mode stepping wraps in both directions and validates its inputs", async () => {
  const { modeAfterStep, MODES } = await loadPlaylistModes()
  assert.equal(modeAfterStep(0, -1), MODES.length - 1)
  assert.equal(modeAfterStep(MODES.length - 1, 1), 0)
  assert.equal(modeAfterStep(7, MODES.length), 7)
  assert.equal(modeAfterStep(7, -MODES.length), 7)
  assert.equal(modeAfterStep(0, -23), MODES.length - 1)
  assert.throws(() => modeAfterStep(0.5, 1), { name: "RangeError" })
  assert.throws(() => modeAfterStep(0, 1, 0), { name: "RangeError" })
})

test("arrow keys step the shape and say so in the reader's own language", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_tunnel.js"), "utf8")
  assert.match(source, /e\.code === "ArrowRight" \|\| e\.code === "ArrowLeft"/)
  assert.match(source, /this\.visualEngine\.shiftMode\(e\.code === "ArrowRight" \? 1 : -1\)/)
  assert.match(source, /options\.shapeText\?\.replace/)
  assert.doesNotMatch(source, /Mode \$\{/)
})

test("Playlist audio, visual and integration responsibilities live in separate modules", async () => {
  const entry = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_tunnel.js"), "utf8")
  const audio = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_audio.js"), "utf8")
  const visual = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_visual.js"), "utf8")
  const imports = await readFile(resolve(ROOT, "brgen/config/importmap.rb"), "utf8")

  assert.match(entry, /import \{ AudioEngine,.* \} from "playlist_brgen_audio"/)
  assert.match(entry, /import \{ VisualEngine \} from "playlist_brgen_visual"/)
  assert.match(entry, /import \{ MODES \} from "playlist_brgen_modes"/)
  assert.match(audio, /export class AudioEngine/)
  assert.match(audio, /export function initialTrackIndex/)
  assert.doesNotMatch(audio, /class VisualEngine|createShader\(/)
  assert.match(visual, /export class VisualEngine/)
  assert.doesNotMatch(visual, /class AudioEngine|YT\.Player/)
  assert.match(imports, /pin "playlist_brgen_audio", to: "playlist_brgen_audio\.js"/)
  assert.match(imports, /pin "playlist_brgen_visual", to: "playlist_brgen_visual\.js"/)
})

async function loadInitialTrackIndex() {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_audio.js"), "utf8")
  const match = source.match(/export function initialTrackIndex\(tracks, openingTrackId\) \{[\s\S]*?\n\}/)
  assert.ok(match, "playlist tunnel exports the tested track-selection helper")
  return vm.runInNewContext("(" + match[0].replace(/^export\s+/, "") + ")")
}

test("playlist queue prefers the legacy opener only when it is present", async () => {
  const initialTrackIndex = await loadInitialTrackIndex()
  const tracks = [{ id: "before" }, { id: OPENING_TRACK_ID }, { id: "after" }]
  assert.equal(initialTrackIndex(tracks, OPENING_TRACK_ID), 1)
})

test("curated queue starts at its first ordered item when opener is absent", async () => {
  const initialTrackIndex = await loadInitialTrackIndex()
  const tracks = [{ id: "curated-first" }, { id: "curated-second" }]
  assert.equal(initialTrackIndex(tracks, OPENING_TRACK_ID), 0)
})

test("single-track queues remain playable and source never randomizes its start", async () => {
  const initialTrackIndex = await loadInitialTrackIndex()
  assert.equal(initialTrackIndex([{ id: "only" }], OPENING_TRACK_ID), 0)
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_tunnel.js"), "utf8")
  assert.match(source, /this\.currentTrack\s*=\s*initialTrackIndex\(this\.tracks,\s*OPENING_TRACK_ID\)/)
  assert.doesNotMatch(source, /Math\.floor\(Math\.random\(\)\s*\*\s*this\.tracks\.length\)/)
})

async function loadVisual({ reduced = false } = {}) {
  const read = name => readFile(resolve(ROOT, `brgen/app/javascript/${name}.js`), "utf8")
  const source = (await read("playlist_brgen_modes") + "\n" + (await read("playlist_brgen_visual")).replace(/^import .*$/gm, "")).replace(/^export /gm, "")
  const clock = { now: 0 }
  const Visual = new Function("window", "performance", source + "\nreturn VisualEngine")(
    { innerWidth: 390, innerHeight: 600, matchMedia: () => ({ matches: reduced }) }, { now: () => clock.now })
  const canvas = { style: {}, getContext: kind => kind === "2d" ? { fillRect() {} } : null,
    getBoundingClientRect: () => ({ width: 390, height: 600 }) }
  const engine = new Visual(canvas)
  const hear = (data, frames) => { for (let i = 0; i < frames; i++) { clock.now += 16; engine.update(data) } }
  return { engine, hear }
}

const KICK = { bass: 1, mid: 0.4, high: 0.3, average: 0.6, beat: 1 }

test("a kick is born deep in the throat and reaches you later", async () => {
  const { engine, hear } = await loadVisual()
  hear(KICK, 8)
  hear({ average: 0 }, 2)
  assert.ok(engine.heardAt(1).beat > 0.5)
  assert.equal(engine.heardAt(0).beat, 0)
  hear({ average: 0 }, 150)
  assert.equal(engine.heardAt(1).beat, 0)
  assert.ok(Math.max(...[0, 0.05, 0.1, 0.15, 0.2].map(depth => engine.heardAt(depth).beat)) > 0.3)
})

test("the throat breathes in silence, and holds still when paused or asked for less motion", async () => {
  const silent = await loadVisual()
  const before = silent.engine.painted.slice()
  silent.hear({ average: 0 }, 30)
  assert.notDeepEqual(silent.engine.painted, before)
  silent.engine.paused = true
  const held = silent.engine.painted.slice()
  silent.hear(KICK, 30)
  assert.deepEqual(silent.engine.painted, held)

  const calm = await loadVisual({ reduced: true })
  const still = calm.engine.painted.slice()
  calm.hear({ average: 0 }, 30)
  assert.deepEqual(calm.engine.painted, still)
  assert.ok(still.some((value, index) => index % 4 === 3 && value > 0.3), "the still picture is still lit")
  calm.hear(KICK, 30)
  assert.notDeepEqual(calm.engine.painted, still, "music that was asked for moves it")
})

test("no beat flashes the screen: the light changes a little at a time", async () => {
  const { engine, hear } = await loadVisual()
  for (let i = 0; i < 40; i++) {
    const lamp = engine.lamp
    hear(i % 2 ? KICK : { average: 0 }, 1)
    assert.ok(Math.abs(engine.lamp - lamp) <= 0.0121)
  }
})

test("marks sit on whole pixels, and the shape can be stepped both ways", async () => {
  const { engine } = await loadVisual()
  for (let i = 0; i < engine.painted.length; i += 4) {
    const size = engine.painted[i + 2]
    assert.equal(size, Math.round(size))
    if (size) assert.equal(Math.abs(engine.painted[i] - size / 2) % 1, 0)
  }
  assert.equal(engine.shiftMode(-1), 21)
  assert.equal(engine.shiftMode(1), 0)
})

// Playlist with its own queue and dilla beside it, without a page.
async function loadTunnel() {
  const read = name => readFile(resolve(ROOT, `brgen/app/javascript/${name}.js`), "utf8")
  const audio = (await read("playlist_brgen_audio")).replace(/^import .*$/gm, "").replace(/^export /gm, "")
  const tunnel = (await read("playlist_brgen_tunnel")).replace(/^import .*$/gm, "").replace(/^export \{.*$/gm, "").replace(/^export /gm, "")
  const Tunnel = new Function("window", "navigator", "performance", "publishVisual", audio + "\n" + tunnel + "\nreturn PlaylistBrgen")(
    {}, {}, { now: () => 1 }, () => {})
  const app = Object.create(Tunnel.prototype)
  const calls = []
  app.audioEngine = { trackDisplay: { textContent: "" }, sourceCredit: { hidden: false },
    stop() { calls.push("stop") }, updateTrackDisplay() { calls.push("queue") }, getAudioData: () => ({ average: 0, from: "queue" }) }
  return { app, calls }
}

test("dilla and the queue never sound together, and the picture hears the one that plays", async () => {
  const { app, calls } = await loadTunnel()
  assert.equal(app.listen().from, "queue")
  const machine = { playing: true, title: "Afterglow",
    analyser: { frequencyBinCount: 1000, getByteFrequencyData(bins) { bins.fill(0); bins.fill(255, 0, 12) } } }
  app.studioFrame = { contentWindow: { trym: machine } }
  const heard = app.listen()
  assert.equal(heard.bass, 1)
  assert.equal(heard.high, 0)
  assert.ok(heard.beat > 0.5)
  assert.ok(calls.includes("stop"))
  assert.equal(app.audioEngine.trackDisplay.textContent, "dilla · Afterglow")
  machine.title = "Sublevel"
  app.listen()
  assert.equal(app.audioEngine.trackDisplay.textContent, "dilla · Sublevel")
  machine.playing = false
  assert.equal(app.listen().from, "queue")
  assert.equal(calls.at(-1), "queue")
})

test("play means dilla when the queue holds only someone else's player", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/playlist_tunnel_controller.js"), "utf8")
  const Playlist = new Function("Controller", "window", source.replace(/^import .*$/gm, "").replace("export default class", "class PlaylistTunnel") + "\nreturn PlaylistTunnel")(class {}, {})
  let played = 0
  const controller = Object.assign(new Playlist(), { hasStudioFrameTarget: true, studioFrameTarget: {
    dataset: { src: "/studio/machine" }, contentWindow: { trym: { play: () => played++ } }, addEventListener: (_, loaded) => loaded() } })
  controller.app = { audioEngine: { waitsForPress: true } }
  await controller.play()
  assert.equal(played, 1)
  assert.equal(controller.studioFrameTarget.src, "/studio/machine")
})

test("the wireframe switch is gone and the picture can be paused", async () => {
  const view = await readFile(resolve(ROOT, "brgen/engines/playlist/app/views/playlist/playlists/_playlist_tunnel.html.erb"), "utf8")
  const controller = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/playlist_tunnel_controller.js"), "utf8")
  assert.doesNotMatch(view + controller, /wireframe/i)
  assert.match(view, /aria-pressed="false" data-action="click->playlist-tunnel#togglePicture"/)
  assert.match(controller, /visual\.paused = !visual\.paused/)
})

test("a local opener takes precedence over a remote legacy reference", async () => {
  const initialTrackIndex = await loadInitialTrackIndex()
  assert.equal(initialTrackIndex([{ id: "local-1", src: "/audio/1" }, { id: OPENING_TRACK_ID }], OPENING_TRACK_ID), 0)
})

function fakeClock() {
  let id = 0
  const pending = new Map()
  return {
    pending,
    setTimeout(fn, delay) { pending.set(++id, { fn, delay }); return id },
    clearTimeout(id) { pending.delete(id) },
    fire(delay) {
      const entry = [...pending].find(([, timer]) => timer.delay === delay)
      assert.ok(entry, "expected timer " + delay)
      pending.delete(entry[0])
      entry[1].fn()
    }
  }
}

test("Playlist intro waits for the pen, then hands off once; stop cancels stale events", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/playlist_tunnel_controller.js"), "utf8")
  const executable = source.replace(/^import .*$/gm, "").replace("export default class", "class PlaylistTunnel")
  const setup = (reduced = false) => {
    const clock = fakeClock()
    const window = { ...clock, matchMedia: () => ({ matches: reduced }), dispatchEvent() {} }
    const listeners = new Map()
    const frame = {
      dataset: { src: "https://codepen.io/basicfeatures/embed/WbpvBoV" },
      addEventListener(name, fn) { listeners.set(name, fn) },
      removeEventListener(name) { listeners.delete(name) },
      removeAttribute(name) { delete this[name] }
    }
    let starts = 0
    class PlaylistBrgen {
      constructor() { this.audioEngine = { stop() {}, allowOutside() {}, setUserInteracted() {}, start() {}, isPlaying: false } }
      start() { this.isStarted = true; starts++ }
      destroy() {}
    }
    const ControllerClass = new Function("Controller", "PlaylistBrgen", "window", "CustomEvent",
      executable + "\nreturn PlaylistTunnel")(class {}, PlaylistBrgen, window, class {})
    const controller = new ControllerClass()
    Object.assign(controller, {
      hasIntroTarget: true, hasIntroFrameTarget: true, autoStartValue: true,
      introTarget: { hidden: true }, introFrameTarget: frame,
      element: { addEventListener() {}, removeEventListener() {} }
    })
    controller.connect()
    return { controller, clock, listeners, frame, starts: () => starts }
  }
  const normal = setup()
  assert.equal(normal.frame.src, undefined, "nothing outside is fetched before play")
  normal.controller.play()
  assert.equal(normal.starts(), 1)
  assert.equal(normal.controller.app.suspendAnimation, true)
  normal.listeners.get("load")()
  normal.clock.fire(5000)
  assert.equal(normal.controller.app.suspendAnimation, false)
  assert.equal(normal.controller.introTarget.hidden, true)
  assert.equal(normal.frame.src, undefined)
  normal.controller.disconnect()

  const slow = setup()
  slow.controller.play()
  slow.clock.fire(3000)
  assert.equal(slow.controller.introTarget.hidden, true)
  slow.controller.disconnect()

  const stopped = setup()
  stopped.controller.play()
  const late = stopped.listeners.get("load")
  stopped.controller.stop()
  late()
  assert.equal(stopped.controller.introTarget.hidden, true)
  stopped.controller.disconnect()

  const reduced = setup(true)
  reduced.controller.play()
  assert.equal(reduced.frame.src, undefined)
  assert.equal(reduced.starts(), 1)
  reduced.controller.disconnect()
})

test("SoundCloud widget acknowledges playback and cannot revive a stopped session", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_audio.js"), "utf8")
  const handlers = new Map()
  const clock = fakeClock()
  let plays = 0, pauses = 0, skips = 0
  const widget = {
    bind(event, fn) { handlers.set(event, fn) },
    unbind(event) { handlers.delete(event) },
    play() { plays++ },
    pause() { pauses++ },
    next() { skips++ },
    getCurrentSound(fn) { fn({ title: "Test recording" }) }
  }
  const Events = Object.fromEntries(["READY", "PLAY", "PAUSE", "FINISH", "ERROR"].map(name => [name, name]))
  const SC = { Widget: Object.assign(() => widget, { Events }) }
  const iframe = { parentElement: { hidden: true }, removeAttribute(name) { delete this[name] } }
  const trackDisplay = { textContent: "" }
  const executable = source.replace(/^import .*$/gm, "").replace(/^export /gm, "")
  const Engine = new Function("window", "navigator", "performance", "publishVisual", "setTimeout", "clearTimeout",
    executable + "\nreturn AudioEngine")({ SC, location: { origin: "https://playlist.brgen.no" } },
      {}, { now: () => 1 }, () => {}, clock.setTimeout, clock.clearTimeout)
  const engine = new Engine({ iframe, trackDisplay, tracks: [
    { id: "operator", artist: "Johann", title: "SoundCloud", soundcloud_url: "https://soundcloud.com/test-account-887027088" }
  ] })
  engine.setUserInteracted()
  engine.start()
  assert.equal(iframe.src, undefined)
  engine.allowOutside()
  engine.start()
  await Promise.resolve()
  assert.equal(engine.isPlaying, false)
  assert.match(iframe.src, /w\.soundcloud\.com\/player/)
  handlers.get("READY")()
  assert.equal(plays, 1)
  assert.equal(engine.isPlaying, false)
  handlers.get("PLAY")()
  assert.equal(engine.isPlaying, true)
  assert.match(trackDisplay.textContent, /Test recording/)
  assert.equal(engine.getAudioData().average, 0)
  assert.equal(engine.getAudioData().externalPlaying, true)
  engine.nextTrack()
  assert.equal(skips, 1)
  const stale = handlers.get("PLAY")
  engine.stop()
  stale()
  assert.equal(engine.isPlaying, false)
  assert.equal(pauses, 1)
  assert.notEqual(engine.getAudioData().externalPlaying, true)
  assert.match(trackDisplay.textContent, /Stopped/)
  assert.equal(iframe.parentElement.hidden, true)
  assert.equal(clock.pending.size, 0)
})

test("confirmed external playback keeps the tunnel awake without fabricated measurements", async () => {
  const { engine, hear } = await loadVisual()
  hear({ average: 0, externalPlaying: true }, 2000)
  assert.equal(engine.postureName, "awake")
  assert.equal(engine.heardAt(1).beat, 0)
  hear({ average: 0 }, 2000)
  assert.equal(engine.postureName, "dormant")
})

test("local audio still plays when analyser initialization fails", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/playlist_brgen_audio.js"), "utf8")
  let attaches = 0, closes = 0, plays = 0
  const handlers = new Map()
  class AudioContext {
    createAnalyser() { throw Error("analyser unavailable") }
    createMediaElementSource() { attaches++ }
    close() { closes++; return Promise.resolve() }
  }
  const audio = {
    addEventListener(name, fn) { handlers.set(name, fn) },
    play() { plays++; handlers.get("playing")(); return Promise.resolve() },
    pause() {}
  }
  const executable = source.replace(/^import .*$/gm, "").replace(/^export /gm, "")
  const Engine = new Function("window", "navigator", "document", "performance", "publishVisual", "clearTimeout", "console",
    executable + "\nreturn AudioEngine")({ AudioContext }, {}, { createElement: () => audio },
      { now: () => 1 }, () => {}, () => {}, { warn() {} })
  const engine = new Engine({ tracks: [{ id: "local", src: "/audio", title: "Original", artist: "Test" }] })
  engine.setUserInteracted()
  engine.start()
  assert.equal(plays, 1)
  assert.equal(attaches, 0)
  assert.equal(closes, 1)
  assert.equal(engine.isPlaying, true)
  assert.equal(engine.getAudioData().average, 0)
  engine.stop()
  engine.start()
  assert.equal(plays, 2)
  assert.equal(closes, 1)
})

test("the first keyboard gesture belongs to playback, not the next-track shortcut", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/playlist_tunnel_controller.js"), "utf8")
  const executable = source.replace(/^import .*$/gm, "").replace("export default class", "class PlaylistTunnel")
  const clock = fakeClock()
  const listeners = new Map()
  let starts = 0
  class PlaylistBrgen {
    constructor() { this.audioEngine = { allowOutside() {}, isPlaying: false } }
    start() { this.isStarted = true; starts++ }
    destroy() {}
  }
  const ControllerClass = new Function("Controller", "PlaylistBrgen", "window", executable + "\nreturn PlaylistTunnel")(
    class {}, PlaylistBrgen, { ...clock, matchMedia: () => ({ matches: false }) })
  const controller = new ControllerClass()
  Object.assign(controller, {
    autoStartValue: false,
    element: { addEventListener(name, fn) { listeners.set(name, fn) }, removeEventListener() {} }
  })
  controller.connect()
  const event = { type: "keydown", code: "Space", target: { closest: () => null }, defaultPrevented: false,
    preventDefault() { this.defaultPrevented = true } }
  listeners.get("keydown")(event)
  assert.equal(starts, 1)
  assert.equal(event.defaultPrevented, true)
  controller.disconnect()
})
