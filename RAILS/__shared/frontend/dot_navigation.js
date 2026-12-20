// Shared by Stimulus Rails views and MASTER's standalone face.
export default class DotNavigation {
  constructor(element) {
    this.element = element
    this.trigger = element.querySelector("[data-dot-trigger]")
    this.links = element.querySelector("[data-dot-links]")
    this.events = new AbortController()
    this.hovering = false
    this.listen(element, "pointerenter", event => {
      if (event.pointerType === "mouse") { this.hovering = true; this.resume() }
    })
    this.listen(element, "pointerleave", event => {
      if (event.pointerType === "mouse") { this.hovering = false; this.resume() }
    })
    this.listen(element, "focusin", () => this.resume())
    this.listen(element, "focusout", () => this.resume())
    this.listen(element, "keydown", event => {
      if (event.key === "Escape" && this.open && !this.panelOpen) {
        event.preventDefault()
        event.stopPropagation()
        this.close(true)
      }
    })
    this.listen(this.trigger, "click", event => this.show(event.detail === 0))
    this.listen(this.links, "click", event => {
      if (event.target.closest("a[href]") && !event.defaultPrevented) this.close()
      else this.resume()
    })
    this.listen(document, "pointerdown", event => {
      if (!element.contains(event.target) && !this.panelOpen) this.close()
    })
    this.listen(document, "turbo:before-cache", () => this.close())
    this.listen(document, "turbo:load", () => this.markCurrent())
    this.listen(window, "resize", () => { if (this.open) this.measure() })
    this.observer = new MutationObserver(() => {
      if (this.open) { this.measure(); this.resume() }
    })
    this.observer.observe(this.links, { childList: true, subtree: true, characterData: true,
      attributes: true, attributeFilter: ["aria-expanded"] })
    document.fonts?.ready.then(() => { if (!this.events.signal.aborted && this.open) this.measure() })
    element.dataset.ready = ""
    this.close()
  }

  listen(target, name, fn) {
    target.addEventListener(name, fn, { signal: this.events.signal })
  }

  get open() { return this.element.hasAttribute("data-open") }
  get panelOpen() { return !!this.links.querySelector('button[aria-expanded="true"]') }

  measure() {
    delete this.links.dataset.layout
    const limit = this.links.getBoundingClientRect().width
    this.links.style.maxInlineSize = "none"
    const natural = this.links.getBoundingClientRect().width
    const widest = Math.max(...Array.from(this.links.children, item => item.getBoundingClientRect().width))
    this.links.style.removeProperty("max-inline-size")
    if (natural > limit) this.links.dataset.layout = widest * 2 <= limit ? "grid" : "stack"
    const box = this.links.getBoundingClientRect()
    this.element.style.setProperty("--dot-open-width", `${Math.ceil(box.width)}px`)
    this.element.style.setProperty("--dot-open-height", `${Math.ceil(box.height)}px`)
  }

  show(keyboard) {
    this.links.hidden = false
    this.measure()
    delete this.element.dataset.closing
    this.element.dataset.open = ""
    this.trigger.setAttribute("aria-expanded", "true")
    this.trigger.hidden = true
    if (keyboard) {
      for (const item of this.links.querySelectorAll("a[href], button:enabled")) {
        item.focus({ preventScroll: true })
        if (document.activeElement === item) break
      }
      if (!this.links.contains(document.activeElement)) return this.close(true)
    }
    this.resume()
  }

  close(restoreFocus = false) {
    clearTimeout(this.timer)
    const focused = this.links.contains(document.activeElement)
    if (this.open) this.element.dataset.closing = ""
    delete this.element.dataset.open
    this.trigger.hidden = false
    this.trigger.setAttribute("aria-expanded", "false")
    if (restoreFocus || focused) this.trigger.focus({ preventScroll: true })
    this.links.hidden = true
  }

  resume() {
    clearTimeout(this.timer)
    if (!this.open) return
    this.timer = setTimeout(() => {
      if (!this.hovering && !this.panelOpen && !this.links.contains(document.activeElement)) this.close()
    }, 3500)
  }

  markCurrent() {
    const here = window.location
    for (const link of this.links.querySelectorAll("a[href]")) {
      const url = new URL(link.href, here.href)
      const section = link.dataset.dotSection
      const excluded = link.dataset.dotExcept
      const inside = section && here.pathname.startsWith(`${url.pathname}/`) &&
        !(excluded && here.pathname === `${url.pathname}/${excluded}`)
      if (url.origin === here.origin && url.pathname === here.pathname) link.setAttribute("aria-current", "page")
      else if (url.origin === here.origin && inside && !Array.from(this.links.querySelectorAll("a[href]")).some(other => other !== link && new URL(other.href).origin === here.origin && new URL(other.href).pathname === here.pathname)) link.setAttribute("aria-current", "true")
      else link.removeAttribute("aria-current")
    }
  }

  disconnect() {
    clearTimeout(this.timer)
    this.events.abort()
    this.observer.disconnect()
    delete this.element.dataset.ready
    delete this.element.dataset.closing
    delete this.element.dataset.open
    delete this.links.dataset.layout
    this.trigger.hidden = true
    this.links.hidden = false
  }
}

for (const nav of document.querySelectorAll("[data-dot-standalone]")) new DotNavigation(nav)
