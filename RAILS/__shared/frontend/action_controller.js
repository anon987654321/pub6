// X-style action controller for brgen subapps
// Handles optimistic updates for likes, reposts, saves, votes etc.
// Matches x.com interaction patterns (hover accent, live counts)

import { Controller } from "@hotwired/stimulus"
import Haptics from "pub5/haptics"

export default class extends Controller {
  static targets = ["count"]
  static values = {
    url: String,
    count: Number,
    activeClass: { type: String, default: "active" },
    param: { type: String, default: "" },
    paramKey: { type: String, default: "vote[value]" },
    // shared/_action_bar writes targetGid and kind; Shared::ReactionsController
    // requires target_gid, so both must be declared and posted.
    targetGid: { type: String, default: "" },
    kind: { type: String, default: "" },
    errorMessage: { type: String, default: "That action could not be saved. Please try again." }
  }

  connect() {
    this.originalCount = this.countValue ?? 0
  }

  press(event) {
    if (event?.button != null && event.button !== 0) return
    if (this.element.matches(":disabled, [aria-disabled='true']")) return
    this.element.classList.add("interaction-stateful")
    this.element.dataset.interactionState = "pressed"
    Haptics.pulse(8)
  }

  toggle(event) {
    event.preventDefault()
    const button = event.currentTarget || this.element
    const wasActive = button.classList.contains(this.activeClassValue)
    const previousCount = this.countValue

    button.classList.toggle(this.activeClassValue, !wasActive)
    this._applyCount(wasActive ? -1 : 1)

    if (!this.urlValue) {
      if (button.dataset.interactionState === "pressed") button.dataset.interactionState = "idle"
      return
    }

    this.element.classList.add("interaction-stateful")
    this.element.dataset.interactionState = "working"
    this.element.setAttribute("aria-busy", "true")

    fetch(this.urlValue, this._postInit())
      .then(response => (response.ok ? this._succeeded(button) : this._failed(button, wasActive, previousCount)))
      .catch(() => this._failed(button, wasActive, previousCount))
  }

  _postInit() {
    const headers = {
      "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || "",
      "Accept": "text/vnd.turbo-stream.html, application/json"
    }
    const body = new URLSearchParams()
    if (this.paramValue) body.append(this.paramKeyValue, this.paramValue)
    if (this.targetGidValue) body.append("target_gid", this.targetGidValue)
    if (this.kindValue) body.append("kind", this.kindValue)

    const init = { method: "POST", headers, credentials: "same-origin" }
    if (body.toString()) {
      headers["Content-Type"] = "application/x-www-form-urlencoded"
      init.body = body.toString()
    }
    return init
  }

  _applyCount(delta) {
    if (!this.hasCountTarget) return
    this.countValue = (this.countValue ?? 0) + delta
    this.countTarget.textContent = this.countValue
  }

  _succeeded(button) {
    button.dataset.interactionState = "confirmed"
    button.removeAttribute("aria-busy")
    Haptics.pulse([12, 30, 12])
    window.setTimeout(() => {
      if (button.dataset.interactionState === "confirmed") {
        button.dataset.interactionState = "idle"
      }
    }, 260)
  }

  _failed(button, wasActive, previousCount) {
    this._rollback(button, wasActive, previousCount)
    button.dataset.interactionState = "error"
    button.removeAttribute("aria-busy")
    this._notify(this.errorMessageValue)
    window.setTimeout(() => {
      if (button.dataset.interactionState === "error") {
        button.dataset.interactionState = "idle"
      }
    }, 400)
  }

  _rollback(button, wasActive, previousCount) {
    button.classList.toggle(this.activeClassValue, wasActive)
    if (!this.hasCountTarget) return
    this.countValue = previousCount
    this.countTarget.textContent = previousCount
  }

  _notify(message) {
    const stack = document.querySelector(".toast-stack") || this._createToastStack()
    const toast = document.createElement("div")
    toast.className = "toast"
    toast.dataset.variant = "error"
    toast.setAttribute("role", "alert")
    toast.setAttribute("aria-live", "assertive")
    toast.dataset.controller = "toast"
    toast.dataset.toastDelayValue = "4000"
    toast.setAttribute("data-turbo-temporary", "")
    toast.textContent = message
    stack.append(toast)
  }

  _createToastStack() {
    const stack = document.createElement("div")
    stack.className = "toast-stack"
    document.body.append(stack)
    return stack
  }
}
