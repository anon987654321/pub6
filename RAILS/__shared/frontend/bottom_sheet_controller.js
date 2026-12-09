import { Controller } from "@hotwired/stimulus"
import Haptics from "shared/haptics"
import { EXPRESSIVE_SPRING, prefersReducedMotion, releaseLevel, sampledVelocity, seededSamples, springMotion } from "shared/spring_physics"

// Three-level bottom sheet. The drag keeps its 1:4 travel coupling, its 80px
// commit thresholds and its immediate state writes; the release is where the
// gesture stops dying. The settle spring inherits the pointer's velocity
// (Material 3 Expressive default spatial spring, see spring_physics.js)
// instead of handing a resting element to the CSS transition, a pointer
// landing mid-settle adopts the spring's position and velocity and keeps
// dragging, and open/close while a settle is live retarget it from where it
// actually is. Idle keyboard open/close still go through sync() and the
// stylesheet transition. element.animate() sits above the stylesheet's
// prefers-reduced-motion reset, so the reduce guard lives here and snaps,
// as the reset does for CSS.

export default class extends Controller {
  static targets = ["sheet", "backdrop", "trigger"]
  static values = { level: { type: Number, default: 0 } }

  connect() {
    this.dragging = false
    this.startY = 0
    this.currentY = 0
    this.settle = null
    this.sync()
  }

  disconnect() {
    this.#cancelSettle()
    if (this.dragging) this.finishDrag()
    this.sync()
  }

  toggle() {
    if (this.levelValue >= 2) return this.close()
    if (this.settle) return this.#retargetSettle(this.levelValue + 1)
    this.levelValue += 1
    this.sync()
  }

  open() {
    if (this.settle) return this.#retargetSettle(2)
    this.levelValue = 2
    this.sync()
  }

  close() {
    if (this.dragging) this.finishDrag()
    if (this.settle) {
      const restoreFocus = this.sheetTarget.contains(document.activeElement)
      this.#retargetSettle(0)
      if (restoreFocus && this.hasTriggerTarget) this.triggerTarget.focus()
      return
    }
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
    sheet.inert = this.levelValue === 0
    sheet.style.transform = `translateY(${100 - (this.levelValue * 50)}%)`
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
    // Continue a live settle where it is: the drag starts from the spring's
    // current position, seeded with its velocity for the next release.
    const adopted = this.#adoptSettle()
    this.baseOffset = adopted ? adopted.offset : this.#offsetFor(this.levelValue)
    this.offset = this.baseOffset
    this.velocitySamples = adopted && Math.abs(adopted.velocity) >= 1 ? seededSamples(this.offset, adopted.velocity, event.timeStamp) : [{ t: event.timeStamp, x: this.offset }]
    this.sheetTarget.style.transform = `translateY(${this.offset}%)`
    this.sheetTarget.style.transition = "none"
    if (event.pointerId != null) this.sheetTarget.setPointerCapture?.(event.pointerId)
  }

  pointerMove(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return
    this.currentY = event.clientY ?? event.touches?.[0]?.clientY ?? 0
    this.offset = Math.max(0, Math.min(100, this.baseOffset + (this.currentY - this.startY) / 4))
    this.sheetTarget.style.transform = `translateY(${this.offset}%)`
    this.velocitySamples.push({ t: event.timeStamp, x: this.offset })
    if (this.velocitySamples.length > 12) this.velocitySamples.shift()
  }

  pointerUp(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return
    const delta = (event.clientY ?? this.currentY) - this.startY
    const endOffset = Math.max(0, Math.min(100, this.baseOffset + delta / 4))
    if (endOffset !== this.offset) this.velocitySamples.push({ t: event.timeStamp, x: endOffset })
    this.offset = endOffset
    const velocity = sampledVelocity(this.velocitySamples, event.timeStamp)
    const level = releaseLevel({ level: this.levelValue, delta, velocity })
    // A level-1 drag past 80px closed the sheet outright before, and that path
    // also returned focus; keep both without forking the settle path.
    const restoreFocus = level === 0 && this.levelValue > 0 &&
                         this.sheetTarget.contains(document.activeElement)
    this.finishDrag()
    this.#cancelSettle()
    this.levelValue = level
    this.#settle({ from: this.offset, velocity, announce: true })
    if (restoreFocus && this.hasTriggerTarget) this.triggerTarget.focus()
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

  #offsetFor(level) {
    return 100 - level * 50
  }

  // A target change while a settle is live springs from the spring's current
  // position and velocity — never a restart from rest. Same target: let it run.
  #retargetSettle(level) {
    if (this.settle.level === level) return
    const elapsed = performance.now() - this.settle.startedAt
    const from = this.settle.motion.offsetAt(elapsed)
    const velocity = this.settle.motion.velocityAt(elapsed)
    this.#cancelSettle()
    this.levelValue = level
    this.#settle({ from, velocity })
  }

  #settle({ from, velocity, announce = false }) {
    const sheet = this.sheetTarget
    if (!sheet) return
    if (prefersReducedMotion() || typeof sheet.animate !== "function") {
      this.sync()
      if (announce) Haptics.pulse(8)
      return
    }
    const to = this.#offsetFor(this.levelValue)
    const motion = springMotion({ from, to, velocity, spring: EXPRESSIVE_SPRING })
    if (motion.durationMs === 0) {
      this.sync()
      if (announce) Haptics.pulse(8)
      return
    }
    // Keep a closing sheet visible until the spring ends; remove it from
    // keyboard interaction immediately. The inline target is committed beneath
    // the animation to avoid a second CSS transition when it finishes.
    sheet.style.transition = "none"
    sheet.style.visibility = "visible"
    this.sync()
    sheet.inert = this.levelValue === 0
    const settle = { motion, startedAt: performance.now(), level: this.levelValue }
    settle.animation = sheet.animate(
      { transform: motion.keyframes().map((offset) => `translateY(${offset}%)`) },
      { duration: motion.durationMs, easing: "linear" },
    )
    this.settle = settle
    settle.animation.onfinish = () => {
      if (this.settle !== settle) return
      this.settle = null
      this.sync()
      sheet.style.visibility = ""
      sheet.style.transition = ""
      // Settle feedback, once, only where a hand released the sheet.
      if (announce) Haptics.pulse(8)
    }
  }

  #adoptSettle() {
    if (!this.settle) return null
    const elapsed = performance.now() - this.settle.startedAt
    const adopted = {
      offset: this.settle.motion.offsetAt(elapsed),
      velocity: this.settle.motion.velocityAt(elapsed),
    }
    this.#cancelSettle()
    return adopted
  }

  #cancelSettle() {
    if (!this.settle) return
    const animation = this.settle.animation
    this.settle = null
    animation.onfinish = null
    animation.cancel()
    this.sheetTarget.style.visibility = ""
    this.sheetTarget.style.transition = ""
  }
}
