// A ledger of runtime errors for diagnostics: the review page reads the
// exported list, and any surface can listen for the event as it happens.
const MAX_MESSAGE_LENGTH = 500
const errors = []

// Published before the first listener can fire, so the window property and the
// module list are one array from the start rather than two that drift.
window.__pub4ConsoleErrors = errors

const remember = (type, message) => {
  const entry = { type, message: String(message || "").slice(0, MAX_MESSAGE_LENGTH), at: Date.now() }
  errors.push(entry)
  window.dispatchEvent(new CustomEvent("pub4:console-error", { detail: entry }))
}

window.addEventListener("error", event => remember("error", event.message || event.error))
window.addEventListener("unhandledrejection", event => remember("unhandledrejection", event.reason))

export const consoleErrors = () => errors.slice()
