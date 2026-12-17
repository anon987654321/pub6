import CharacterCounter from "@stimulus-components/character-counter"

// The upstream countdown mode assumes the controlled input has maxlength.
// Fall back to a conventional count when a product field intentionally has no
// hard limit, instead of displaying zero and logging an error to the console.
export default class extends CharacterCounter {
  // quiet: the count stays out of the way until fifty characters are left.
  // budget names a limit the field itself does not enforce.
  static values = { countdown: Boolean, quiet: Boolean, budget: Number }

  update() {
    super.update()
    if (!this.quietValue) return
    const limit = this.maxLength >= 0 ? this.maxLength : this.budgetValue
    const line = this.counterTarget.closest(".char_counter") || this.counterTarget
    line.hidden = !limit || limit - this._readableLength(this.inputTarget.value) > 50
  }

  get count() {
    const length = this._readableLength(this.inputTarget.value)

    if (this.hasCountdownValue && this.maxLength >= 0) {
      return Math.max(this.maxLength - length, 0)
    }

    return length
  }

  // The controlled field holds Tiptap's HTML wherever an editor is mounted on
  // it, so value.length counted "<p>" and "</strong>" against the writer: a
  // 500-character budget could read as spent at 460 typed characters, and the
  // countdown hit zero while the box still looked half empty. Count the text.
  _readableLength(raw) {
    if (!raw.includes("<")) return raw.length
    const doc = new DOMParser().parseFromString(raw, "text/html")
    return (doc.body.textContent || "").length
  }
}
