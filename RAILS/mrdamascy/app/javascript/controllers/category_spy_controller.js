import { Controller } from "@hotwired/stimulus"

// Menu chips: the chip of the section in view carries aria-current, so the
// sticky chip row shows where the reader is (and scrolls that chip into
// sight). A section counts as in view while it crosses the band just under
// the sticky bars.
export default class extends Controller {
  static targets = ["chip"]

  connect() {
    this.observer = new IntersectionObserver((entries) => this.seen(entries), {
      rootMargin: "-120px 0px -60% 0px",
    })
    this.chipTargets
      .map((chip) => this.sectionId(chip))
      .filter(Boolean)
      .forEach((id) => {
        const section = document.getElementById(id)
        if (section) this.observer.observe(section)
      })
  }

  disconnect() {
    this.observer.disconnect()
  }

  // A fast scroll crosses the band with several sections at once; the one
  // nearest the top of the band is where the reader is.
  seen(entries) {
    const [topmost] = entries
      .filter((entry) => entry.isIntersecting)
      .sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top)
    if (topmost) this.mark(topmost.target.id)
  }

  mark(id) {
    this.chipTargets.forEach((chip) => {
      if (this.sectionId(chip) !== id) {
        chip.removeAttribute("aria-current")
        return
      }
      if (chip.getAttribute("aria-current") === "true") return

      chip.setAttribute("aria-current", "true")
      chip.scrollIntoView?.({ block: "nearest", inline: "nearest" })
    })
  }

  sectionId(chip) {
    const href = chip.getAttribute("href")
    return href?.startsWith("#") ? href.slice(1) : null
  }
}
