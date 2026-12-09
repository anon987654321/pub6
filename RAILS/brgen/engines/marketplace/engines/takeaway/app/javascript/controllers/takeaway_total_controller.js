import { Controller } from "@hotwired/stimulus"

// The running subtotal on the takeaway order form, and how far it is from the
// kitchen's minimum, redrawn as quantities change. The minimum used to be a
// chip at the top and a below_minimum error after submitting; now the diner
// sees "kr 40 more to reach the minimum" while choosing. The server still
// checks the minimum; this only says it earlier.
export default class extends Controller {
  static targets = ["quantity", "subtotal", "shortfall", "stepButton"]
  static values = { minimumCents: Number, subtotalTemplate: String, shortfallTemplate: String, reachedText: String,
    basketKey: String, restoreBasket: { type: Boolean, default: true }, clearBasket: Boolean }

  connect() {
    if (this.clearBasketValue) {
      this.clearBasket()
      return
    }

    this.stepButtonTargets.forEach(button => { button.hidden = false })
    if (this.restoreBasketValue) this.restore()
    else this.save()
    this.update()
  }

  // Only dish quantities survive navigation within this tab. Prices, stock
  // and the restaurant are checked again by the server when ordering.
  restore() {
    if (!this.hasBasketKeyValue) return

    try {
      const draft = JSON.parse(sessionStorage.getItem(this.basketKeyValue) || "null")
      const quantities = draft && draft.expiresAt > Date.now() ? draft.quantities : {}
      this.quantityTargets.forEach(input => {
        input.value = this.quantity(quantities?.[input.id])
      })
      if (draft && draft.expiresAt <= Date.now()) this.clearBasket()
    } catch {
      // Storage can be blocked or corrupt; the form still works.
    }
  }

  save() {
    if (!this.hasBasketKeyValue) return

    try {
      const quantities = Object.fromEntries(this.quantityTargets
        .map(input => [input.id, this.quantity(input.value)])
        .filter(([, count]) => count > 0))
      if (Object.keys(quantities).length === 0) this.clearBasket()
      else sessionStorage.setItem(this.basketKeyValue, JSON.stringify({
        quantities, expiresAt: Date.now() + 24 * 60 * 60 * 1000
      }))
    } catch {
      // A full or disabled store must not stop checkout.
    }
  }

  clearBasket() {
    if (!this.hasBasketKeyValue) return

    try { sessionStorage.removeItem(this.basketKeyValue) } catch {}
  }

  resetSnapshot() {
    this.restoreBasketValue = true
  }

  quantity(value) {
    const count = Number(value)
    return Number.isSafeInteger(count) && count > 0 ? count : 0
  }

  step(event) {
    const button = event.currentTarget
    const input = button.closest("[data-takeaway-quantity]").querySelector("input[type=number]")
    if (!input || input.disabled) return

    if (button.dataset.step === "up") input.stepUp()
    else input.stepDown()
    input.dispatchEvent(new Event("input", { bubbles: true }))
  }

  update(event) {
    if (event) this.save()
    const cents = this.quantityTargets.reduce((sum, input) => {
      const quantity = this.quantity(input.value)
      return sum + quantity * (parseInt(input.dataset.priceCents, 10) || 0)
    }, 0)
    this.subtotalTarget.textContent = this.subtotalTemplateValue.replace("%{amount}", this.money(cents))
    if (!this.hasShortfallTarget) return

    const missing = this.minimumCentsValue - cents
    this.shortfallTarget.textContent = missing > 0
      ? this.shortfallTemplateValue.replace("%{amount}", this.money(missing))
      : this.reachedTextValue
  }

  // Shared::MoneyDisplay's NOK shape: "kr 1 250" or "kr 12,50".
  money(cents) {
    const whole = Math.floor(cents / 100)
    const part = cents % 100
    const grouped = String(whole).replace(/\B(?=(\d{3})+(?!\d))/g, " ")
    return `kr ${part === 0 ? grouped : `${grouped},${String(part).padStart(2, "0")}`}`
  }
}
