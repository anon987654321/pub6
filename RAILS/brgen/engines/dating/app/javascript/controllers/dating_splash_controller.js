import { Controller } from "@hotwired/stimulus"

// A swipe anywhere is the way in, so the heart must not wait for the
// css-doodle element to define itself; the light pass is an upgrade. The
// 4.6-second animation and its reduced-motion equivalent live in CSS.
let doodleLoad = null

function loadDoodle() {
  doodleLoad ??= import("css-doodle").catch(() => null)
  return doodleLoad
}

// Dating's first screen: "sveip for å begynne". A swipe in any direction, or the
// link itself, opens the deck; without script the link alone does.
export default class extends Controller {
  static values = { url: String }
  static targets = ["heart"]
  static SWIPE_DISTANCE = 48

  connect() {
    loadDoodle()
  }

  pointerDown(event) {
    if (event.isPrimary === false || (event.pointerType === "mouse" && event.button !== 0)) return
    this.origin = { x: event.clientX, y: event.clientY, id: event.pointerId }
  }

  pointerUp(event) {
    if (!this.origin || this.origin.id !== event.pointerId) return

    const travel = Math.hypot(event.clientX - this.origin.x, event.clientY - this.origin.y)
    this.origin = null
    if (travel >= this.constructor.SWIPE_DISTANCE) this.start()
  }

  pointerCancel() {
    this.origin = null
  }

  start() {
    window.Turbo ? window.Turbo.visit(this.urlValue) : window.location.assign(this.urlValue)
  }
}
