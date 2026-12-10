import { Controller } from "@hotwired/stimulus"

// The copied notice comes from the view (data-share-copied-value, rendered with
// t()), and only the label target changes, so the icon beside it stays.
export default class extends Controller {
  static targets = ["label"]
  static values = { title: String, url: String, copied: String }

  async share() {
    const payload = { title: this.titleValue, url: this.urlValue || location.href }

    if (window.webkit?.messageHandlers?.pub5Share) {
      window.webkit.messageHandlers.pub5Share.postMessage(payload)
      return
    }

    if (navigator.share) {
      await navigator.share(payload).catch(() => {})
      return
    }

    await this.copy()
  }

  // "Copy link" asks for the clipboard, never the share sheet.
  async copy() {
    const session = this.copySession
    await navigator.clipboard.writeText(this.urlValue || location.href)
    if (session !== this.copySession || !this.hasLabelTarget || !this.copiedValue) return

    // Repeated copies extend the notice without replacing the original label.
    if (this.copyTimer) clearTimeout(this.copyTimer)
    else this.originalLabel = this.labelTarget.textContent
    this.labelTarget.textContent = this.copiedValue
    this.copyTimer = setTimeout(() => this.resetCopyNotice(), 1800)
  }

  disconnect() {
    this.copySession = Symbol()
    this.resetCopyNotice()
  }

  resetCopyNotice() {
    if (!this.copyTimer) return

    clearTimeout(this.copyTimer)
    this.copyTimer = null
    if (this.hasLabelTarget) this.labelTarget.textContent = this.originalLabel
  }
}
