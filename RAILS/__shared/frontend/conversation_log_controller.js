import { Controller } from "@hotwired/stimulus"

// Marks who sent each message, keeps the log pinned to the newest line, and
// derives the facts only the DOM can answer.
//
// Message#broadcasts_to renders messages/_message inside
// Turbo::Streams::ActionBroadcastJob, a background job with no request and so no
// Current.user: every live-appended line fell through to data-from="peer" and
// your own message arrived looking like a stranger's until a reload. The server
// therefore stamps data-sender-id (viewer-independent, correct in a job) and the
// log carries the viewer's id from the in-request render. Grouping, day breaks
// and the unread pill live here for the same reason: a broadcast-rendered line
// has no idea what came before it.
const GROUP_WINDOW_MS = 5 * 60 * 1000
const TAIL_TOLERANCE_PX = 80
const DAY_MS = 86400000
const READABLE_WEEK_DAYS = 7
const CONTROL_SELECTOR = "button, a, input, textarea, select"

export default class extends Controller {
  static values = {
    viewerId: String,
    viewerAccount: { type: Boolean, default: false },
    unreadOne: { type: String, default: "%{count} new message ↓" },
    unreadOther: { type: String, default: "%{count} new messages ↓" },
    todayLabel: { type: String, default: "Today" },
    yesterdayLabel: { type: String, default: "Yesterday" },
    locale: { type: String, default: "en" },
    historyUrl: { type: String, default: "" },
    olderLabel: { type: String, default: "Load earlier messages" },
    // Where the "N new messages" pill goes when the page, not the log, is what
    // scrolls: after the log it sits at the end of the thread, out of sight of
    // a reader scrolled up. A selector for something always on screen (brgen's
    // sticky composer area); empty keeps it after the log.
    pillHome: { type: String, default: "" }
  }

