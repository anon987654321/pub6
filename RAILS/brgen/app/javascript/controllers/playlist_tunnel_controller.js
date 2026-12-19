import { Controller } from "@hotwired/stimulus"
import { PlaylistBrgen } from "playlist_brgen_tunnel"

export default class extends Controller {
  static targets = ["canvas", "overlay", "trackDisplay", "sourceCredit", "youtubePlayer", "heading", "outsideNote", "intro", "introFrame", "studio", "studioFrame"]
  static values = { tracks: Array, heading: String, shape: String, autoStart: { type: Boolean, default: true } }

  connect() {
    this._explicitStop = false
    this.app = new PlaylistBrgen({
      canvas: this.canvasTarget,
      overlay: this.hasOverlayTarget ? this.overlayTarget : null,
      trackDisplay: this.hasTrackDisplayTarget ? this.trackDisplayTarget : null,
      sourceCredit: this.hasSourceCreditTarget ? this.sourceCreditTarget : null,
      youtubePlayer: this.hasYoutubePlayerTarget ? this.youtubePlayerTarget : null,
      heading: this.hasHeadingTarget ? this.headingTarget : null,
      headingText: this.headingValue || null,
      tracks: this.hasTracksValue ? this.tracksValue : undefined,
      shapeText: this.shapeValue
    })
    if (this.hasStudioTarget && !this.studioTarget.hidden) this.openStudio()
    this.app.audioEngine.onWaiting = () => this.#showOutsideNote()

    if (this.app.audioEngine.waitsForPress) {
      this.app.audioEngine.updateTrackDisplay()
      if (this.#opensWithDilla) this.trackDisplayTarget.textContent = "dilla"
      else this.#showOutsideNote()
    } else if (this.autoStartValue) {
      // Fire on next tick so iframe + canvas layout settle; mirrors MASTER face
      // embed autostart (no click-to-start overlay on first paint).
      this._autoTimer = window.setTimeout(() => this.#tryAutoStart(), 0)
    }

    // Browsers may block YouTube autoplay without a gesture. Any first pointer
    // or key on the tunnel starts audio if auto-start was muted/blocked.
    this._onFirstGesture = (event) => {
      if (this._introActive || this._explicitStop || this.app?.studioPlaying || event.defaultPrevented || event.target.closest?.("button, a, input, textarea, select, iframe, [contenteditable]")) return
      // A stray tap is not a press on play; only the button opens an outside player.
      if (this.app?.audioEngine?.waitsForPress) return
      if (event.type === "keydown" && !["Enter", "Space"].includes(event.code)) return
      this.app?._bindTilt?.()
      if (!this.app?.isStarted || !this.app.audioEngine.isPlaying || this.app.audioEngine.audioContext?.state === "suspended") {
        if (event.type === "keydown") event.preventDefault()
        this.#ensureStarted()
      }
    }
    this.element.addEventListener("pointerdown", this._onFirstGesture, { capture: true })
    this.element.addEventListener("keydown", this._onFirstGesture, { capture: true })
  }

  disconnect() {
    this.#endIntro()
    if (this._autoTimer) window.clearTimeout(this._autoTimer)
    if (this._fallbackTimer) window.clearTimeout(this._fallbackTimer)
    this.element.removeEventListener("pointerdown", this._onFirstGesture, { capture: true })
    this.element.removeEventListener("keydown", this._onFirstGesture, { capture: true })
    this.app?.destroy()
    this.app = null
  }

  #endIntro() {
    window.clearTimeout(this._introTimer)
    this._introTimer = null
    this._introActive = false
    if (this.app) this.app.suspendAnimation = false
    if (this.hasIntroTarget) this.introTarget.hidden = true
    if (this.hasIntroFrameTarget) {
      if (this._introLoaded) this.introFrameTarget.removeEventListener("load", this._introLoaded)
      this.introFrameTarget.removeAttribute("src")
    }
    this._introLoaded = null
  }

  skipIntro(event) {
    if (!this._introActive) return
    this.#endIntro()
    if (event) this.#ensureStarted()
  }

  start(event) {
    event?.preventDefault()
    this.#ensureStarted()
  }

  // Transport actions for the bottom bar. Deliberately only three: this engine
  // drives a YouTube iframe and exposes start/stop/nextTrack with no pause and
  // no previous, so a bar here renders play, stop and next and nothing else.
  // Rendering a pause button that cannot pause is the shape removed from the
  // feed earlier today — a control that looks live and discards the click.
  play(event) {
    event?.preventDefault()
    if (this.#opensWithDilla) return this.playStudio()
    this.app?.studio?.stop()
    this.#ensureStarted()
    this.#playIntro()
  }

  stop(event) {
    event?.preventDefault()
    this.app?.studio?.stop()
    this._explicitStop = true
    this.#endIntro()
    window.clearTimeout(this._autoTimer)
    window.clearTimeout(this._fallbackTimer)
    this.app?.audioEngine?.stop()
  }

  next(event) {
    event?.preventDefault()
    const engine = this.app?.audioEngine
    if (!engine) return
    if (this.app.studioPlaying) { this.app.studio.next(); return }
    this._explicitStop = false
    this.#endIntro()
    this.#allowOutside()
    if (!this.app.isStarted) this.#ensureStarted()
    else { engine.setUserInteracted(); engine.nextTrack() }
  }

  startKey(event) {
    if (!["Enter", "Space"].includes(event.code)) return
    event.preventDefault()
    this.start(event)
  }

  #tryAutoStart() {
    if (!this.app || this.app.isStarted || this._explicitStop) return
    this.app.start()
    window.dispatchEvent(new CustomEvent("pub4:install-value"))
    // If autoplay is blocked, re-show the overlay so one tap still unlocks sound.
    this._fallbackTimer = window.setTimeout(() => {
      if (!this.app?.audioEngine?.isPlaying && !this.app?.audioEngine?.iframe?.getAttribute("src") && this.hasOverlayTarget) {
        this.overlayTarget.hidden = false
      }
    }, 1800)
  }

  #ensureStarted() {
    if (!this.app) return
    this._explicitStop = false
    this.#endIntro()
    this.#allowOutside()
    if (this._fallbackTimer) window.clearTimeout(this._fallbackTimer)
    if (!this.app.isStarted) this.app.start()
    else {
      // Already started visually but maybe muted by policy — re-assert play.
      this.app.audioEngine?.setUserInteracted?.()
      this.app.audioEngine?.start?.()
    }
    this.app._bindTilt?.()
    if (this.hasOverlayTarget) this.overlayTarget.hidden = true
  }

