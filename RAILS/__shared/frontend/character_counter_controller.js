import CharacterCounter from "@stimulus-components/character-counter"

// Upstream counts down only against maxlength. A product field with no hard
// limit counts up instead of displaying zero and logging a console error.
export default class extends CharacterCounter {
  get count() {
    const length = this._readableLength(this.inputTarget.value)

    if (this.hasCountdownValue && this.maxLength >= 0) {
      return Math.max(this.maxLength - length, 0)
    }

    return length
  }

  // A mounted Tiptap editor holds HTML, so value.length charged the writer for
  // "<p>" and "</strong>": a 500-character budget could read as spent at 460
  // typed characters. Count the text the writer wrote.
  _readableLength(raw) {
    if (!raw.includes("<")) return raw.length
    const doc = new DOMParser().parseFromString(raw, "text/html")
    return (doc.body.textContent || "").length
  }
}