  connect() {
    this.unread = 0
    // History loading owns two flags, and both keep this controller from
    // misreading its own work: a page of older lines must not count toward the
    // unread pill, and the scroll pin must not yank the reader to the tail in
    // the instant they have scrolled to the top to walk backward.
    this.loadingHistory = false
    this.appendingHistory = false
    this.#installHistorySentinel()
    this.#stampAll()
    renderDayBreaks(this.element, this.#dayLabels)
    groupConsecutive(this.element)
    this.#pinToNewest()
    this.followingTail = atTail(this.element)

    this.observer = new MutationObserver((mutations) => {
      const added = mutations.flatMap((mutation) => Array.from(mutation.addedNodes))
      if (!added.length) return
      // A Turbo replacement under the same DOM id is an edit, not an arrival.
      const replaced = new Set(mutations.flatMap((mutation) =>
        Array.from(mutation.removedNodes, (node) => node.id).filter(Boolean)))
      added.forEach((node) => { if (node.nodeType === Node.ELEMENT_NODE) this.#stamp(node) })
      // renderDayBreaks writes children of the element this observer watches, so
      // it would wake itself forever. Suspending is the whole guard.
      this.observer.disconnect()
      renderDayBreaks(this.element, this.#dayLabels)
      this.observer.observe(this.element, { childList: true })
      groupConsecutive(this.element)
      if (this.appendingHistory) return
      if (this.followingTail) this.toTail()
      else this.#countArrivals(added, replaced)
    })
    this.observer.observe(this.element, { childList: true })

    // A reaction replaces the chips inside a line, which the observer above
    // does not see: it watches the log's own children, and widening it to the
    // subtree would re-run grouping and day breaks on every chip. This one looks
    // only for a fresh chip row and presses the viewer's own reactions.
    this.reactionObserver = new MutationObserver((mutations) => {
      mutations.forEach((mutation) => mutation.addedNodes.forEach((node) => {
        if (node.nodeType === Node.ELEMENT_NODE && node.matches(".msg_reactions")) this.#markReactions(node)
      }))
    })
    this.reactionObserver.observe(this.element, { childList: true, subtree: true })

    this.onScroll = () => {
      this.followingTail = atTail(this.element)
      if (!this.followingTail) return
      this.unread = 0
      this.#renderPill()
    }
    this.element.addEventListener("scroll", this.onScroll, { passive: true })
    // Below the wide layout the log is as tall as its lines and something around
    // it scrolls instead, so "scrolled up" is read from any scroll.
    document.addEventListener("scroll", this.onScroll, { passive: true, capture: true })

    // The window shows the newest page, so the sentinel sits above the first
    // line, out of view. It enters the viewport exactly when the reader has
    // walked back to the ceiling of what is loaded, which is the whole trigger.
    // root is the log itself: it scrolls under a fixed composer, not the page.
    if (this.sentinel) {
      this.historyObserver = new IntersectionObserver((entries) => {
        entries.forEach((entry) => { if (entry.isIntersecting) this.loadOlder() })
      }, { root: this.element, rootMargin: "120px 0px 0px 0px" })
      this.historyObserver.observe(this.sentinel)
    }

    // Tap-to-reveal for the reaction picker: on a touch viewport the picker was
    // permanently visible, putting a 44px row of seven buttons under every line.
    // One delegated listener on the log, not a controller per message -- a brgen
    // page already runs 271 controllers. Hover and focus stay untouched.
    this.onLineTap = (event) => this.#revealPicker(event)
    this.element.addEventListener("click", this.onLineTap)

    this.onKeydown = (event) => { if (event.key === "Escape") this.#closeAllPickers() }
    this.element.addEventListener("keydown", this.onKeydown)
  }

  disconnect() {
    this.observer?.disconnect()
    this.observer = null
    this.reactionObserver?.disconnect()
    this.reactionObserver = null
    this.historyObserver?.disconnect()
    this.historyObserver = null
    this.element.removeEventListener("scroll", this.onScroll)
    document.removeEventListener("scroll", this.onScroll, { capture: true })
    this.element.removeEventListener("click", this.onLineTap)
    this.element.removeEventListener("keydown", this.onKeydown)
    this.pill?.remove()
    this.pill = null
  }

  // Jump back to the newest line. Bound from the pill.
  toTail() {
    const scroller = pageScrolls(this.element) ? outerScroller(this.element) : this.element
    scroller.scrollTop = scroller.scrollHeight
    this.followingTail = true
    this.unread = 0
    this.#renderPill()
  }

  // One page of history above the cursor. The server renders message partials
  // alone and names the next cursor in X-History-Next, so the walker stays dumb:
  // fetch, insert at the top, re-anchor the scroll to the line the reader was
  // on, and only re-arm the sentinel when the server said there is more. The
  // button stays a real control -- the observer auto-fires it for pointer
  // scrolling, and it stays pressable for keyboard and no-observer paths.
  async loadOlder() {
    if (!this.historyUrlValue || this.loadingHistory) return

    this.loadingHistory = true
    let loaded = false
    const button = this.#historyButton
    if (button) button.disabled = true
    this.sentinel?.setAttribute("aria-busy", "true")
    try {
      const response = await fetch(this.historyUrlValue, {
        headers: { Accept: "text/html" },
        credentials: "same-origin"
      })
      if (!response.ok) throw new Error(String(response.status))

      const html = await response.text()
      this.historyUrlValue = response.headers.get("X-History-Next") || ""
      const heightBefore = this.element.scrollHeight
      this.appendingHistory = true
      // MutationObserver callbacks run after this synchronous insertion. Do not
      // let older lines enter the new-message observer at all.
      this.observer?.disconnect()
      this.sentinel?.remove()
      this.sentinel = null
      this.element.insertAdjacentHTML("afterbegin", html)
      this.#stampAll()
      renderDayBreaks(this.element, this.#dayLabels)
      groupConsecutive(this.element)
      this.#installHistorySentinel()
      // The lines the reader was reading just moved down by the height of the
      // page inserted above them; move the scroll with them, so walking back
      // through a thread does not teleport anyone.
      this.element.scrollTop += this.element.scrollHeight - heightBefore
      loaded = true
    } catch {
      // The URL and the button survive unchanged: nothing was loaded, so the
      // affordance keeps telling the truth.
    } finally {
      if (this.appendingHistory) this.observer?.observe(this.element, { childList: true })
      this.loadingHistory = false
      this.appendingHistory = false
      if (button) button.disabled = false
      this.sentinel?.removeAttribute("aria-busy")
      this.historyObserver?.disconnect()
      // Failed requests keep an enabled manual retry; re-observing a visible
      // sentinel immediately would hammer the server with the same failure.
      if (loaded && this.sentinel) this.historyObserver?.observe(this.sentinel)
    }
  }

  get #dayLabels() {
    return { locale: this.localeValue, today: this.todayLabelValue, yesterday: this.yesterdayLabelValue }
  }

  get #historyButton() {
    return this.sentinel?.querySelector(".history-load")
  }

  #installHistorySentinel() {
    if (!this.historyUrlValue) return

    this.sentinel = document.createElement("li")
    this.sentinel.className = "history-sentinel"
    this.sentinel.setAttribute("role", "listitem")
    const button = document.createElement("button")
    button.type = "button"
    button.className = "history-load"
    button.textContent = this.olderLabelValue
    button.addEventListener("click", () => this.loadOlder())
    this.sentinel.append(button)
    this.element.prepend(this.sentinel)
  }

  // New lines from other people, counted once each; a line the viewer sent is
  // not news to the viewer.
  #countArrivals(added, replaced) {
    const arrivals = new Set(added.filter((node) => {
      const sender = node.querySelector?.("[data-sender-id]")?.dataset.senderId
      return node.id && node.parentElement === this.element &&
        !replaced.has(node.id) && sender && sender !== this.viewerIdValue
    }).map((node) => node.id))
    if (!arrivals.size) return
    this.unread += arrivals.size
    this.#renderPill()
  }

  #revealPicker(event) {
    if (!isTouch()) return
    if (event.target.closest(CONTROL_SELECTOR)) return

    const li = event.target.closest("li")
    if (!li || li.parentElement !== this.element) return
    const open = li.dataset.reactionsOpen === "true"
    this.#closeAllPickers()
    if (!open) li.dataset.reactionsOpen = "true"
  }

  #closeAllPickers() {
    this.element.querySelectorAll('li[data-reactions-open="true"]')
      .forEach((li) => { delete li.dataset.reactionsOpen })
  }

