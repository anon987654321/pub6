import { Controller } from "@hotwired/stimulus"

// A phone's camera app takes one frame per shutter, so the burst is the page's
// job. The corner camera opens a rear-camera stream in a <dialog>; its shutter
// takes `frames` stills `interval` milliseconds apart and hands each one to the
// gallery input. That input's change event renders the preview and compresses
// the set, and its upload is what WardrobeMediaJob grades photo by photo.
//
// Without a camera API — a desktop browser, or a page served over plain HTTP —
// the corner camera hands off to media-picker's file input instead, so the
// button still does something rather than opening an empty overlay.
export default class extends Controller {
  static targets = ["dialog", "video", "count"]
  static values = {
    frames: { type: Number, default: 5 },
    interval: { type: Number, default: 350 },
    facing: { type: String, default: "environment" },
    input: { type: String, default: "#item_photos" },
    countLabel: { type: String, default: "%{count} taken" }
  }

  connect() {
    this.stream = null
    this.shooting = false
    this.opening = false
    this.generation = 0
    this.taken = 0
    this.backdropTap = (event) => this.#backdropTap(event)
    this.dialogTarget?.addEventListener?.("click", this.backdropTap)
  }

  disconnect() {
    this.dialogTarget?.removeEventListener?.("click", this.backdropTap)
    this.#release()
  }

  get supported() {
    return Boolean(globalThis.navigator?.mediaDevices?.getUserMedia)
  }

  async open(event) {
    event?.preventDefault()
    if (!this.supported) return this.#fallback()
    if (this.dialogTarget.open || this.opening) return

    this.opening = true
    const generation = ++this.generation
    try {
      const stream = await globalThis.navigator.mediaDevices.getUserMedia({
        video: { facingMode: this.facingValue },
        audio: false
      })
      if (generation !== this.generation) {
        stream.getTracks().forEach(track => track.stop())
        return
      }
      this.stream = stream
      this.videoTarget.srcObject = stream
      await this.videoTarget.play?.()
      if (generation === this.generation) this.dialogTarget.showModal()
    } catch {
      if (generation === this.generation) {
        this.#release()
        this.#fallback()
      }
    } finally {
      if (generation === this.generation) this.opening = false
    }
  }

  // One shutter press is the whole burst. A second press while the first is
  // still running is ignored rather than interleaving two sets.
  async burst(event) {
    event?.preventDefault()
    if (!this.supported || this.shooting) return

    this.shooting = true
    const generation = this.generation
    try {
      const frames = Math.max(1, Math.min(12, this.framesValue))
      const taken = []
      for (let index = 0; index < frames; index += 1) {
        if (generation !== this.generation) return
        const frame = await this.#frame()
        if (generation !== this.generation) return
        if (!frame) break
        taken.push(frame)
        if (index < frames - 1) await new Promise(resolve => setTimeout(resolve, this.intervalValue))
      }
      if (generation === this.generation) this.#add(taken)
    } finally {
      if (generation === this.generation) this.shooting = false
    }
  }

  close(event) {
    event?.preventDefault()
    if (this.dialogTarget.open) this.dialogTarget.close()
    this.#release()
  }

  closed() {
    this.#release()
  }

  // A modal dialog's backdrop is part of the dialog's own box, so a click that
  // lands outside its rectangle is a click on the backdrop. On a phone that tap
  // is how people put a camera away; the closedby attribute only reaches
  // browsers new enough to know it, and this covers the rest.
  #backdropTap(event) {
    if (event.target !== this.dialogTarget) return
    const rect = this.dialogTarget.getBoundingClientRect?.()
    if (!rect) return
    const outside = event.clientX < rect.left || event.clientX > rect.right ||
                    event.clientY < rect.top || event.clientY > rect.bottom
    if (outside) this.close(event)
  }

  // The gallery input is the one input that uploads; adding to it and letting
  // its change event run keeps preview, reorder and compression in one owner.
  #add(files) {
    if (!files.length) return
    const input = this.element.querySelector(this.inputValue) || globalThis.document.querySelector(this.inputValue)
    if (!input) return

    const transfer = new DataTransfer()
    Array.from(input.files || []).concat(files).forEach(file => transfer.items.add(file))
    input.files = transfer.files
    input.dispatchEvent(new Event("change", { bubbles: true }))

    this.taken += files.length
    if (this.hasCountTarget) {
      this.countTarget.textContent = this.countLabelValue.replace("%{count}", String(this.taken))
    }
  }

  async #frame() {
    const video = this.videoTarget
    if (!video.videoWidth || !video.videoHeight) return null

    const canvas = globalThis.document.createElement("canvas")
    canvas.width = video.videoWidth
    canvas.height = video.videoHeight
    canvas.getContext("2d").drawImage(video, 0, 0, canvas.width, canvas.height)

    const blob = await new Promise(resolve => canvas.toBlob(resolve, "image/jpeg", 0.92))
    if (!blob) return null
    this.frameCount = (this.frameCount || 0) + 1
    return new File([ blob ], `burst-${Date.now()}-${this.frameCount}.jpg`, { type: "image/jpeg" })
  }

  #release() {
    this.generation += 1
    this.opening = false
    this.shooting = false
    this.stream?.getTracks?.().forEach(track => track.stop())
    this.stream = null
    if (this.hasVideoTarget) this.videoTarget.srcObject = null
  }

  #fallback() {
    const picker = this.application?.getControllerForElementAndIdentifier?.(this.element, "media-picker")
    picker?.takePhoto?.()
  }
}
