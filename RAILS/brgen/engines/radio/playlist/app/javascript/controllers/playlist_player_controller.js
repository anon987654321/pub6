import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "audio", "waveform", "scrub", "scrubFill", "playBtn", "playIcon",
    "currentTime", "duration", "title", "artist", "artwork", "queueItem", "embed",
    "commentForm", "commentInput", "commentsList", "status"
  ]

  static values = {
    src: String,
    embed: String,
    title: String,
    artist: String,
    artwork: String,
    trackId: String,
    peaks: { type: Array, default: [] },
    waveformLabel: String,
    noWaveformLabel: String,
    color: { type: String, default: "#00d4ff" },
    comments: { type: Array, default: [] },
    trackComments: { type: Object, default: {} },
    showArtwork: { type: Boolean, default: true },
    compact: { type: Boolean, default: false },
    untitledLabel: String,
    unknownArtistLabel: String,
    // Every word the player writes after the first click, in the page's locale.
    playLabel: { type: String, default: "Play" },
    pauseLabel: { type: String, default: "Pause" },
    openLabel: { type: String, default: "Open" },
    commentAtLabel: { type: String, default: "Comment at %{time}" },
    commentFailedLabel: { type: String, default: "Could not save the comment." },
    commentPromptLabel: { type: String, default: "Comment at this time…" },
    positionLabel: { type: String, default: "%{current} of %{total}" },
    fallbackTitleLabel: { type: String, default: "brgen playlist" },
    bufferingLabel: { type: String, default: "Buffering…" },
    loadErrorLabel: { type: String, default: "Could not load this track." },
    playRefusedLabel: { type: String, default: "Press play to start." }
  }

  #resizeWaveform

  connect() {
    this.playing = false
    this.peaks = this.#validPeaks(this.peaksValue)
    this.#resizeWaveform = () => this.#tick()
    window.addEventListener("resize", this.#resizeWaveform)

    if (this.hasAudioTarget) {
      this.audioListeners = new AbortController()
      const audio = this.audioTarget
      const listen = (name, handler) => audio.addEventListener(name, handler, { signal: this.audioListeners.signal })
      listen("timeupdate", () => this.#tick())
      listen("loadedmetadata", () => this.#tick())
      listen("ended", () => this.#onEnded())
      listen("play", () => {
        document.getElementById("playlist-dock")?.dispatchEvent(new CustomEvent("playlist-dock:release"))
        this.#setupMediaSession()
        this.#recordListen()
        this.#syncPlayButton()
      })
      listen("pause", () => {
        this.#syncPlayButton()
        if ("mediaSession" in navigator && this.ownsMediaSession) navigator.mediaSession.playbackState = "paused"
      })
      // A dead source or a slow network used to leave the button saying Pause
      // over silence. The status line says what is happening instead.
      listen("waiting", () => this.#setStatus(this.bufferingLabelValue))
      // stalled also fires while enough is buffered to keep playing; only a
      // player short of data is buffering.
      listen("stalled", () => {
        if (this.audioTarget.readyState < 3) this.#setStatus(this.bufferingLabelValue)
      })
      listen("canplay", () => {
        if (this.hasStatusTarget && this.statusTarget.textContent === this.bufferingLabelValue) this.#setStatus("")
      })
      listen("playing", () => this.#setStatus(""))
      listen("error", () => this.#onError())
      // A source that failed while the page loaded, before this listener.
      if (this.audioTarget.error) this.#onError()
    }
    // A playing track survives the page change: before Turbo swaps the page,
    // the audio element moves into the permanent dock (playlist/shared/_dock).
    this.boundHandOff = event => this.#handOff(event)
    document.addEventListener("turbo:before-render", this.boundHandOff)

    // A track that plays in its own frame has an empty src, and setting that on
    // the audio element is a failed load: the player said so over a track that worked.
    if (this.srcValue && this.hasAudioTarget && !this.audioTarget.src) {
      this.audioTarget.src = this.srcValue
    }

    this.#drawWaveform(0)
    this.#tick()

    if (!this.showArtworkValue && this.hasArtworkTarget) {
      const wrap = this.artworkTarget.closest(".playlist_artwork_wrap")
      if (wrap) wrap.style.display = "none"
      else this.artworkTarget.hidden = true
    }
    if (this.compactValue) {
      this.element.classList.add("is_compact")
    }
  }

  disconnect() {
    window.removeEventListener("resize", this.#resizeWaveform)
    document.removeEventListener("turbo:before-render", this.boundHandOff)
    this.audioListeners?.abort()
    this.#releaseMediaSession()
  }

  #handOff(event) {
    if (!event.detail?.newBody?.querySelector("#playlist-dock")) return
    if (!this.hasAudioTarget || this.audioTarget.paused) return
    const dock = document.getElementById("playlist-dock")
    if (!dock) return
    const audio = this.audioTarget
    this.audioListeners?.abort()
    this.#releaseMediaSession()
    dock.dispatchEvent(new CustomEvent("playlist-dock:adopt", {
      detail: { audio, title: this.titleValue, artist: this.artistValue, artwork: this.artworkValue }
    }))
  }

  toggle() {
    if (this.hasEmbedTarget && !this.embedTarget.hidden) {
      this.embedTarget.focus()
      return
    }
    if (!this.hasAudioTarget || !this.audioTarget.getAttribute("src")) return
    if (this.audioTarget.paused) {
      this.#play()
    } else {
      this.audioTarget.pause()
      this.playing = false
    }
    this.#syncPlayButton()
  }

  // Stop is not pause. Pause leaves the needle where it was; stop returns to the
  // start, which is the distinction the two buttons exist to express.
  stop() {
    if (!this.hasAudioTarget) return
    this.audioTarget.pause()
    this.audioTarget.currentTime = 0
    this.playing = false
    this.#syncPlayButton()
    this.#tick()
  }

  previous() {
    this.#step(-1)
  }

  next() {
    this.#step(1)
  }

  // Volume from a range input, 0..1. Kept off the audio element's own default so
  // a muted-by-slider state survives a track change, which #step triggers.
  setVolume(event) {
    const value = Math.min(1, Math.max(0, Number(event.currentTarget.value)))
    this.volume = value
    if (this.hasAudioTarget) this.audioTarget.volume = value
  }

  // Walk the queue by delta and hand the neighbouring row to load(), rather than
  // reimplementing what load() already does with the row's data-*-param
  // attributes. Wraps at both ends: a transport bar with a dead button at the
  // last track is the shape this repo has been removing all day.
  #step(delta) {
    if (!this.hasQueueItemTarget) return
    const items = this.queueItemTargets
    if (!items.length) return

    const current = items.findIndex((el) => el.classList.contains("is_active"))
    const from = current >= 0 ? current : 0
    const target = items[(from + delta + items.length) % items.length]
    if (!target) return

    // load() already starts playback and moves is-active; calling play() here
    // too would be a second start on the same element.
    this.load({ currentTarget: target })
  }

  scrub(event) {
    if (!this.hasAudioTarget || !this.audioTarget.duration) return
    const rect = this.scrubTarget.getBoundingClientRect()
    const ratio = Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width))
    this.audioTarget.currentTime = ratio * this.audioTarget.duration
    this.#tick()
  }

  // The scrubber carried role="slider" with aria-valuemin/max/now and no way to
  // reach or move it from a keyboard: a control that announces itself to a screen
  // reader as a slider and then does not behave like one is worse than an
  // unlabelled div, because the label is a promise. role="slider" obliges arrow
  // keys, Home and End — this is that half.
  //
  // Written against currentTime rather than the aria value, so the audio element
  // stays the single source of position and #tick keeps aria-valuenow honest.
  scrubKey(event) {
    if (!this.hasAudioTarget || !this.audioTarget.duration) return

    const duration = this.audioTarget.duration
    const step = event.shiftKey ? duration / 10 : 5
    let next = null

    switch (event.key) {
      case "ArrowRight":
      case "ArrowUp":
        next = this.audioTarget.currentTime + step
        break
      case "ArrowLeft":
      case "ArrowDown":
        next = this.audioTarget.currentTime - step
        break
      case "Home":
        next = 0
        break
      case "End":
        next = duration
        break
      case " ":
      case "Enter":
        this.toggle()
        event.preventDefault()
        return
      default:
        return
    }

    this.audioTarget.currentTime = Math.min(duration, Math.max(0, next))
    this.#tick()
    // Arrow keys scroll the page by default, which is the opposite of seeking.
    event.preventDefault()
  }

  waveformScrub(event) {
    if (!this.hasAudioTarget || !this.audioTarget.duration) return
    const rect = this.waveformTarget.getBoundingClientRect()
    const ratio = Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width))
    this.audioTarget.currentTime = ratio * this.audioTarget.duration
    this.#tick()
  }

  seekToComment(event) {
    if (!this.hasAudioTarget || !this.audioTarget.duration) return
    const time = parseFloat(event.currentTarget.dataset.time) || 0
    this.audioTarget.currentTime = time
    this.#tick()
  }

  addComment() {
    if (!this.hasCommentFormTarget || !this.hasAudioTarget) return
    this.pendingCommentTime = this.audioTarget.currentTime ?? 0
    this.commentFormTarget.hidden = false
    this.commentInputTarget.focus()
    const at = this.#formatTime(this.pendingCommentTime)
    this.commentInputTarget.placeholder = this.commentAtLabelValue.replace("%{time}", at)
  }

  // The box closes only once the comment is kept: a refused one leaves the
  // words in it, and the status line says so.
  async submitComment() {
    if (!this.hasCommentInputTarget || this.pendingCommentTime == null) return
    const body = this.commentInputTarget.value.trim()
    const trackId = this.trackIdValue
    if (!body || !trackId) return

    try {
      const response = await this.#post("/timestamped_comments", { track_id: trackId, body, timestamp: this.pendingCommentTime })
      if (!response.ok) throw new Error(`comment answered ${response.status}`)
      const comment = await response.json()
      this.cancelComment()
      if (this.trackIdValue !== trackId) return
      this.commentsValue = [...this.commentsValue, comment].sort((a, b) => a.time - b.time)
      this.#refreshCommentsList()
      this.#tick()
    } catch {
      this.#setStatus(this.commentFailedLabelValue)
    }
  }

  cancelComment() {
    if (this.hasCommentFormTarget) {
      this.commentFormTarget.hidden = true
      this.commentInputTarget.value = ''
      this.commentInputTarget.placeholder = this.commentPromptLabelValue
    }
    this.pendingCommentTime = null
  }

  load(event) {
    const item = event.currentTarget
    const src = item.dataset.playlistPlayerSrcParam
    const embed = item.dataset.playlistPlayerEmbedParam
    const title = item.dataset.playlistPlayerTitleParam
    const artist = item.dataset.playlistPlayerArtistParam
    const artwork = item.dataset.playlistPlayerArtworkParam
    const trackId = item.dataset.playlistPlayerTrackIdParam
    const commentsJson = item.dataset.playlistPlayerCommentsParam
    if (!src && !embed) return

    this.srcValue = src
    this.embedValue = embed ?? ""
    this.titleValue = title ?? ""
    this.artistValue = artist ?? ""
    this.artworkValue = artwork ?? ""
    this.trackIdValue = trackId ?? ""
    if (commentsJson) {
      try { this.commentsValue = JSON.parse(commentsJson) } catch (e) { /* keep */ }
    }
    try { this.peaks = this.#validPeaks(JSON.parse(item.dataset.playlistPlayerPeaksParam || "[]")) } catch { this.peaks = [] }

    if (src && this.hasAudioTarget) {
      this.audioTarget.src = src
      // Carry the slider's volume across the track change; without this a
      // listener who turned it down gets full volume on the next track.
      if (typeof this.volume === "number") this.audioTarget.volume = this.volume
      this.#setStatus("")
      this.#play()
    } else if (this.hasAudioTarget) {
      this.audioTarget.pause()
      this.audioTarget.removeAttribute("src")
      this.audioTarget.load()
      this.#releaseMediaSession()
      this.playing = false
    }

    if (this.hasEmbedTarget) {
      if (embed) this.embedTarget.src = embed
      else this.embedTarget.removeAttribute("src")
      this.embedTarget.hidden = !embed
      this.element.classList.toggle("is_external", !!embed)
    }

    if (this.hasTitleTarget) this.titleTarget.textContent = title || this.untitledLabelValue
    if (this.hasArtistTarget) this.artistTarget.textContent = artist || this.unknownArtistLabelValue
    if (this.hasArtworkTarget && artwork) {
      this.artworkTarget.src = artwork
      this.artworkTarget.alt = title ?? ""
      this.artworkTarget.hidden = false
    } else if (this.hasArtworkTarget) {
      this.artworkTarget.hidden = true
    }

    this.queueItemTargets.forEach(el => {
      el.classList.toggle("is_active", el === item)
    })

    this.#syncPlayButton()
    this.#drawWaveform(0)
    this.#tick()
    this.#refreshCommentsList()
  }

  // Media Session: lock-screen / headphone / car controls + now-playing metadata.
  // Table stakes for audio on a phone — the player was fully custom but never
  // registered with the OS. Skip buttons walk the same queue as the transport bar.
  #setupMediaSession() {
    if (!("mediaSession" in navigator) || !this.hasAudioTarget) return
    const audio = this.audioTarget
    const handlers = {
      play: () => audio.play(),
      pause: () => audio.pause(),
      seekbackward: (d) => { audio.currentTime = Math.max(0, audio.currentTime - (d.seekOffset || 10)) },
      seekforward: (d) => { audio.currentTime = Math.min(audio.duration || 0, audio.currentTime + (d.seekOffset || 10)) },
      seekto: (d) => { if (d.seekTime != null) audio.currentTime = d.seekTime },
      nexttrack: () => this.next(),
      previoustrack: () => this.previous(),
    }
    for (const [action, fn] of Object.entries(handlers)) {
      try { navigator.mediaSession.setActionHandler(action, fn) } catch (e) { /* unsupported */ }
    }
    this.ownsMediaSession = true
    navigator.mediaSession.playbackState = "playing"
    this.#updateMediaMetadata()
  }

  #releaseMediaSession() {
    if (!this.ownsMediaSession || !("mediaSession" in navigator)) return
    this.ownsMediaSession = false
    for (const action of ["play", "pause", "seekbackward", "seekforward", "seekto", "nexttrack", "previoustrack"]) {
      try { navigator.mediaSession.setActionHandler(action, null) } catch { /* unsupported */ }
    }
    navigator.mediaSession.metadata = null
    navigator.mediaSession.playbackState = "none"
  }

  #updateMediaMetadata() {
    if (!("mediaSession" in navigator) || !window.MediaMetadata) return
    navigator.mediaSession.metadata = new window.MediaMetadata({
      title: this.titleValue || this.fallbackTitleLabelValue,
      artist: this.artistValue || "brgen",
      album: "brgen",
      artwork: this.artworkValue ? [{ src: this.artworkValue, sizes: "512x512", type: "image/jpeg" }] : [],
    })
  }

  // play() returns a promise that rejects when the browser refuses autoplay
  // or the source cannot be played. Uncaught, the button kept saying Pause.
  #play() {
    this.playing = true
    // Keep the dock playing until the new audio emits a successful play event.
    const audio = this.audioTarget
    const started = audio.play()
    if (!started?.catch) return
    started.catch((error) => {
      if (!this.hasAudioTarget || this.audioTarget !== audio) return
      this.playing = false
      this.#syncPlayButton()
      if (error?.name === "NotAllowedError") this.#setStatus(this.playRefusedLabelValue)
      else this.#onError()
    })
  }

  #onError() {
    this.playing = false
    if (this.hasAudioTarget && !this.audioTarget.paused) this.audioTarget.pause()
    this.#setStatus(this.loadErrorLabelValue)
    this.#syncPlayButton()
  }

  #setStatus(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text
  }

  #tick() {
    const audio = this.hasAudioTarget ? this.audioTarget : null
    const duration = audio?.duration ?? 0
    const current = audio?.currentTime ?? 0
    const ratio = duration ? current / duration : 0

    if (this.hasCurrentTimeTarget) this.currentTimeTarget.textContent = this.#formatTime(current)
    if (this.hasDurationTarget) this.durationTarget.textContent = this.#formatTime(duration)
    if (this.hasScrubFillTarget) this.scrubFillTarget.style.width = `${ratio * 100}%`
    if (this.hasScrubTarget) this.#syncScrubValue(current, duration)
    this.#drawWaveform(ratio)
    this.#syncPlayButton()
  }

  // The slider speaks seconds, so a screen reader hears where the needle is.
  #syncScrubValue(current, duration) {
    const total = Number.isFinite(duration) ? duration : 0
    this.scrubTarget.setAttribute("aria-valuemax", String(Math.round(total)))
    this.scrubTarget.setAttribute("aria-valuenow", String(Math.round(current)))
    const text = this.positionLabelValue.replace("%{current}", this.#formatTime(current))
    this.scrubTarget.setAttribute("aria-valuetext", text.replace("%{total}", this.#formatTime(total)))
  }

  #onEnded() {
    this.playing = false
    this.#syncPlayButton()
    const activeIndex = this.queueItemTargets.findIndex(el => el.classList.contains("is_active"))
    const next = this.queueItemTargets[activeIndex + 1]
    if (next) next.click()
  }

  #syncPlayButton() {
    // The bottom transport bar's button carries both glyphs and swaps them by
    // class, because the footer button below is driven by textContent and the
    // two cannot share a target without one erasing the other's markup.
    if (this.hasPlayIconTarget) {
      const playing = this.hasAudioTarget && !this.audioTarget.paused
      this.playIconTarget.classList.toggle("is_playing", playing)
      this.playIconTarget.setAttribute("aria-pressed", playing ? "true" : "false")
    }
    if (!this.hasPlayBtnTarget) return
    const embedded = this.hasEmbedTarget && !this.embedTarget.hidden
    this.playBtnTarget.disabled = !embedded && (!this.hasAudioTarget || !this.audioTarget.getAttribute("src"))
    if (embedded) {
      this.playBtnTarget.setAttribute("aria-pressed", "false")
      this.playBtnTarget.textContent = this.openLabelValue
      return
    }
    const paused = !this.hasAudioTarget || this.audioTarget.paused
    this.playBtnTarget.setAttribute("aria-pressed", paused ? "false" : "true")
    this.playBtnTarget.textContent = paused ? this.playLabelValue : this.pauseLabelValue
  }

  #drawWaveform(progress = 0) {
    if (!this.hasWaveformTarget) return
    const canvas = this.waveformTarget
    const ctx = canvas.getContext("2d")
    const dpr = window.devicePixelRatio || 1
    const width = canvas.clientWidth
    const height = canvas.clientHeight
    if (!width || !height) return

    canvas.width = Math.floor(width * dpr)
    canvas.height = Math.floor(height * dpr)
    // Draw on the backing-pixel grid; the stored audio envelope is never animated.
    const rect = (x, y, w, h) => {
      const left = Math.round(x * dpr), top = Math.round(y * dpr)
      const right = Math.round((x + w) * dpr), bottom = Math.round((y + h) * dpr)
      if (right > left && bottom > top) ctx.fillRect(left, top, right - left, bottom - top)
    }
    ctx.clearRect(0, 0, canvas.width, canvas.height)

    const bars = this.peaks.length
    canvas.setAttribute("aria-label", bars ? this.waveformLabelValue : this.noWaveformLabelValue)
    if (bars) {
      const gap = Math.min(2, width / (bars * 3))
      const barWidth = (width - gap * (bars - 1)) / bars
      this.peaks.forEach((peak, index) => {
        const barHeight = Math.max(1, peak * height * 0.88)
        const x = index * (barWidth + gap)
        const y = (height - barHeight) / 2
        ctx.fillStyle = index < progress * bars ? this.colorValue : "rgba(255, 255, 255, 0.18)"
        rect(x, y, barWidth, barHeight)
      })
    } else {
      // No decoded waveform: show a progress rail, not fabricated amplitude.
      ctx.fillStyle = "rgba(255, 255, 255, 0.18)"
      rect(0, height / 2, width, 2)
      ctx.fillStyle = this.colorValue
      rect(0, height / 2, width * progress, 2)
    }

    // Draw timestamped comment markers
    if (this.commentsValue?.length > 0 && this.audioTarget?.duration) {
      const duration = this.audioTarget.duration
      ctx.fillStyle = "#ffeb3b"
      this.commentsValue.forEach(comment => {
        const time = comment.time ?? 0
        if (time >= 0 && time <= duration) {
          const x = Math.min(width - 2, time / duration * width)
          rect(x, 0, 2, height)
        }
      })
    }
  }

  #validPeaks(values) {
    if (!Array.isArray(values) || values.length > 96) return []
    return values.every(peak => Number.isFinite(peak) && peak >= 0 && peak <= 1) ? values : []
  }

  #formatTime(seconds) {
    if (!Number.isFinite(seconds)) return "0:00"
    const whole = Math.floor(seconds)
    const min = Math.floor(whole / 60)
    const sec = whole % 60
    return `${min}:${String(sec).padStart(2, "0")}`
  }

  // One listen per track loaded, not per page: the queue, next() and
  // auto-advance all change trackIdValue, and a replay inside the server's
  // window is not counted twice.
  #recordListen() {
    const trackId = this.trackIdValue
    if (!trackId || trackId === this.listenedTrackId) return
    this.listenedTrackId = trackId
    this.#post("/listens", { track_id: trackId }).catch(() => { /* silent for public/embeds */ })
  }

  #post(path, body) {
    const token = document.querySelector('meta[name="csrf-token"]')?.content
    return fetch(path, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": token || "",
        "Accept": "application/json"
      },
      body: JSON.stringify(body)
    })
  }

  #refreshCommentsList() {
    if (!this.hasCommentsListTarget) return
    const list = this.commentsListTarget
    // Clear previous dynamic children (keep h3)
    Array.from(list.querySelectorAll(".playlist_comment")).forEach(el => el.remove())
    const h3 = list.querySelector("h3")
    ;(this.commentsValue || []).forEach(c => {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "playlist_comment"
      button.dataset.time = c.time ?? 0
      button.setAttribute("data-action", "click->playlist-player#seekToComment")
      const time = document.createElement("span")
      time.className = "time"
      time.textContent = this.#formatTime(c.time || 0)
      const text = document.createElement("span")
      text.className = "text"
      text.textContent = c.text || ""
      button.append(time, " ", text)
      list.appendChild(button)
    })
  }
}
