import { Controller } from "@hotwired/stimulus"
import lightGallery from "lightgallery"

// The picker's preview empties and refills as photos are removed, added or
// replaced by a burst, so the gallery is built with the first thumbnail,
// refreshed when the set changes and torn down with the last one. An empty
// gallery is not inert: it renders its own strip inside the form, so building
// it before there is anything to show would leave that strip on the page.
//
// Each thumbnail carries its object URL in data-src, and media-picker revokes
// and reissues those URLs on every render, which is why the refresh follows
// the render rather than the first paint.
export default class extends Controller {
  connect() {
    this.sync = () => this.#sync()
    this.element.addEventListener("media-picker:preview", this.sync)
    this.#sync()
  }

  disconnect() {
    this.element.removeEventListener("media-picker:preview", this.sync)
    this.#teardown()
  }

  #sync() {
    const items = this.element.querySelectorAll("img.media_picker_thumb").length
    if (!items) return this.#teardown()
    if (!this.gallery) {
      this.gallery = lightGallery(this.element, { selector: "img.media_picker_thumb" })
      return
    }
    this.gallery.refresh()
  }

  #teardown() {
    this.gallery?.destroy()
    this.gallery = null
  }
}
