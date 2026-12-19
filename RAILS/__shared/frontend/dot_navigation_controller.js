import { Controller } from "@hotwired/stimulus"
import DotNavigation from "shared/dot_navigation"

export default class extends Controller {
  connect() { this.navigation = new DotNavigation(this.element) }
  disconnect() { this.navigation.disconnect() }
}
