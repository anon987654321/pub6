import { Controller } from "@hotwired/stimulus"
import lightGallery from "lightgallery"

// The picker's preview empties and refills as photos are removed, added or
// replaced by a burst, so the gallery is built once over the thumbnails and
// refreshed whenever the picker re-renders the set. Each thumbnail carries its
// object URL in data-src; media-picker revokes and reissues those URLs on every
// render, which is why the refresh has to follow the render rather than the
// first paint. lightGallery owns the zoom, the swipe and the counter.
export default class extends Controller {
  connect() {
    this.gallery = lightGallery(this.element, { selector: "img.media_picker_thumb" })
    this.refresh = () => this.gallery?.refresh()
    this.element.addEventListener("media-picker:preview", this.refresh)
  }

  disconnect() {
    this.element.removeEventListener("media-picker:preview", this.refresh)
    this.gallery?.destroy()
    this.gallery = null
  }
}
