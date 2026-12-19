// The operator's 22 rings for the Playlist throat (playlist.brgen.no pen,
// 2026-10-31), simplest first. Each shape is a radial offset in the pen's
// 75-unit ring, for angle th on ring i (0 at the far end, 125 at the near) at
// time t, hearing a = { bass, mid, high }. The first adds nothing.
// playlist_brgen_visual.js draws them; a shape is added or retuned here only.
export const TAU = Math.PI * 2
const PHI = (1 + Math.sqrt(5)) / 2
const { sin, cos, abs, floor, max, sign, pow, cosh } = Math
const mod = (a, b) => ((a % b) + b) % b
const superellipse = (c, s, n, root) => pow(max(pow(abs(c), n) + pow(abs(s), n), 0.0001), -1 / root) - 1
const sum = (count, term) => {
  let total = 0
  for (let n = 0; n < count; n++) total += term(n)
  return total
}

export const MODES = [
  { name: "Classic Tunnel", shape: () => 0 },
  { name: "Diagrid Tube", shape: (th, i, t, a) => {
    const d = 8 + floor(a.high * 8)
    return (cos(d * th + t * 0.3) + cos(d * 0.5 * th - t * 0.2)) * 8
  } },
  { name: "Catenary Vaults", shape: (th, i, t, a) => {
    const k = 0.9 + a.bass * 0.4
    return cosh(k * Math.PI) - cosh(k * (mod(th, TAU) - Math.PI))
  } },
  { name: "Ribbed Shell (Nervi)", shape: (th, i, t, a) => max(0, cos((12 + floor(a.mid * 6)) * th + i * 0.03)) * 16 - 8 },
  { name: "Hypar Ruled Surface", shape: (th, i) => (cos(th) - sin(th)) * (i * 0.01 - 0.6) * 28 },
  { name: "Lamella (Zollinger)", shape: (th, i, t) => sign(sin(th * 6 + i * 0.05)) * cos(th * 3 + t * 0.2) * 14 },
  { name: "Reciprocal Frame Helix", shape: (th, i, t, a) => cos((7 + floor(a.mid * 5)) * th + i * 0.07 + t * 0.3) * 12 },
  { name: "Girih Corridor", shape: (th, i, t) => sum(10, n => cos(th * (n + 2) + i * 0.02 + t * 0.15)) },
  { name: "Superellipse Gallery", shape: (th, i, t, a) => {
    const n = 2.6 + a.bass * 1.1
    return superellipse(cos(th), sin(th), n, n) * 28
  } },
  { name: "Schwarz-P Slices", shape: (th, i, t) => (cos(th * 0.8) + cos(i * 0.06) + cos(t * 0.6)) * 6 },
  { name: "Phyllotaxis Rib Vault", shape: (th, i, t) => (sin(th * PHI * 0.5 + i * 0.11) + sin(th + t * 0.25)) * 6 + sin(th * 2) * 4 },
  { name: "Kresling Origami", shape: (th, i, t, a) => sin((8 + floor(a.high * 4)) * th + i * 0.05 + t * 0.3) * cos(th * 2) * 14 },
  { name: "Quasicrystal Moiré", shape: (th, i, t) => sum(6, n => {
    const at = TAU * n / 6
    return cos(cos(at) * th * 3 + sin(at) * (t * 0.22 + i * 0.01))
  }) * 2 },
  { name: "Torus Knot Arcade", shape: (th, i, t, a) =>
    cos((3 + floor(a.bass * 2)) * th + t * 0.28) * 12 + sin((2 + floor(a.mid * 2)) * th * 0.5 + i * 0.018) * 4 },
  { name: "Conformal Power Nave", shape: (th, i, t, a) => (pow(1 + 0.22 * sin(th * 2 + t * 0.18), 0.9 + a.bass * 0.6) - 1) * 26 },
  { name: "Penrose Aperiodic", shape: (th) => ((sin(th * PHI * 3) + sin(th * PHI * 5)) * 0.6 + sign(sin(th * PHI * 2)) * 0.4) * 16 },
  { name: "Lissajous Nave", shape: (th, i, t, a) =>
    (sin((2 + floor(a.mid * 3)) * th + t * 0.4) + sin((3 + floor(a.high * 3)) * th + t * 0.24)) * 6 },
  { name: "Superformula Bloom", shape: (th, i, t, a) => {
    const m = (7 + floor(a.high * 5)) * th / 4
    return superellipse(cos(m), sin(m), 0.7, 1.2) * 26
  } },
  { name: "Hopf Fiber Arcade", shape: (th, i, t) => {
    const phi = t * 0.28 + i * 0.035
    return sin(th + phi) * 10 + sin(2 * th + phi * 0.7) * 6
  } },
  { name: "Voronoi Drift", shape: (th, i, t, a) => {
    const cell = mod(th, TAU) / TAU * (10 + floor(a.mid * 8)), part = cell - floor(cell)
    return ((floor(cell) % 2 ? 1 - part : part) - 0.5) * 18 + sin(i * 0.05 + t * 0.2) * 3
  } },
  { name: "Edges", shape: (th, i, t, a) => (cos(th * 5 + i * 0.02) + sin((th + t * 0.1) * 3)) * (10 + a.high * 8) },
  { name: "Generative", shape: (th, i, t, a) =>
    sin(th * PHI + i * 0.05 + t * 0.15) * 12 + (a.bass + a.mid + a.high > 1.5 ? cos(th * 4) * 6 : 0) }
]

export function modeAfterStep(current, step, count = MODES.length) {
  if (!Number.isInteger(current) || !Number.isInteger(step) || !Number.isInteger(count) || count < 1) {
    throw new RangeError("playlist mode index, step and count must be integers; count must be positive")
  }
  return mod(current + step, count)
}
