// Radio Bergen audio, queue and media-session engine. Kept independent
// from WebGL so playback and spectrum analysis can evolve without owning the
// visual renderer.

import { publishVisual } from "shared/visual_field"

export const DEFAULT_TRACKS = [
  { title: "Microphone Master [Extended]", id: "9EGHwkDix78", artist: "J Dilla" },
  { title: "Sounds Like Love (Extended)", id: "jnP3tRG-LZs", artist: "J Dilla" },
  { title: "Searchin' (Instrumental)", id: "1XJLtZJ9Ook", artist: "Jay Dee Aka J Dilla" },
  { title: "Get It Together (Instrumental)", id: "t6T-Q6HMbEo", artist: "J-88 (Slum Village)" },
  { title: "Hustle (Instrumental Mix)", id: "zoGTC7uROZE", artist: "J Dilla" },
  { title: "Stupid Lies (Instrumental)", id: "7611GgbJAbM", artist: "J Dilla" },
  { title: "Fantastic (Instrumental)", id: "j0z_-7TfPeM", artist: "J Dilla" },
  { title: "Can I Be Me (Instrumental)", id: "Fo7WoYn_FEs", artist: "J Dilla" }
]

// The original Radio Bergen surface opens on Microphone Master and keeps one
// persistent warped tunnel through the whole eight-track set.
export const OPENING_TRACK_ID = "9EGHwkDix78"

// Preserve the supplied queue order when the legacy opener is absent.
export function initialTrackIndex(tracks, openingTrackId) {
  // A rights-cleared, hosted opener takes precedence over a remote reference.
  if (tracks[0]?.src) return 0
  const opener = tracks.findIndex((track) => track.id === openingTrackId)
  return opener >= 0 ? opener : 0
}

// FFT band edges as a fraction of the spectrum. 2048 bins over ~44.1kHz puts
// bass under ~250Hz, mids to ~2kHz, highs above — the split that makes a kick
// move the ring and a hat shimmer it.
const BAND_BASS = 0.012
const BAND_MID = 0.09

let youtubeAPI
function loadYouTubeAPI() {
  if (window.YT?.Player) return Promise.resolve(window.YT)
  if (!youtubeAPI) youtubeAPI = new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = "https://www.youtube.com/iframe_api"
    let attempts = 0
    const timer = setInterval(() => {
      if (window.YT?.Player) { clearInterval(timer); resolve(window.YT) }
      else if (++attempts >= 100) { clearInterval(timer); script.remove(); reject(new Error("YouTube unavailable")) }
    }, 100)
    script.onerror = () => { clearInterval(timer); script.remove(); reject(new Error("YouTube unavailable")) }
    document.head.append(script)
  }).catch(error => { youtubeAPI = null; throw error })
  return youtubeAPI
}

let soundcloudAPI
function loadSoundCloudAPI() {
  if (window.SC?.Widget) return Promise.resolve(window.SC)
  if (!soundcloudAPI) soundcloudAPI = new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = "https://w.soundcloud.com/player/api.js"
    const fail = () => {
      clearTimeout(timer)
      script.remove()
      reject(new Error("SoundCloud unavailable"))
    }
    const timer = setTimeout(fail, 10000)
    script.onload = () => {
      clearTimeout(timer)
      if (window.SC?.Widget) resolve(window.SC)
      else fail()
    }
    script.onerror = fail
    document.head.append(script)
  }).catch(error => { soundcloudAPI = null; throw error })
  return soundcloudAPI
}

export class AudioEngine {
  constructor({ iframe, trackDisplay, sourceCredit = null, tracks = DEFAULT_TRACKS }) {
    this.iframe = iframe
    this.trackDisplay = trackDisplay
    this.sourceCredit = sourceCredit
    this.tracks = tracks.length ? tracks : DEFAULT_TRACKS
    this.isPlaying = false
    this._requested = false
    this.currentTrack = initialTrackIndex(this.tracks, OPENING_TRACK_ID)
    this.userInteracted = false
    this.retryCount = 0
    this.maxRetries = 3
    this.bassInfluence = 1.0
    this.midInfluence = 0.8
    this.highInfluence = 0.6
    this.bassLevel = 0
    this.midLevel = 0
    this.highLevel = 0
    this.audioLevel = 0
    this.beat = 0
    this._previousBins = null
    this._previousBass = 0
    this.startTime = 0
    this.audio = null
    this.analyser = null
    this.bins = null
    this.#configureMediaSession()
  }

