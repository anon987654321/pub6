import { Controller } from "@hotwired/stimulus"

// Holds a playing audio element across Turbo navigation (playlist/shared/_dock,
// data-turbo-permanent). playlist_player dispatches playlist-dock:adopt with
// its audio element before the page is replaced, and playlist-dock:release
// when a player on the new page starts playing, so two tracks never overlap.
export default class extends Controller {
  static targets = ["title", "toggle"]
  static values = { playLabel: String, pauseLabel: String }

  adopt(event) {
    const { audio, title, artist, artwork } = event.detail || {}
    if (!audio) return

    this.close()
    // Moved, not copied: the element keeps playing because it is back in the
    // document before the browser checks whether to pause a removed one.
    audio.removeAttribute("data-playlist-player-target")
    this.element.append(audio)
    this.audio = audio

    this.listeners = new AbortController()
    for (const name of ["play", "pause", "ended"]) {
      audio.addEventListener(name, () => this.#syncToggle(), { signal: this.listeners.signal })
    }
    this.#claimMediaSession(title, artist, artwork)

    if (this.hasTitleTarget) this.titleTarget.textContent = [title, artist].filter(Boolean).join(" — ")
    this.element.hidden = false
    this.#syncToggle()
  }

  toggle() {
    if (!this.audio) return
    if (this.audio.paused) this.audio.play()?.catch?.(() => this.#syncToggle())
    else this.audio.pause()
  }

  disconnect() {
    // Turbo detaches the permanent dock while it swaps the page and puts it
    // back before turbo:render. Stop only if it is still gone after that.
    if (this.element.isConnected) return
    document.addEventListener("turbo:render", () => {
      if (!this.element.isConnected) this.close()
    }, { once: true })
  }

  close() {
    if (this.audio) {
      this.listeners?.abort()
      this.#releaseMediaSession()
      this.audio.pause()
      this.audio.remove()
      this.audio = null
    }
    this.element.hidden = true
  }

  #claimMediaSession(title, artist, artwork) {
    if (!("mediaSession" in navigator)) return
    const session = navigator.mediaSession
    const audio = this.audio
    const handlers = {
      play: () => this.toggleIfPaused(),
      pause: () => audio.pause(),
      seekbackward: event => { audio.currentTime = Math.max(0, audio.currentTime - (event.seekOffset || 10)) },
      seekforward: event => { if (Number.isFinite(audio.duration)) audio.currentTime = Math.min(audio.duration, audio.currentTime + (event.seekOffset || 10)) },
      seekto: event => { if (Number.isFinite(event.seekTime)) audio.currentTime = event.seekTime },
      nexttrack: null,
      previoustrack: null
    }
    for (const [action, handler] of Object.entries(handlers)) {
      try { session.setActionHandler(action, handler) } catch { /* unsupported */ }
    }
    if (window.MediaMetadata) session.metadata = new window.MediaMetadata({
      title: title || "", artist: artist || "", album: "brgen",
      artwork: artwork ? [{ src: artwork }] : []
    })
    this.ownsMediaSession = true
  }

  toggleIfPaused() {
    if (this.audio?.paused) this.toggle()
  }

  #releaseMediaSession() {
    if (!this.ownsMediaSession || !("mediaSession" in navigator)) return
    this.ownsMediaSession = false
    const session = navigator.mediaSession
    for (const action of ["play", "pause", "seekbackward", "seekforward", "seekto", "nexttrack", "previoustrack"]) {
      try { session.setActionHandler(action, null) } catch { /* unsupported */ }
    }
    session.metadata = null
    session.playbackState = "none"
  }

  #syncToggle() {
    if (!this.audio) return
    if (this.hasToggleTarget) this.toggleTarget.textContent = this.audio.paused ? this.playLabelValue : this.pauseLabelValue
    if (this.ownsMediaSession) navigator.mediaSession.playbackState = this.audio.paused ? "paused" : "playing"
  }
}
