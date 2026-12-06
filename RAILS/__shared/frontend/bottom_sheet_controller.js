import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["sheet", "backdrop", "trigger"]
  static values = { level: { type: Number, default: 0 } }

  connect() {
    this.dragging = false
    this.startY = 0
    this.currentY = 0
    this.sync()
  }

  toggle() {
    if (this.levelValue >= 2) return this.close()
    this.levelValue += 1
    this.sync()
  }

  open() {
    this.levelValue = 2
    this.sync()
  }

  close() {
    if (this.dragging) this.finishDrag()
    if (!this.levelValue) { this.sync(); return }
    const restoreFocus = this.sheetTarget.contains(document.activeElement)
    this.levelValue = 0
    this.sync()
    if (restoreFocus && this.hasTriggerTarget) this.triggerTarget.focus()
  }

  sync() {
    const sheet = this.sheetTarget
    if (!sheet) return
    sheet.dataset.level = String(this.levelValue)
    sheet.style.transform = `translateY(${this.restingOffset()}%)`
    if (this.hasBackdropTarget) {
      this.backdropTarget.dataset.open = this.levelValue > 0 ? "1" : "0"
    }
    // The trigger never reported its state, so a screen reader announced
    // "More, button" identically whether the sheet was open or shut. The closed
    // sheet is now visibility: hidden, out of the tree entirely, so this is the
    // only thing that says which way it is.
    if (this.hasTriggerTarget) {
      this.triggerTarget.setAttribute("aria-expanded", this.levelValue > 0 ? "true" : "false")
    }
  }

  pointerDown(event) {
    // Interactive content and native scrolling must keep their own pointer.
    if (this.dragging || event.isPrimary === false || (event.button != null && event.button !== 0) ||
        event.target.closest("a, button, input, textarea, select, summary, label")) return
    this.dragging = true
    this.pointerId = event.pointerId
    this.startY = event.clientY ?? event.touches?.[0]?.clientY ?? 0
    this.currentY = this.startY
    this.sheetTarget.style.transition = "none"
    if (event.pointerId != null) this.sheetTarget.setPointerCapture?.(event.pointerId)
  }

  pointerMove(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return
    this.currentY = event.clientY ?? event.touches?.[0]?.clientY ?? 0
    this.sheetTarget.style.transform = `translateY(${this.restingOffset() + ((this.currentY - this.startY) / 4)}%)`
  }

  pointerUp(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return
    const delta = (event.clientY ?? this.currentY) - this.startY
    this.finishDrag()
    if (delta > 80 && this.levelValue === 1) return this.close()
    if (delta > 80) this.levelValue = Math.max(0, this.levelValue - 1)
    else if (delta < -80) this.levelValue = Math.min(2, this.levelValue + 1)
    this.sync()
  }

  pointerCancel(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return
    this.finishDrag()
    this.sync()
  }

  finishDrag() {
    this.dragging = false
    this.sheetTarget.style.transition = ""
    if (this.pointerId != null && this.sheetTarget.hasPointerCapture?.(this.pointerId)) {
      this.sheetTarget.releasePointerCapture(this.pointerId)
    }
    this.pointerId = null
  }

  // Level 0 is fully shut, level 1 half raised, level 2 fully open.
  restingOffset() {
    return 100 - (this.levelValue * 50)
  }
}