  #configureMediaSession() {
    if (!("mediaSession" in navigator)) return
    const actions = {
      play: () => {
        this.userInteracted = true
        this.allowOutside()
        this.start()
      },
      pause: () => this.stop(),
      nexttrack: () => { this.allowOutside(); this.nextTrack() },
      previoustrack: () => { this.allowOutside(); this.previousTrack() }
    }
    Object.entries(actions).forEach(([action, handler]) => {
      try {
        navigator.mediaSession.setActionHandler(action, handler)
      } catch {
        // Some browsers expose Media Session without every action.
      }
    })
  }

  #syncMediaSession() {
    if (!("mediaSession" in navigator)) return
    const track = this.tracks[this.currentTrack]
    if (!track) return
    const artwork = track.artwork ||
      document.querySelector('meta[property="og:image"]')?.content
    navigator.mediaSession.metadata = new MediaMetadata({
      title: this._soundTitle || track.title,
      artist: track.artist || "Radio Bergen",
      // A whyp.it track names where it lives, on the lock screen too.
      album: track.whyp_id ? "Radio Bergen · whyp.it" : "Radio Bergen",
      artwork: artwork ? [{ src: artwork }] : []
    })
    navigator.mediaSession.playbackState = this.isPlaying ? "playing" : "paused"
  }

  get currentIsLocal() {
    return Boolean(this.tracks[this.currentTrack]?.src)
  }

  // SoundCloud, YouTube and whyp.it are other companies' pages. None of them is
  // opened until the visitor presses play; loadCurrentTrack is the one gate.
  get outsideProvider() {
    const track = this.tracks[this.currentTrack]
    if (!track || track.src) return null
    return track.soundcloud_url ? "SoundCloud" : track.whyp_id ? "whyp.it" : "YouTube"
  }

  allowOutside() { this._outsideAllowed = true }

  get waitsForPress() { return Boolean(this.outsideProvider) && !this._outsideAllowed }

  start() {
    if (!this.userInteracted) return false
    this.retryCount = 0
    if (this.currentIsLocal && this.audioContext?.state === "suspended") this.audioContext.resume().catch(() => {})
    if (this.isPlaying) return true
    this._requested = true
    if (this.widget && this._playerReady) { this.widget.play(); return true }
    if (this.player && this._playerReady) { this.player.playVideo(); return true }
    if (this._loading) return true
    this.loadCurrentTrack()
    this.startTime = performance.now()
    return true
  }

  setUserInteracted() { this.userInteracted = true }

  // Built lazily and only once. An AudioContext created before a user gesture
  // starts suspended, and MediaElementSource can only be attached to an element
  // once — attaching per track throws InvalidStateError on the second one.
  #ensureAnalyser() {
    if (this.analyser) return true
    if (this._audioSource || this._analysisUnavailable) return false
    try {
      const Ctx = window.AudioContext || window.webkitAudioContext
      if (!Ctx || !this.audio) return false
      this.audioContext = new Ctx()
      const analyser = this.audioContext.createAnalyser()
      analyser.fftSize = 2048
      analyser.smoothingTimeConstant = 0.58
      analyser.connect(this.audioContext.destination)
      // Attach the media element last: an attached source cannot be attached
      // again. If analyser setup fails, keep the native playback path intact.
      this._audioSource = this.audioContext.createMediaElementSource(this.audio)
      try {
        this._audioSource.connect(analyser)
      } catch (error) {
        this._audioSource.connect(this.audioContext.destination)
        throw error
      }
      this.analyser = analyser
      this.bins = new Uint8Array(analyser.frequencyBinCount)
      return true
    } catch (error) {
      console.warn("radio_brgen_tunnel: analyser unavailable", error)
      this.analyser = null
      this._analysisUnavailable = true
      if (!this._audioSource) {
        this.audioContext?.close?.().catch(() => {})
        this.audioContext = null
      }
      return false
    }
  }

  #ensureAudioElement() {
    if (this.audio) return this.audio
    const el = document.createElement("audio")
    el.preload = "auto"
    el.crossOrigin = "anonymous"
    el.addEventListener("ended", () => { if (this._requested && this.currentIsLocal) this.nextTrack() })
    el.addEventListener("playing", () => { if (this._requested && this.currentIsLocal) this.#playing() })
    el.addEventListener("error", () => { if (this._requested && this.currentIsLocal && (this._loading || this.isPlaying)) this.#failed("Audio unavailable") })
    this.audio = el
    return el
  }

  loadCurrentTrack() {
    if (this.retryCount >= this.maxRetries) { this.stop(); this.updateTrackDisplay("Audio failed: tap to retry"); return }
    const track = this.tracks[this.currentTrack]
    if (!track) return
    if (this.waitsForPress) {
      this.stop()
      this.updateTrackDisplay()
      this.onWaiting?.()
      return
    }
    this.#clearEmbed()
    this._requested = true
    this.isPlaying = false
    this._previousBins = null
    this._previousBass = 0
    this.beat = 0
    this._loading = true
    this.startTime = performance.now()
    this.updateTrackDisplay("Loading")
    if (track.src) this.#loadLocal(track)
    else if (track.soundcloud_url) this.#loadSoundCloud(track)
    else if (track.whyp_id) this.#loadWhyp(track)
    else this.#loadYouTube(track)
  }

  #loadLocal(track) {
    // Silence the iframe first or the two sources overlap: the embed keeps
    // playing while an <audio> element starts on top of it.
    const generation = this._generation
    const el = this.#ensureAudioElement()
    el.src = track.src
    const play = () => {
      this.#ensureAnalyser()
      this.audioContext?.resume?.().catch(() => {})
      const p = el.play()
      if (p?.catch) {
        p.catch(() => {
          if (generation !== this._generation) return
          // Autoplay refused until a gesture; the controller's first-pointer
          // handler calls start() again, so this is not a failure state.
          this.isPlaying = false
          this._loading = false
          this.updateTrackDisplay("Tap play")
        })
      }
    }
    play()
  }

  #clearEmbed() {
    this._generation = (this._generation || 0) + 1
    this._playerReady = false
    clearTimeout(this._widgetReadyTimer)
    if (this.widget) {
      for (const event of this._widgetEvents || []) this.widget.unbind(event)
      this.widget.pause()
      this.widget = null
    }
    this._soundTitle = null
    if (this.player) {
      const frame = this.iframe.cloneNode(false)
      const parent = this.iframe.parentNode
      this.player.destroy()
      this.player = null
      frame.removeAttribute("src")
      parent?.append(frame)
      this.iframe = frame
    }
    this.iframe?.removeAttribute("src")
    if (this.iframe?.parentElement) this.iframe.parentElement.hidden = true
  }

  #playing() {
    this.isPlaying = true
    this._loading = false
    this.retryCount = 0
    this.updateTrackDisplay()
    this.#syncMediaSession()
  }

  #failed(note) {
    this.isPlaying = false
    this._loading = false
    this.retryCount += 1
    if (this.retryCount >= Math.min(this.maxRetries, this.tracks.length)) {
      this.stop()
      this.updateTrackDisplay(note + " · tap play or next")
      return
    }
    this.currentTrack = (this.currentTrack + 1) % this.tracks.length
    this.loadCurrentTrack()
  }

  #loadYouTube(track) {
    if (this.audio) this.audio.pause()
    const generation = this._generation
    const origin = encodeURIComponent(window.location.origin)
    this.iframe.parentElement.hidden = false
    this.iframe.src = `https://www.youtube.com/embed/${track.id}?enablejsapi=1&autoplay=1&controls=1&playsinline=1&rel=0&origin=${origin}`
    loadYouTubeAPI().then(YT => {
      if (generation !== this._generation) return
      this.player = new YT.Player(this.iframe, {
        events: {
          onReady: event => {
            if (generation !== this._generation) return
            this._playerReady = true
            this._loading = false
            this.updateTrackDisplay("Tap player if silent")
            event.target.playVideo()
          },
          onStateChange: event => {
            if (generation !== this._generation) return
            if (event.data === YT.PlayerState.PLAYING) this.#playing()
            else if (event.data === YT.PlayerState.ENDED) this.nextTrack()
            else {
              this.isPlaying = false
              this.#syncMediaSession()
            }
          },
          onAutoplayBlocked: () => {
            if (generation !== this._generation) return
            this._loading = false
            this.updateTrackDisplay("Tap player to listen")
          },
          onError: () => { if (generation === this._generation) this.#failed("Track unavailable") }
        }
      })
    }).catch(() => {
      if (generation !== this._generation) return
      this._loading = false
      this.updateTrackDisplay("Use the player to listen")
    })
  }

  #loadSoundCloud(track) {
    if (this.audio) this.audio.pause()
    const generation = this._generation
    const current = () => generation === this._generation && this._requested
    this.iframe.parentElement.hidden = false
    this.iframe.src = "https://w.soundcloud.com/player/?url=" + encodeURIComponent(track.soundcloud_url) +
      "&auto_play=true&show_comments=false&show_reposts=false&show_user=true&hide_related=true&visual=false"
    loadSoundCloudAPI().then(SC => {
      if (!current()) return
      const widget = this.widget = SC.Widget(this.iframe)
      const events = SC.Widget.Events
      this._widgetEvents = []
      this._widgetReadyTimer = setTimeout(() => {
        if (!current() || this._playerReady) return
        this._loading = false
        this.updateTrackDisplay("Use the SoundCloud player")
      }, 10000)
      const bind = (event, fn) => {
        this._widgetEvents.push(event)
        widget.bind(event, (...args) => { if (current()) fn(...args) })
      }
      bind(events.READY, () => {
        clearTimeout(this._widgetReadyTimer)
        this._playerReady = true
        this._loading = false
        this.updateTrackDisplay("Tap player if silent")
        widget.play()
      })
      bind(events.PLAY, () => {
        this.#playing()
        widget.getCurrentSound(sound => {
          if (!current() || !this.isPlaying || !sound) return
          this._soundTitle = sound.title || null
          this.updateTrackDisplay()
          this.#syncMediaSession()
        })
      })
      bind(events.PAUSE, () => {
        this.isPlaying = false
        this.#syncMediaSession()
      })
      // A user-profile widget owns its own multi-track queue.
      bind(events.FINISH, () => { this.isPlaying = false; this.#syncMediaSession() })
      bind(events.ERROR, () => {
        clearTimeout(this._widgetReadyTimer)
        this.isPlaying = false
        this._loading = false
        this.updateTrackDisplay("Track unavailable · use the player")
      })
    }).catch(() => {
      if (!current()) return
      this._loading = false
      this.updateTrackDisplay("Use the SoundCloud player")
    })
  }

  #loadWhyp(track) {
    if (this.audio) this.audio.pause()
    this.iframe.parentElement.hidden = false
    const id = encodeURIComponent(track.whyp_id)
    const token = encodeURIComponent(track.whyp_token ?? "")
    this.iframe.src = `https://whyp.it/embeds/track/${id}?token=${token}`
    // The provider exposes its own controls; no playback or spectrum is inferred.
    this._loading = false
    this.updateTrackDisplay("Use the player to listen")
  }

  previousTrack() {
    if (this.widget && this._playerReady) { this.widget.prev(); return }
    this.currentTrack = (this.currentTrack - 1 + this.tracks.length) % this.tracks.length
    this.retryCount = 0
    this.loadCurrentTrack()
    this.#syncMediaSession()
    this.publishTrack()
  }

  publishTrack() {
    const track = this.tracks[this.currentTrack]
    publishVisual("radio:track", {
      topology: "tunnel",
      mode: "radio:tunnel",
      activity: 0,
      arousal: 0,
      confidence: 0,
      beat: 0,
      name: track?.title || "radio"
    })
  }

  nextTrack() {
    if (this.widget && this._playerReady) { this.widget.next(); return }
    this.currentTrack = (this.currentTrack + 1) % this.tracks.length
    this.retryCount = 0
    this.loadCurrentTrack()
    this.#syncMediaSession()
    this.publishTrack()
  }

  getAudioData() {
    if (!this.isPlaying) {
      return { bass: 0, mid: 0, high: 0, average: 0, beat: 0, flux: 0 }
    }

    // Real spectrum when we are serving the file ourselves. The sine wave this
    // replaced was not a placeholder for a missing feature — it was the only
    // thing possible while every track was a cross-origin YouTube embed, which
    // is why the tunnel appeared to react to music it could not hear.
    if (this.currentIsLocal && this.analyser && this.bins && this.audioContext?.state === "running") {
      this.analyser.getByteFrequencyData(this.bins)
      const len = this.bins.length
      const bassEnd = Math.max(1, Math.floor(len * BAND_BASS))
      const midEnd = Math.max(bassEnd + 1, Math.floor(len * BAND_MID))
      let b = 0
      let m = 0
      let h = 0
      let flux = 0
      this._previousBins ||= new Uint8Array(len)
      for (let i = 0; i < len; i++) {
        const value = this.bins[i]
        flux += Math.max(0, value - this._previousBins[i])
        this._previousBins[i] = value
        if (i < bassEnd) b += value
        else if (i < midEnd) m += value
        else h += value
      }
      const bass = Math.min(1, (b / bassEnd / 255) * this.bassInfluence)
      const mid = Math.min(1, (m / (midEnd - bassEnd) / 255) * this.midInfluence)
      // Highs are quiet in absolute terms in most mixes, so a flat normalise
      // leaves the shimmer term permanently near zero.
      const high = Math.min(1, (h / (len - midEnd) / 255) * 2.6 * this.highInfluence)
      const average = (bass + mid + high) / 3
      const spectralFlux = Math.min(1, (flux / len / 255) * 5)
      const bassRise = Math.max(0, bass - this._previousBass)
      const transient = Math.min(1, Math.max(spectralFlux * 1.8, bassRise * 4.5))
      this.beat = Math.max(transient, this.beat * 0.72)
      this._previousBass = bass
      this.bassLevel = bass
      this.midLevel = mid
      this.highLevel = high
      this.audioLevel = average
      return { bass, mid, high, average, beat: this.beat, flux: spectralFlux }
    }

    // Confirmed playback can keep the organism awake, but is not a spectrum.
    return { bass: 0, mid: 0, high: 0, average: 0, beat: 0, flux: 0, externalPlaying: !this.currentIsLocal }
  }

  updateTrackDisplay(note = null) {
    if (!this.trackDisplay) return
    const track = this.tracks[this.currentTrack]
    if (!track) return
    this.trackDisplay.textContent = [`${track.artist} - ${this._soundTitle || track.title}`, note].filter(Boolean).join(" · ")
    this.#showSourceCredit(track)
  }

  // While a whyp.it track plays, a visible link to its page there: the music
  // is the operator's, hosted on whyp.it, and the player frame is off-screen,
  // so without this nothing on the page says where it can be followed.
  #showSourceCredit(track) {
    const credit = this.sourceCredit
    if (!credit) return

    credit.hidden = !track.whyp_id && !track.soundcloud_url
    if (track.soundcloud_url) { credit.textContent = "SoundCloud"; credit.href = track.soundcloud_url; return }
    if (!track.whyp_id) return
    credit.textContent = "whyp.it"

    const token = track.whyp_token ? `?token=${encodeURIComponent(track.whyp_token)}` : ""
    credit.href = `https://whyp.it/tracks/${encodeURIComponent(track.whyp_id)}${token}`
  }

  stop() {
    this._requested = false
    this.isPlaying = false
    this._loading = false
    this.beat = 0
    this.#clearEmbed()
    if (this.audio) this.audio.pause()
    this.updateTrackDisplay("Stopped")
    this.#syncMediaSession()
  }

  destroy() {
    this.stop()
    if (this.audio) {
      this.audio.removeAttribute("src")
      this.audio.load()
    }
    this.audioContext?.close?.().catch(() => {})
    if ("mediaSession" in navigator) {
      for (const action of ["play", "pause", "nexttrack", "previoustrack"]) {
        try { navigator.mediaSession.setActionHandler(action, null) } catch {}
      }
    }
  }
}

// The tunnel's ink, matched to the MASTER face on ai.brgen.no.
//
// Both surfaces are warm now. The face's receding points used to tint
// blue-violet and were changed to a warm ramp the same day this was; the rule
// that matters is that the two surfaces of one site agree, not which end of the
// spectrum they agree on. What is still forbidden here is what is forbidden
// there: hue must not encode depth. Depth drives brightness, and the hue ramp is
// a narrow warm one — ember at the far end, warm white at the near end — so the
// tunnel reads as one lit material rather than as a rainbow.
//
// Both ends are existing tokens rather than invented values, which is the same
// reason the old ink took brgen's --text instead of picking a grey: a second
// private copy of the palette drifts. The ember is design_tokens.yml
// luxury.light_danger #a7473b and the near tone is luxury.light_bg #f8f5f0, the
// warm paper amber is built on. Full-saturation ember only ever appears at
// INK_ALPHA_MIN over black, so the far end reads as a dark coal, not as a
// warning colour.
// The operator's palette and ring modes live in radio_brgen_modes.js.
// Far rings barely present, near rings solid — the 8%-to-full range the face
// works in, expressed 0..1.
