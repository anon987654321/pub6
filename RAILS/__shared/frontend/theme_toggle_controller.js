import { Controller } from "@hotwired/stimulus"

// Three states, in this order: system (nothing stored, html carries no
// data-theme, so prefers-color-scheme decides), light, dark. A two-state
// switch could pick a theme but never give the choice back to the device.
//
// An app whose server writes its own theme passes it as the default. There
// the device has no vote, so there is no system state to return to: the
// toggle swaps light and dark, starting from the stored choice or the
// default, and never removes the theme the server wrote. Removing it on
// connect showed every new visitor one palette and then another.
const NEXT = { system: "light", light: "dark", dark: "system" }

export default class extends Controller {
  static values = {
    storageKey: { type: String, default: "pub4-theme" },
    labels: { type: Object, default: {} },
    default: { type: String, default: "" },
  }

  connect() {
    const theme = this.#storedTheme()
    this.#applyTheme(theme)
    this.#label(theme)
  }

  cycle() {
    const current = this.#storedTheme()
    const theme = this.defaultValue ? (current === "dark" ? "light" : "dark") : NEXT[current]
    this.#store(theme)
    this.#applyTheme(theme)
    this.#label(theme)
  }

  #storedTheme() {
    try {
      const value = localStorage.getItem(this.storageKeyValue)
      if (value === "light" || value === "dark") return value
    } catch (_error) {
      // Private mode: fall through to the default.
    }
    return this.defaultValue || "system"
  }

  #store(theme) {
    try {
      if (theme === "system") localStorage.removeItem(this.storageKeyValue)
      else localStorage.setItem(this.storageKeyValue, theme)
    } catch (_error) {
      // Ignore quota or privacy-mode failures.
    }
  }

  #applyTheme(theme) {
    if (theme === "system") delete document.documentElement.dataset.theme
    else document.documentElement.dataset.theme = theme
  }

  #label(theme) {
    const label = this.labelsValue[theme]
    if (!label) return
    this.element.setAttribute("aria-label", label)
    this.element.title = label
  }
}
