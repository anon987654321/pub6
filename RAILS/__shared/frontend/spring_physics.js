// One owner for gesture-release physics: pointer velocity tracking and the
// damped spring that settles a drag. Pure math and matchMedia only — no
// imports — so node --test can exercise it without a browser or a Stimulus
// stub. The spring is the Material 3 Expressive default spatial spring
// (androidx compose.material3.tokens.ExpressiveMotionTokens: stiffness 380,
// dampingRatio 0.8, mass 1), the same scheme native surfaces use, so a web
// sheet settles the way the platform teaches hands to expect. Offsets are
// percent of the element's own height and velocities percent/second — the
// units the sheet's translateY already speaks.

export const EXPRESSIVE_SPRING = Object.freeze({ mass: 1, stiffness: 380, dampingRatio: 0.8 })

const SETTLE_TOLERANCE = 0.5 // percent points: below this the offset counts as settled
const SAMPLE_MS = 10 // keyframe pitch; ~43 frames for a full-height settle
const MAX_SETTLE_MS = 600
const VELOCITY_WINDOW_MS = 100 // a recent window, not the last event: one pointermove can be an outlier
const MIN_TRACK_MS = 8 // a shorter slope is pointer-event jitter, not motion
const FLING_PCT_PER_S = 150 // finger ≈600px/s on the sheet's 1:4 travel coupling

export function prefersReducedMotion(scope = globalThis) {
  try {
    return scope.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches === true
  } catch {
    return false
  }
}

// Slope across the samples inside the window ending at `now`. Samples are
// {t, x} in ms and percent, in time order; the result is percent/second.
export function sampledVelocity(samples, now, windowMs = VELOCITY_WINDOW_MS) {
  let first = null
  let last = null
  for (const sample of samples) {
    if (sample.t < now - windowMs || sample.t > now) continue
    if (!first) first = sample
    last = sample
  }
  if (!first || last === first) return 0
  const dt = last.t - first.t
  return dt >= MIN_TRACK_MS ? ((last.x - first.x) / dt) * 1000 : 0
}

// A pointer landing mid-settle inherits the spring's velocity. Two synthetic
// samples establish that slope for the tracker before real pointermove
// events arrive, so a quick re-release keeps the motion it interrupted.
export function seededSamples(x, velocity, now) {
  if (Math.abs(velocity) < 1) return []
  const dt = 16
  return [
    { t: now - dt, x: x - (velocity * dt) / 1000 },
    { t: now, x },
  ]
}

// Release decision. The distance thresholds stay as they were — an 80px drag
// commits one level, so an accidental brush still cannot close the sheet —
// and a fling past FLING_PCT_PER_S commits the same single step the drag
// distance was missing. Never two steps at once; never past the ends.
export function releaseLevel({ level, delta, velocity }) {
  let next = level
  if (delta > 80) next = Math.max(0, level - 1)
  else if (delta < -80) next = Math.min(2, level + 1)
  if (next === level && velocity >= FLING_PCT_PER_S) next = Math.max(0, level - 1)
  else if (next === level && velocity <= -FLING_PCT_PER_S) next = Math.min(2, level + 1)
  return next
}

// Analytic underdamped spring:
//   x(t) = to + e^(-ζωn·t)·(y0·cos ωd·t + b·sin ωd·t),  b = (v0 + ζωn·y0)/ωd
// Closed form, so keyframes need no integrator and a retarget can adopt
// position AND velocity exactly at any point mid-flight — nothing restarts
// from rest.
export function springMotion({ from, to, velocity = 0, spring = EXPRESSIVE_SPRING }) {
  const wn = Math.sqrt(spring.stiffness / spring.mass)
  const zeta = spring.dampingRatio
  const decay = zeta * wn
  const wd = wn * Math.sqrt(Math.max(0, 1 - zeta * zeta))
  const y0 = from - to
  const b = (velocity + decay * y0) / wd
  const offsetAt = (tMs) => {
    const t = tMs / 1000
    return to + Math.exp(-decay * t) * (y0 * Math.cos(wd * t) + b * Math.sin(wd * t))
  }
  const velocityAt = (tMs) => {
    const t = tMs / 1000
    return (
      Math.exp(-decay * t) *
      ((b * wd - decay * y0) * Math.cos(wd * t) - (decay * b + y0 * wd) * Math.sin(wd * t))
    )
  }
  // Settled when the envelope of the remaining oscillation is under tolerance.
  const amplitude = Math.hypot(y0, b)
  const seconds = amplitude > SETTLE_TOLERANCE ? Math.log((2 * amplitude) / SETTLE_TOLERANCE) / decay : 0
  const durationMs = Math.min(MAX_SETTLE_MS, Math.max(0, Math.ceil((seconds * 1000) / SAMPLE_MS) * SAMPLE_MS))
  const keyframes = () => {
    const offsets = []
    for (let t = 0; t < durationMs; t += SAMPLE_MS) offsets.push(offsetAt(t))
    offsets.push(to) // the exact target, not the envelope residual
    return offsets
  }
  return { offsetAt, velocityAt, durationMs, keyframes }
}
