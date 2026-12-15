import { Controller } from "@hotwired/stimulus"
import { useIntersection } from "stimulus-use"

// Scrolling to the end of a list, or pressing its link, fetches the next page
// and moves that page's rows into the list. The address is the link's own, so
// the rows are what the server would show on that page: same reader, same city,
// same filters. This used to be a reflex per list, each repeating its
// controller's scope; the socket knew neither the reader nor the city, and it
// refused signed-out visitors outright.
const TIMEOUT_MS = 15000

export default class extends Controller {
  static targets = ["status", "link"]
  static values = { list: String, loading: String, failed: String }

  connect() {
    useIntersection(this)
  }

  disconnect() {
    this.request?.abort()
  }

  // After a failure the link is an ordinary link again, and a modified click
  // always was one.
  follow(event) {
    if (this.failed || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
    event.preventDefault()
    this.load()
  }

  // Scrolling past a sentinel that just failed would otherwise ask again in a
  // tight loop, so only the link retries.
  appear() {
    if (!this.failed) this.load()
  }

  async load() {
    if (this.request) return

    const request = this.request = new AbortController()
    const timer = setTimeout(() => request.abort(), TIMEOUT_MS)
    this.announce(this.loadingValue)
    try {
      const page = await this.fetchPage(request.signal)
      if (this.element.isConnected) this.append(page)
    } catch (error) {
      if (this.element.isConnected) this.fail()
    } finally {
      clearTimeout(timer)
      this.request = null
    }
  }

  // The prefetch header is how the app knows a request is not a new visit, so a
  // reader who scrolls is counted once.
  async fetchPage(signal) {
    const response = await fetch(this.linkTarget.href, {
      headers: { Accept: "text/html", "X-Sec-Purpose": "prefetch" },
      signal
    })
    if (!response.ok) throw new Error(`page answered ${response.status}`)
    return new DOMParser().parseFromString(await response.text(), "text/html")
  }

  append(page) {
    const rows = page.getElementById(this.listValue)
    const list = document.getElementById(this.listValue)
    if (!rows || !list) throw new Error(`no #${this.listValue} to append to`)

    const focused = this.element.contains(document.activeElement)
    const fresh = [...rows.children].filter((row) => !this.shown(row))
    list.append(...fresh)
    const next = page.getElementById(this.element.id) || page.querySelector(".infinite-scroll-end")
    next ? this.element.replaceWith(next) : this.element.remove()
    // The link the reader pressed is gone; carry on from the first new row.
    if (focused) fresh[0]?.querySelector("a[href], button")?.focus()
  }

  // Something posted since page one pushes its last row onto page two.
  shown(row) {
    const id = row.id || row.firstElementChild?.id
    return Boolean(id && document.getElementById(id))
  }

  fail() {
    this.failed = true
    this.announce(this.failedValue)
  }

  announce(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text
  }
}
