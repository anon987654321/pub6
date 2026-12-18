import { Controller } from "@hotwired/stimulus"
import { compressImage, MAX_EDGE, QUALITY } from "shared/image_compression"

export default class extends Controller {
  static targets = ["input", "camera", "preview", "filters", "presets", "guidance"]
  static values = {
    coverLabel: { type: String, default: "Cover" },
    removeLabel: { type: String, default: "Remove" },
    moveLabel: { type: String, default: "Move photo" },
    guidanceKey: { type: String, default: "pub4-photo-guidance" },
    maxEdge: { type: Number, default: MAX_EDGE },
    quality: { type: Number, default: QUALITY }
  }

  connect() {
    this.objectUrls = []
    this.dragIndex = null
    this.selectionRevision = 0
    // Files this picker already re-encoded: removing or moving one dispatches
    // change, and a second pass would only re-encode the re-encoding.
    this.compressed = new WeakSet()
    this.#restoreGuidance()
  }

  disconnect() {
    this.selectionRevision++
    this.element.removeAttribute("aria-busy")
    this.#clearObjectUrls()
  }

  trigger() {
    this.inputTarget.click()
  }

  // A phone opens its camera for the camera input (capture="environment"),
  // which carries no name and so uploads nothing itself: each photo it takes
  // joins the files already picked in the gallery input, which uploads them.
  takePhoto() {
    if (this.hasCameraTarget) this.cameraTarget.click()
  }

  async capture(event) {
    const taken = Array.from(event?.target?.files || [])
    if (!taken.length) return

    const transfer = new DataTransfer()
    Array.from(this.inputTarget.files || []).concat(taken).forEach((file) => transfer.items.add(file))
    event.target.value = ""
    this.inputTarget.files = transfer.files
    this.#renderPreview(transfer.files)
    await this.#compress(transfer.files)
  }

  async pick(event) {
    const files = event?.target?.files || this.inputTarget.files
    this.#renderPreview(files)
    await this.#compress(files)
  }

  dragover(event) {
    event.preventDefault()
    this.element.classList.add("is_dragging")
  }

  dragleave() {
    this.element.classList.remove("is_dragging")
  }

  drop(event) {
    event.preventDefault()
    this.element.classList.remove("is_dragging")
    const accepted = Array.from(event.dataTransfer.files).filter((file) => file.type.startsWith("image/"))
    const transfer = new DataTransfer()
    accepted.forEach((file) => transfer.items.add(file))
    this.inputTarget.files = transfer.files
    this.#renderPreview(transfer.files)
    this.#compress(transfer.files)
  }

  // The preview shows at once from the picked files; the re-encoded ones replace
  // them in the input before the direct upload reads it on submit. The form is
  // marked busy meanwhile, and a submit that wins the race uploads the originals.
  async #compress(files) {
    // Only the newest selection may replace the upload input. A slow decode
    // must not resurrect a removed photo or undo a new selection or reorder.
    const revision = ++this.selectionRevision
    const picked = Array.from(files || [])
    if (!picked.some((file) => !this.compressed.has(file))) {
      this.element.removeAttribute("aria-busy")
      return
    }

