import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { resolve, dirname } from "node:path"
import { fileURLToPath } from "node:url"
import vm from "node:vm"
import test from "node:test"

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..")
const OPENING_TRACK_ID = "9EGHwkDix78"

async function loadRadioModes() {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_modes.js"), "utf8")
  const executable = source.replace(/^export\s+/gm, "")
  const api = vm.runInNewContext(`${executable}\n({ MODES, INK_FAR, INK_MID, INK_NEAR, RING_SHAPE_GLSL, modeAfterStep })`)
  return api
}

test("radio mode catalogue has 22 unique, finite, bounded modes", async () => {
  const { MODES, INK_FAR, INK_MID, INK_NEAR } = await loadRadioModes()
  assert.equal(MODES.length, 22)
  assert.equal(new Set(Array.from(MODES, (mode) => mode.name)).size, 22)
  for (const mode of MODES) {
    assert.equal(typeof mode.name, "string")
    assert.ok(mode.name.length > 0)
    assert.ok(Number.isFinite(mode.twist))
    assert.ok(mode.twist >= 0.9 && mode.twist <= 1.1)
  }
  for (const colour of [INK_FAR, INK_MID, INK_NEAR]) {
    for (const channel of ["r", "g", "b"]) {
      assert.ok(Number.isFinite(colour[channel]))
      assert.ok(colour[channel] >= 0 && colour[channel] <= 1)
    }
  }
})

test("radio mode stepping wraps in both directions and validates its inputs", async () => {
  const { modeAfterStep, MODES } = await loadRadioModes()
  assert.equal(modeAfterStep(0, -1), MODES.length - 1)
  assert.equal(modeAfterStep(MODES.length - 1, 1), 0)
  assert.equal(modeAfterStep(7, MODES.length), 7)
  assert.equal(modeAfterStep(7, -MODES.length), 7)
  assert.equal(modeAfterStep(0, -23), MODES.length - 1)
  assert.throws(() => modeAfterStep(0.5, 1), { name: "RangeError" })
  assert.throws(() => modeAfterStep(0, 1, 0), { name: "RangeError" })
})

test("all 22 mode indices have an ordered GLSL branch and the classic mode is neutral", async () => {
  const { RING_SHAPE_GLSL, MODES } = await loadRadioModes()
  const thresholds = Array.from(RING_SHAPE_GLSL.matchAll(/if \(m < ([0-9.]+)\)/g), (match) => Number(match[1]))
  assert.equal(thresholds.length, MODES.length - 1)
  assert.deepEqual(thresholds, Array.from({ length: MODES.length - 1 }, (_, index) => index + 0.5))
  assert.match(RING_SHAPE_GLSL, /if \(m < 0\.5\) return 0\.0;/)
  assert.match(RING_SHAPE_GLSL, /float ringShape\(float th, float i, float t\)/)
})

test("Radio tunnel wires the visual module and left/right keyboard controls", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_tunnel.js"), "utf8")
  const visual = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_visual.js"), "utf8")
  assert.match(visual, /MODES, RING_SHAPE_GLSL, modeAfterStep/)
  assert.match(visual, /this\.mode = modeAfterStep\(this\.mode, step\)/)
  assert.match(visual, /gl\.uniform1f\(u\.uMode, this\.mode\)/)
  assert.match(visual, /gl\.uniform1f\(u\.uModeTwist, MODES\[this\.mode\]\.twist\)/)
  assert.match(source, /e\.code === "ArrowRight" \|\| e\.code === "ArrowLeft"/)
  assert.match(source, /this\.visualEngine\.shiftMode\(e\.code === "ArrowRight" \? 1 : -1\)/)
})