  #renderPill() {
    if (this.unread < 1) { this.pill?.remove(); this.pill = null; return }

    if (!this.pill) {
      this.pill = document.createElement("button")
      this.pill.type = "button"
      this.pill.className = "conversation_unread_pill"
      this.pill.addEventListener("click", () => this.toTail())
      const home = this.pillHomeValue && pageScrolls(this.element) ? document.querySelector(this.pillHomeValue) : null
      if (home) home.prepend(this.pill)
      else this.element.insertAdjacentElement("afterend", this.pill)
    }
    const template = this.unread === 1 ? this.unreadOneValue : this.unreadOtherValue
    this.pill.textContent = template.replace("%{count}", String(this.unread))
    this.pill.setAttribute("aria-live", "polite")
  }

  #stampAll() {
    this.element.querySelectorAll("[data-sender-id]").forEach((el) => this.#stamp(el))
  }

  #stamp(node) {
    if (!this.viewerIdValue) return
    const targets = node.matches?.("[data-sender-id]")
      ? [node]
      : Array.from(node.querySelectorAll?.("[data-sender-id]") || [])

    targets.forEach((el) => {
      const own = el.dataset.senderId === this.viewerIdValue
      el.dataset.from = own ? "self" : "peer"
      // A broadcast line carries every control, marked for whom (see
      // messages/_message); only the ones for this viewer stay.
      el.querySelectorAll(own ? '[data-for="others"]' : '[data-for="sender"]').forEach((control) => control.remove())
      if (!this.viewerAccountValue) el.querySelectorAll("[data-needs-account]").forEach((control) => control.remove())
      el.querySelectorAll(".msg_reactions").forEach((chips) => this.#markReactions(chips))
    })
  }

  // A broadcast chip row presses nobody's chip (see messages/_reactions); each
  // chip names who used it, and the viewer's own is pressed here.
  #markReactions(chips) {
    if (!this.viewerIdValue) return
    chips.querySelectorAll("[data-reactor-ids]").forEach((chip) => {
      const ids = chip.dataset.reactorIds.split(" ")
      if (!ids.includes(this.viewerIdValue)) return
      chip.classList.add("is_mine")
      chip.setAttribute("aria-pressed", "true")
      if (chip.dataset.mineLabel) chip.setAttribute("aria-label", chip.dataset.mineLabel)
    })
  }

  // Only follow the tail if the reader is already at it -- yanking the view down
  // while someone scrolls back through history is worse than not following.
  #pinToNewest() {
    // The page carries the scroll: follow the tail only from the observer, for a
    // reader already at it, so opening a thread does not move the page.
    if (pageScrolls(this.element)) {
      if (this.observer && atTail(this.element)) this.toTail()
      return
    }
    if (atTail(this.element) || this.element.scrollTop === 0) {
      this.element.scrollTop = this.element.scrollHeight
    }
  }
}

