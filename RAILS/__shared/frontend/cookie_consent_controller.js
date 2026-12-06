import { Controller } from "@hotwired/stimulus"
import { PURPOSES, readConsent, saveConsent } from "pub5/cookie_consent"

// The consent banner and its preferences panel. PURPOSES, the cookie format and
// the registrable-domain rule belong to pub5/cookie_consent; this controller
// only moves the reader's choice between the checkboxes and that store.
export default class extends Controller {
  static targets = [ "banner", "preferences", "analytics", "advertising" ]

  connect() {
    this.applyExistingChoices()
    if (!readConsent()) this.showBanner(false)
  }

  open() {
    this.applyExistingChoices()
    this.showBanner(true)
  }

  manage() {
    this.open()
  }

  showBanner(showPreferences) {
    this.bannerTarget.hidden = false
    this.preferencesTarget.hidden = !showPreferences
    if (showPreferences) this.preferencesTarget.querySelector("input")?.focus()
  }

  accept() {
    this.persist(PURPOSES)
  }

  reject() {
    this.persist([])
  }

  save() {
    const selected = []
    if (this.analyticsTarget.checked) selected.push("analytics")
    if (this.advertisingTarget.checked) selected.push("advertising")
    this.persist(selected)
  }

  applyExistingChoices() {
    const purposes = readConsent()?.purposes || []
    this.analyticsTarget.checked = purposes.includes("analytics")
    this.advertisingTarget.checked = purposes.includes("advertising")
  }

  persist(purposes) {
    saveConsent(purposes)
    this.bannerTarget.hidden = true
    this.preferencesTarget.hidden = true
  }
}
