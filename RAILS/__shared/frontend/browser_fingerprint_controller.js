import { Controller } from "@hotwired/stimulus"

// A per-visitor digest the server matches across sessions. Best effort: a
// browser without crypto.subtle, or an offline page, must not break the page,
// so the failed POST is dropped rather than retried.
export default class extends Controller {
  static values = { url: String }

  connect() {
    if (!this.urlValue) return
    this.storeFingerprint().catch(() => {})
  }

  async storeFingerprint() {
    const raw = [
      navigator.userAgent,
      navigator.language,
      screen.width,
      screen.height,
      new Date().getTimezoneOffset()
    ].join("|")

    const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(raw))
    const fingerprint = Array.from(new Uint8Array(digest))
      .map((byte) => byte.toString(16).padStart(2, "0"))
      .join("")

    await fetch(this.urlValue, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": this.csrfToken()
      },
      body: JSON.stringify({ fingerprint })
    })
  }

  csrfToken() {
    return document.querySelector("meta[name='csrf-token']")?.content || ""
  }
}
