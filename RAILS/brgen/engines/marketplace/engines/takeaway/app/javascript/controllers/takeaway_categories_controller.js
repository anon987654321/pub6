import { Controller } from "@hotwired/stimulus"

// Mark the category in view without hijacking native anchor navigation.
export default class extends Controller {
  static targets = ["chip"]

  connect() {
    if (!("IntersectionObserver" in window)) return

    this.sections = new Map(this.chipTargets.map(chip => {
      const heading = document.getElementById(chip.hash.slice(1))
      return [heading?.closest("section"), chip]
    }).filter(([section]) => section))
    this.observer = new IntersectionObserver(entries => {
      const visible = entries.find(entry => entry.isIntersecting)
      if (visible) this.mark(this.sections.get(visible.target))
    }, { rootMargin: "-120px 0px -60% 0px" })
    this.sections.forEach((_chip, section) => this.observer.observe(section))
  }

  disconnect() {
    this.observer?.disconnect()
  }

  mark(current) {
    this.chipTargets.forEach(chip => {
      chip.classList.toggle("active", chip === current)
      if (chip === current) chip.setAttribute("aria-current", "location")
      else chip.removeAttribute("aria-current")
    })
  }
}