    this.element.setAttribute("aria-busy", "true")
    try {
      const options = { maxEdge: this.maxEdgeValue, quality: this.qualityValue }
      const results = await Promise.all(picked.map((file) => this.compressed.has(file) ? file : compressImage(file, options)))
      if (revision !== this.selectionRevision) return
      results.forEach((file) => this.compressed.add(file))
      if (results.every((file, index) => file === picked[index])) return

      const transfer = new DataTransfer()
      results.forEach((file) => transfer.items.add(file))
      this.inputTarget.files = transfer.files
    } finally {
      if (revision === this.selectionRevision) this.element.removeAttribute("aria-busy")
    }
  }

  // Photo-look presets belong to a photo. Shown once there is one, hidden again
  // when the last thumbnail is removed.
  dismissGuidance(event) {
    event?.preventDefault()
    if (this.hasGuidanceTarget) this.guidanceTarget.hidden = true
    try { localStorage.setItem(this.guidanceKeyValue, "1") } catch (_) {}
  }

  #restoreGuidance() {
    if (!this.hasGuidanceTarget) return
    try {
      this.guidanceTarget.hidden = localStorage.getItem(this.guidanceKeyValue) === "1"
    } catch (_) {}
  }

  #syncPresets(hasImages) {
    if (!this.hasPresetsTarget) return

    this.presetsTarget.toggleAttribute("hidden", !hasImages)
  }

  #renderPreview(files) {
    this.#clearObjectUrls()
    if (!this.hasPreviewTarget) return
    if (!files?.length) {
      this.previewTarget.innerHTML = ""
      this.#syncPresets(false)
      this.#announcePreview()
      return
    }
    this.previewTarget.innerHTML = ""
    this.#syncPresets(Array.from(files).some((file) => file.type.startsWith("image/")))

    Array.from(files).slice(0, 6).forEach((file, index) => {
      if (!file.type.startsWith("image/")) return

      const wrap = document.createElement("div")
      wrap.className = "media_thumb"
      wrap.draggable = true
      wrap.dataset.index = index
      wrap.addEventListener("dragstart", () => { this.dragIndex = index })
      wrap.addEventListener("dragend", () => { this.dragIndex = null })
      wrap.addEventListener("dragover", (event) => event.preventDefault())
      wrap.addEventListener("drop", (event) => {
        // An external file drop belongs to the picker, not a reorder.
        if (this.dragIndex == null) return
        event.preventDefault()
        event.stopPropagation()
        this.element.classList.remove("is_dragging")
        const from = this.dragIndex
        this.dragIndex = null
        this.#moveFile(from, index)
      })

      const img = document.createElement("img")
      img.alt = file.name
      img.className = "media_picker_thumb"

      const url = URL.createObjectURL(file)
      this.objectUrls.push(url)
      img.src = url
      // The lightbox reads data-src; src is what the grid shows.
      img.dataset.src = url

      const controls = document.createElement("div")
      controls.className = "media_thumb_controls"

      if (index === 0) {
        const cover = document.createElement("span")
        cover.className = "media_thumb_cover"
        cover.textContent = this.coverLabelValue
        controls.appendChild(cover)
      }

      const move = document.createElement("button")
      move.type = "button"
      move.className = "media_thumb_move"
      move.textContent = index === 0 ? "→" : "←"
      move.setAttribute("aria-label", `${this.moveLabelValue}: ${file.name}`)
      move.addEventListener("click", () => this.#moveFile(index, index === 0 ? Math.min(index + 1, files.length - 1) : index - 1))

      const remove = document.createElement("button")
      remove.type = "button"
      remove.className = "media_thumb_rm"
      remove.textContent = "✕"
      remove.setAttribute("aria-label", `${this.removeLabelValue} ${file.name}`)
      remove.addEventListener("click", () => this.#removeFile(index))

      controls.append(move, remove)
      wrap.append(img, controls)
      this.previewTarget.appendChild(wrap)
    })

    this.#announcePreview()
  }

  // The thumbnails exist and carry fresh object URLs only now, so anything
  // holding them — the lightbox — is told after the render, not before it.
  #announcePreview() {
    this.previewTarget.dispatchEvent(new CustomEvent("media-picker:preview", { bubbles: true }))
  }

  #moveFile(from, to) {
    const files = Array.from(this.inputTarget.files || [])
    if (from == null || to == null || from === to || !files[from] || !files[to]) return
    const file = files.splice(from, 1)[0]
    files.splice(to, 0, file)

    const transfer = new DataTransfer()
    files.forEach(candidate => transfer.items.add(candidate))
    this.inputTarget.files = transfer.files
    this.#renderPreview(transfer.files)
    this.#compress(transfer.files)
  }

  #removeFile(index) {
    const transfer = new DataTransfer()
    Array.from(this.inputTarget.files).forEach((file, fileIndex) => {
      if (fileIndex !== index) transfer.items.add(file)
    })
    this.inputTarget.files = transfer.files
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))
  }

  #clearObjectUrls() {
    this.objectUrls.forEach((url) => URL.revokeObjectURL(url))
    this.objectUrls = []
  }
}