  #allowOutside() {
    this.app?.audioEngine?.allowOutside()
    if (this.hasOutsideNoteTarget) this.outsideNoteTarget.hidden = true
  }

  #showOutsideNote() {
    const provider = this.app?.audioEngine?.outsideProvider
    if (!provider || !this.hasOutsideNoteTarget) return
    this.outsideNoteTarget.textContent = this.outsideNoteTarget.dataset.text.replace("{provider}", provider)
    this.outsideNoteTarget.hidden = false
  }

  // The opening pen is an outside page too, so it follows the first press on
  // play, over music that has already started.
  #playIntro() {
    if (!this.hasIntroTarget || this._introPlayed || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return
    this._introPlayed = true
    this._introActive = true
    this.introTarget.hidden = false
    this.app.suspendAnimation = true
    // Three seconds to load, then five on screen: a slow pen holds nothing up.
    this._introLoaded = () => {
      if (!this._introActive) return
      window.clearTimeout(this._introTimer)
      this._introTimer = window.setTimeout(() => this.skipIntro(), 5000)
    }
    this.introFrameTarget.addEventListener("load", this._introLoaded, { once: true })
    this._introTimer = window.setTimeout(() => this.skipIntro(), 3000)
    this.introFrameTarget.src = this.introFrameTarget.dataset.src
  }

  togglePicture(event) {
    const visual = this.app?.visualEngine
    if (!visual) return
    visual.paused = !visual.paused
    event.currentTarget.setAttribute("aria-pressed", String(visual.paused))
  }

  // dilla is half a megabyte, so its page is fetched at the first press on it.
  // Closing the panel leaves it playing, with the picture in front.
  openStudio() {
    this.#loadStudio()
    this.studioTarget.hidden = false
  }

  // The picture cannot hear another company's player, so where the queue has
  // nothing of our own, play means dilla. Next still reaches the queue.
  get #opensWithDilla() {
    return this.hasStudioFrameTarget && Boolean(this.app?.audioEngine?.waitsForPress)
  }

  async playStudio() {
    const machine = await this.#loadStudio()
    if (!machine || !this.app) return
    this._explicitStop = false
    if (this.hasOutsideNoteTarget) this.outsideNoteTarget.hidden = true
    machine.play()
  }

  #loadStudio() {
    const frame = this.studioFrameTarget
    this.app.studioFrame = frame
    this._studioReady ||= new Promise(resolve => {
      frame.addEventListener("load", () => resolve(frame.contentWindow.trym), { once: true })
      frame.src = frame.dataset.src
    })
    return this._studioReady
  }

  closeStudio() {
    this.studioTarget.hidden = true
  }

  openLibrary() {
    document.getElementById("playlist-library")?.removeAttribute("hidden")
  }

  closeLibrary() {
    document.getElementById("playlist-library")?.setAttribute("hidden", "hidden")
  }
}