// Today and yesterday by name, the week by weekday, anything older by date. The
// ladder is what makes the label worth its line: "onsdag" locates a message in a
// way "22.08.2026" does not, right up until the week turns over.
function dayLabel(at, { locale, today, yesterday }) {
  const midnight = (date) => new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime()
  const days = Math.round((midnight(new Date()) - midnight(at)) / DAY_MS)

  if (days === 0) return today
  if (days === 1) return yesterday
  if (days > 1 && days < READABLE_WEEK_DAYS) return at.toLocaleDateString(locale, { weekday: "long" })

  return at.toLocaleDateString(locale, { day: "numeric", month: "long", year: "numeric" })
}

function dayBreak(at, labels) {
  const separator = document.createElement("li")
  separator.className = "day-break"
  separator.setAttribute("role", "separator")
  separator.setAttribute("aria-label", at.toLocaleDateString(labels.locale, {
    weekday: "long", day: "numeric", month: "long", year: "numeric"
  }))

  const label = document.createElement("span")
  label.textContent = dayLabel(at, labels)
  separator.append(label)
  return separator
}

// Separators are removed and re-derived on every pass rather than patched. The
// list is a conversation, not a table: it is short enough that recomputing is
// cheaper than reasoning about which break a late-arriving message invalidated.
function renderDayBreaks(element, labels) {
  element.querySelectorAll(":scope > .day-break").forEach((el) => el.remove())

  let prevDay = null

  Array.from(element.children).forEach((li) => {
    const iso = li.querySelector("[data-sender-id] time")?.getAttribute("datetime")
    if (!iso) return

    const at = new Date(iso)
    if (Number.isNaN(at.getTime())) return

    const day = at.toDateString()
    if (day === prevDay) return

    prevDay = day
    li.insertAdjacentElement("beforebegin", dayBreak(at, labels))
  })
}

// Consecutive lines from one speaker lose their repeated name/time header, so a
// back-and-forth reads as two voices instead of a stack of identical letterheads.
// Anything older than the window starts a fresh group even from the same speaker,
// because a reply hours later is not the same breath, and a day break ends the
// run: grouping across midnight would hide the header under the new day's label.
function groupConsecutive(element) {
  let prevSender = null
  let prevAt = 0

  Array.from(element.children).forEach((li) => {
    const art = li.querySelector("[data-sender-id]")
    if (!art) { prevSender = null; prevAt = 0; return }
    const sender = art.dataset.senderId
    const at = Date.parse(art.querySelector("time")?.getAttribute("datetime") || "") || 0
    const continues =
      sender && sender === prevSender && prevAt && Math.abs(at - prevAt) < GROUP_WINDOW_MS

    art.dataset.grouped = continues ? "true" : "false"
    prevSender = sender
    prevAt = at
  })
}

// True when the log is not its own scroller: its overflow is visible, or it
// holds less than its height, so something around it carries the scroll.
function pageScrolls(element) {
  return !scrolls(element)
}

function atTail(element) {
  if (pageScrolls(element)) {
    const box = element.getBoundingClientRect()
    return box.bottom - window.innerHeight < TAIL_TOLERANCE_PX
  }

  const { scrollTop, scrollHeight, clientHeight } = element
  return scrollHeight - scrollTop - clientHeight < TAIL_TOLERANCE_PX
}

// The nearest ancestor that scrolls, or the document.
function outerScroller(element) {
  for (let node = element.parentElement; node; node = node.parentElement) {
    if (scrolls(node)) return node
  }
  return document.scrollingElement
}

function scrolls(node) {
  const overflow = getComputedStyle(node).overflowY
  return (overflow === "auto" || overflow === "scroll") && node.scrollHeight > node.clientHeight + 1
}

function isTouch() {
  return window.matchMedia?.("(hover: none)")?.matches ?? false
}
