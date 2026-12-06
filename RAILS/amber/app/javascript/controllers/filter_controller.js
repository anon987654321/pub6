import { Controller } from "@hotwired/stimulus"

// Submits the wardrobe's category select on change; the server filters, so
// infinite scroll appends pages of the same category.
export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }
}