test("Radio audio, visual and integration responsibilities live in separate modules", async () => {
  const entry = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_tunnel.js"), "utf8")
  const audio = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_audio.js"), "utf8")
  const visual = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_visual.js"), "utf8")
  const imports = await readFile(resolve(ROOT, "brgen/config/importmap.rb"), "utf8")

  assert.match(entry, /import \{ AudioEngine \} from "radio_brgen_audio"/)
  assert.match(entry, /import \{ VisualEngine \} from "radio_brgen_visual"/)
  assert.match(entry, /import \{ MODES \} from "radio_brgen_modes"/)
  assert.match(audio, /export class AudioEngine/)
  assert.match(audio, /export function initialTrackIndex/)
  assert.doesNotMatch(audio, /class VisualEngine|createShader\(/)
  assert.match(visual, /export class VisualEngine/)
  assert.doesNotMatch(visual, /class AudioEngine|YT\.Player/)
  assert.match(imports, /pin "radio_brgen_audio", to: "radio_brgen_audio\.js"/)
  assert.match(imports, /pin "radio_brgen_visual", to: "radio_brgen_visual\.js"/)
})

async function loadInitialTrackIndex() {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_audio.js"), "utf8")
  const match = source.match(/export function initialTrackIndex\(tracks, openingTrackId\) \{[\s\S]*?\n\}/)
  assert.ok(match, "radio tunnel exports the tested track-selection helper")
  return vm.runInNewContext("(" + match[0].replace(/^export\s+/, "") + ")")
}

test("radio queue prefers the legacy opener only when it is present", async () => {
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
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_tunnel.js"), "utf8")
  assert.match(source, /this\.currentTrack\s*=\s*initialTrackIndex\(this\.tracks,\s*OPENING_TRACK_ID\)/)
  assert.doesNotMatch(source, /Math\.floor\(Math\.random\(\)\s*\*\s*this\.tracks\.length\)/)
})

test("stipple is default, wireframe remains selectable, and beat reaches the shader", async () => {
  const visual = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_visual.js"), "utf8")
  const view = await readFile(resolve(ROOT, "brgen/engines/radio/playlist/app/views/playlist/playlists/_radio_tunnel.html.erb"), "utf8")
  const controller = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/radio_tunnel_controller.js"), "utf8")
  assert.match(visual, /this\.wireframe = false/)
  assert.match(visual, /if \(!this\.wireframe\) gl\.drawArrays\(gl\.POINTS, 0, this\.pointCount\)/)
  assert.match(visual, /if \(this\.wireframe && this\.lineVertexCount > 0\)/)
  assert.match(visual, /col = mix\(col, vec3\(0\.94\), uStipple\)/)
  assert.match(visual, /"uBeat", "uBreath"/)
  assert.match(visual, /gl\.uniform1f\(u\.uStipple, this\.wireframe \? 0 : 1\)/)
  assert.match(view, /aria-pressed="false" data-action="click->radio-tunnel#toggleWireframe"/)
  assert.match(controller, /visual\.wireframe = !visual\.wireframe/)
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
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/radio_tunnel_controller.js"), "utf8")
  const executable = source.replace(/^import .*$/gm, "").replace("export default class", "class RadioTunnel")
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
    class RadioBrgen {
      constructor() { this.audioEngine = { stop() {}, isPlaying: false } }
      start() { this.isStarted = true; starts++ }
      destroy() {}
    }
    const ControllerClass = new Function("Controller", "RadioBrgen", "window", "CustomEvent",
      executable + "\nreturn RadioTunnel")(class {}, RadioBrgen, window, class {})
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
  assert.equal(normal.starts(), 0)
  assert.equal(normal.controller.app.suspendAnimation, true)
  normal.listeners.get("load")()
  assert.equal(normal.clock.pending.size, 1)
  normal.clock.fire(5000)
  assert.equal(normal.starts(), 1)
  assert.equal(normal.controller.app.suspendAnimation, false)
  assert.equal(normal.controller.introTarget.hidden, true)
  assert.equal(normal.frame.src, undefined)
  normal.controller.skipIntro()
  assert.equal(normal.starts(), 1)
  normal.controller.disconnect()

  const slow = setup()
  slow.clock.fire(3000)
  assert.equal(slow.starts(), 1)
  slow.controller.disconnect()

  const stopped = setup()
  const late = stopped.listeners.get("load")
  stopped.controller.stop()
  late()
  stopped.controller.skipIntro()
  assert.equal(stopped.starts(), 0)
  assert.equal(stopped.clock.pending.size, 0)
  stopped.controller.disconnect()

  const reduced = setup(true)
  assert.equal(reduced.frame.src, undefined)
  reduced.clock.fire(0)
  assert.equal(reduced.starts(), 1)
  reduced.controller.disconnect()
})

test("SoundCloud widget acknowledges playback and cannot revive a stopped session", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_audio.js"), "utf8")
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
  const modes = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_modes.js"), "utf8")
  const visual = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_visual.js"), "utf8")
  const source = modes.replace(/^export /gm, "") + "\n" + visual.replace(/^import .*$/gm, "").replace(/^export /gm, "")
  let now = 0
  const Visual = new Function("window", "performance", source + "\nreturn VisualEngine")(
    { innerWidth: 1000, innerHeight: 600, matchMedia: () => ({ matches: false }) }, { now: () => now })
  const canvas = { style: {}, getContext: kind => kind === "2d" ? { fillRect() {} } : null,
    getBoundingClientRect: () => ({ width: 1000, height: 600 }) }
  const engine = new Visual(canvas)
  now = 31000
  engine.update({ average: 0, externalPlaying: true })
  assert.equal(engine.postureName, "awake")
  now = 62001
  engine.update({ average: 0 })
  assert.equal(engine.postureName, "dormant")
})

test("local audio still plays when analyser initialization fails", async () => {
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/radio_brgen_audio.js"), "utf8")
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
  const source = await readFile(resolve(ROOT, "brgen/app/javascript/controllers/radio_tunnel_controller.js"), "utf8")
  const executable = source.replace(/^import .*$/gm, "").replace("export default class", "class RadioTunnel")
  const clock = fakeClock()
  const listeners = new Map()
  let starts = 0
  class RadioBrgen {
    constructor() { this.audioEngine = { isPlaying: false } }
    start() { this.isStarted = true; starts++ }
    destroy() {}
  }
  const ControllerClass = new Function("Controller", "RadioBrgen", "window", executable + "\nreturn RadioTunnel")(
    class {}, RadioBrgen, { ...clock, matchMedia: () => ({ matches: false }) })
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
