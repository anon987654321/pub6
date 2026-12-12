import { Controller } from "@hotwired/stimulus"
import { RadioBrgen } from "radio_brgen_tunnel"

export default class extends Controller {
  static targets = ["canvas", "overlay", "trackDisplay", "sourceCredit", "youtubePlayer", "heading", "archaeology", "intro", "introFrame"]
  static values = { tracks: Array, heading: String, autoStart: { type: Boolean, default: true } }

  connect() {
    this._explicitStop = false
    this.app = new RadioBrgen({
      canvas: this.canvasTarget,
      overlay: this.hasOverlayTarget ? this.overlayTarget : null,
      trackDisplay: this.hasTrackDisplayTarget ? this.trackDisplayTarget : null,
      sourceCredit: this.hasSourceCreditTarget ? this.sourceCreditTarget : null,
      youtubePlayer: this.hasYoutubePlayerTarget ? this.youtubePlayerTarget : null,
      heading: this.hasHeadingTarget ? this.headingTarget : null,
      headingText: this.headingValue || null,
      tracks: this.hasTracksValue ? this.tracksValue : undefined,
      onStart: () => this.revealArchaeology()
    })

    if (this.hasIntroTarget && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      this._introActive = true
      this.introTarget.hidden = false
      this.app.suspendAnimation = true
      // Give the pen three seconds to load. A slow or blocked embed must not
      // hold the music hostage; once loaded, give it five seconds on screen.
      this._introLoaded = () => {
        if (!this._introActive) return
        window.clearTimeout(this._introTimer)
        this._introTimer = window.setTimeout(() => this.skipIntro(), 5000)
      }
      this.introFrameTarget.addEventListener("load", this._introLoaded, { once: true })
      this._introTimer = window.setTimeout(() => this.skipIntro(), 3000)
      this.introFrameTarget.src = this.introFrameTarget.dataset.src
    } else if (this.autoStartValue && this.app && !this.app.isStarted) {
      // Fire on next tick so iframe + canvas layout settle; mirrors MASTER face
      // embed autostart (no click-to-start overlay on first paint).
      this._autoTimer = window.setTimeout(() => this.#tryAutoStart(), 0)
    }

    // Browsers may block YouTube autoplay without a gesture. Any first pointer
    // or key on the tunnel starts audio if auto-start was muted/blocked.
    this._onFirstGesture = (event) => {
      if (this._introActive || this._explicitStop || event.defaultPrevented || event.target.closest?.("button, a, input, textarea, select, iframe, [contenteditable]")) return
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
    else if (this.autoStartValue) this.#tryAutoStart()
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
    this.#ensureStarted()
  }

  stop(event) {
    event?.preventDefault()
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
    this._explicitStop = false
    this.#endIntro()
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
        this.overlayTarget.querySelector(".radio_start_hint")?.replaceChildren(
          document.createTextNode("tap if silent")
        )
      }
    }, 1800)
  }

  #ensureStarted() {
    if (!this.app) return
    this._explicitStop = false
    this.#endIntro()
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

  revealArchaeology() {
    if (this.hasArchaeologyTarget) this.archaeologyTarget.hidden = false
  }

  toggleWireframe(event) {
    const visual = this.app?.visualEngine
    if (!visual) return
    visual.wireframe = !visual.wireframe
    event.currentTarget.setAttribute("aria-pressed", String(visual.wireframe))
  }

  openLibrary() {
    document.getElementById("radio-library")?.removeAttribute("hidden")
  }

  closeLibrary() {
    document.getElementById("radio-library")?.setAttribute("hidden", "hidden")
  }
}
