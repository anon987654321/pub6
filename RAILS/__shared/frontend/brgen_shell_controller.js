// Arrow-key movement through the nav bar and the standalone-PWA chrome, as a
// Stimulus controller: lifecycle follows connect()/disconnect().
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["navSections"]

  connect() {
    this.onNavKeydown = this.onNavKeydown.bind(this)

    if (this.hasNavSectionsTarget) {
      this.navSectionsTarget.addEventListener("keydown", this.onNavKeydown)
    }

    this.syncStandaloneMode()
  }

  disconnect() {
    if (this.hasNavSectionsTarget) {
      this.navSectionsTarget.removeEventListener("keydown", this.onNavKeydown)
    }
  }

  // Walks .nav_link, not [role="tab"]: these entries navigate and control no
  // tabpanel, so tabIndex stays as it is and every link remains a tab stop.
  onNavKeydown(event) {
    const links = Array.from(this.navSectionsTarget.querySelectorAll(".nav_link"))
    const current = links.indexOf(document.activeElement)
    if (current < 0) return
    let next = current
    if (event.key === "ArrowRight" || event.key === "ArrowDown") next = (current + 1) % links.length
    else if (event.key === "ArrowLeft" || event.key === "ArrowUp") next = (current - 1 + links.length) % links.length
    else if (event.key === "Home") next = 0
    else if (event.key === "End") next = links.length - 1
    else return
    event.preventDefault()
    links[next].focus()
  }

  syncStandaloneMode() {
    const standalone = window.matchMedia("(display-mode: standalone)").matches
    const mode = standalone ? "standalone" : "browser"
    // <html> is the root Stimulus observes, and re-setting an attribute to its
    // current value still queues a mutation record; nearby_chat_controller
    // turned exactly that into an unbreakable MutationObserver loop.
    if (document.documentElement.dataset.displayMode !== mode) {
      document.documentElement.dataset.displayMode = mode
    }
    document.querySelectorAll("nav").forEach((nav) => nav.classList.toggle("nav-visible", standalone))
  }
}
