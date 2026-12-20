import { Controller } from "@hotwired/stimulus"
import { get, set, del } from "idb-keyval"

const STORE = "entries"
const QUEUE = "queue"

export default class extends Controller {
  static values = {
    key: String,
    resumeLabel: { type: String, default: "Draft restored" },
    discardLabel: { type: String, default: "Discard draft" },
  }

  connect() {
    this.saveTimer = null
    this.revision = 0
    this.pendingSave = Promise.resolve()
    this.onPageHide = () => this.flushDraft()
    this.onInput = this.scheduleSave.bind(this)
    this.onOnline = this.flushQueue.bind(this)
    this.onSubmit = this.handleSubmit.bind(this)
    this.onSubmitEnd = (event) => {
      if (event.detail?.success === true) {
        this.hideResumeChip()
        this.clearSubmitted()
      }
    }
    this.onQueued = () => this.clearSubmitted()
    this.element.addEventListener("input", this.onInput)
    this.element.addEventListener("change", this.onInput)
    this.element.addEventListener("submit", this.onSubmit)
    this.element.addEventListener("turbo:submit-end", this.onSubmitEnd)
    this.element.addEventListener("pub5:offline-queued", this.onQueued)
    window.addEventListener("pagehide", this.onPageHide)
    window.addEventListener("online", this.onOnline)
    this.restore()
  }

  disconnect() {
    this.element.removeEventListener("input", this.onInput)
    this.element.removeEventListener("change", this.onInput)
    this.element.removeEventListener("submit", this.onSubmit)
    this.element.removeEventListener("turbo:submit-end", this.onSubmitEnd)
    this.element.removeEventListener("pub5:offline-queued", this.onQueued)
    window.removeEventListener("online", this.onOnline)
    window.removeEventListener("pagehide", this.onPageHide)
    this.flushDraft()
  }

  cancelSave() {
    clearTimeout(this.saveTimer)
    this.saveTimer = null
  }

  flushDraft() {
    if (this.saveTimer == null) return this.pendingSave
    this.cancelSave()
    return this.save()
  }

  async handleSubmit(event) {
    const payload = this.snapshot()
    this.submittedRevision = this.revision
    this.cancelSave()
    const saved = this.save(payload)

    // The canonical PWA runtime owns offline submissions from marked forms.
    // A second queued POST here would replay the same draft twice.
    if (navigator.onLine || this.element.matches("form[data-pwa-offline]")) {
      await saved
      return
    }

    event.preventDefault()
    await saved
    await this.enqueue(payload)
    await this.registerSync()
  }

  scheduleSave() {
    this.revision += 1
    clearTimeout(this.saveTimer)
    this.saveTimer = setTimeout(() => this.flushDraft(), 150)
  }

  async restore() {
    const revision = this.revision
    try {
      const saved = await get(this.keyValue, STORE)
      if (!saved || revision !== this.revision) return
      this.applySnapshot(saved)
      this.showResumeChip()
    } catch (error) {
      console.warn("draft-store restore:", error)
    }
  }

  // The autosave already survives the magic-link roundtrip, the offline gap
  // and the accidental refresh; the chip makes the recovery visible and
  // gives it a one-click way out. A silent restore only means the poster
  // cannot tell restored text from their own last keystroke.
  showResumeChip() {
    if (typeof document === "undefined") return
    if (this.element.querySelector(".draft_resume_chip")) return

    const chip = document.createElement("div")
    chip.className = "draft_resume_chip"
    chip.setAttribute("role", "status")
    chip.textContent = this.resumeLabelValue
    const discard = document.createElement("button")
    discard.type = "button"
    discard.className = "draft_resume_discard"
    discard.textContent = this.discardLabelValue
    discard.addEventListener("click", () => this.discardDraft())
    chip.appendChild(discard)
    this.element.prepend(chip)
    this.resumeChip = chip
  }

  async discardDraft() {
    this.cancelSave()
    await this.pendingSave
    await del(this.keyValue, STORE)
    if (globalThis.window?.location) window.location.reload()
  }

  hideResumeChip() {
    if (this.resumeChip) this.resumeChip.remove()
    this.resumeChip = null
  }

  save(payload = this.snapshot()) {
    const key = this.keyValue
    this.pendingSave = this.pendingSave.then(() => set(key, payload, STORE))
      .catch(error => console.warn("draft-store save:", error))
    return this.pendingSave
  }

  clearSubmitted() {
    const revision = this.submittedRevision
    if (revision == null || revision !== this.revision) return this.pendingSave

    this.submittedRevision = null
    this.cancelSave()
    // An earlier save must finish first; a newer edit must never be erased.
    this.pendingSave = this.pendingSave.then(() => {
      if (revision === this.revision) return del(this.keyValue, STORE)
    }).catch(error => console.warn("draft-store clear:", error))
    return this.pendingSave
  }

  snapshot() {
    const fields = {}
    this.element.querySelectorAll("input, textarea, select").forEach(field => {
      if (!field.name || field.disabled || /^(file|password|submit|button|reset)$/i.test(field.type) ||
          /(?:^|[^a-z0-9])(?:password|password_confirmation|token|secret|api_key|private_key|otp|authenticity)(?:$|[^a-z0-9])/i.test(field.name)) return
      if (field.type === "checkbox") {
        fields[field.name] = field.checked ? "1" : "0"
        return
      }
      if (field.type === "radio") {
        if (field.checked) fields[field.name] = field.value
        return
      }
      fields[field.name] = field.value
    })
    return fields
  }

  applySnapshot(snapshot) {
    Object.entries(snapshot || {}).forEach(([name, value]) => {
      const fields = this.element.querySelectorAll(`[name="${CSS.escape(name)}"]`)
      fields.forEach(field => {
        if (field.type === "checkbox") field.checked = value === "1"
        else if (field.type === "radio") field.checked = field.value === value
        else field.value = value
      })
    })
  }

  async enqueue(payload) {
    const queue = (await get(this.keyValue, QUEUE)) || []
    queue.push({
      payload,
      queuedAt: Date.now(),
      action: this.element.action,
      method: this.element.method || "post",
      csrfToken: this.csrfToken()
    })
    await set(this.keyValue, queue, QUEUE)
  }

  async flushQueue() {
    const queue = (await get(this.keyValue, QUEUE)) || []
    if (!queue.length) return

    const remaining = []
    for (const entry of queue) {
      try {
        const response = await fetch(entry.action, {
          method: entry.method.toUpperCase(),
          credentials: "same-origin",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded;charset=UTF-8",
            "X-CSRF-Token": entry.csrfToken || ""
          },
          body: new URLSearchParams(entry.payload)
        })
        if (!response.ok) remaining.push(entry)
      } catch (_error) {
        remaining.push(entry)
      }
    }

    await set(this.keyValue, remaining, QUEUE)
    // A queued submission is not necessarily the newest local draft.
    if (!remaining.length) await del(this.keyValue, QUEUE)
  }

  async registerSync() {
    if (!("serviceWorker" in navigator) || !("SyncManager" in window)) return
    const reg = await navigator.serviceWorker.ready
    await reg.sync.register("draft-store").catch(() => {})
  }

  csrfToken() {
    return document.querySelector('meta[name="csrf-token"]')?.content || ""
  }
}
