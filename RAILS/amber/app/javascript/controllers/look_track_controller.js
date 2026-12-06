import { Controller } from "@hotwired/stimulus"

// A home look's track steps one slide at a time from the previous/next buttons
// beside it, and each button disables at its end so a press always moves
// something. A step lands on the next slide's start, where a native scroll
// would stop a few pixels in and leave the snap to settle nearby.
export default class extends Controller {
  static targets = ["track", "previous", "next", "steps"]

  connect() {
    if (this.hasStepsTarget) this.stepsTarget.hidden = false
    this.trackTarget.addEventListener("scroll", this.update, { passive: true })
    this.resize = new ResizeObserver(this.update)
    this.resize.observe(this.trackTarget)
    this.update()
  }

  disconnect() {
    this.trackTarget.removeEventListener("scroll", this.update)
    this.resize?.disconnect()
  }

  previous() { this.step(-1) }
  next() { this.step(1) }

  step(direction) {
    const swiper = this.application.getControllerForElementAndIdentifier(this.trackTarget, "carousel")?.swiper
    if (!swiper) return
    direction > 0 ? swiper.slideNext() : swiper.slidePrev()
  }

  update = () => {
    const track = this.trackTarget
    const end = track.scrollWidth - track.clientWidth
    if (this.hasPreviousTarget) this.previousTarget.disabled = track.scrollLeft <= 1
    if (this.hasNextTarget) this.nextTarget.disabled = track.scrollLeft >= end - 1
  }
}
