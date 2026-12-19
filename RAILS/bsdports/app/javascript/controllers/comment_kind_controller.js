import { Controller } from "@hotwired/stimulus"

// The kind-first entry (posting-flows council, F8): the kind of submission is
// the first question, and the guidance under the box changes with it — a
// problem report wants the port, the version and the error excerpt; an
// announcement wants the release line. Typed structure raises contribution
// quality without adding an account wall.
export default class extends Controller {
  static targets = ["radio", "hint"]
  static values = { hints: Object }

  connect() {
    this.apply()
  }

  apply() {
    const chosen = this.radioTargets.find(radio => radio.checked)
    const kind = chosen ? chosen.value : "note"
    const hint = this.hintsValue[kind]
    if (hint && this.hasHintTarget) this.hintTarget.textContent = hint
  }
}
