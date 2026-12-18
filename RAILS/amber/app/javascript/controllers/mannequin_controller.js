import { Controller } from "@hotwired/stimulus"

const GOLDEN = Math.PI * (3 - Math.sqrt(5))
// PARTICLE_IDENTITY: same fixed count as MASTER face. Body 1600 + 2×(arm 420 + leg 680).
const PARTICLE_COUNT = 3800

// The same seed function the MASTER face uses, kept identical on purpose: one
// hash means a particle index means the same thing in both bundles. Wang-style
// integer mix; no frame randomness, so a reload draws the same dots.
function hash01(i) {
  let n = Math.imul(i + 1, 0x45d9f3b)
  n = Math.imul(n ^ (n >>> 16), 0x45d9f3b)
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296
}

// Continuous cross-sections: y, centre x, half-width, half-depth, centre z.
// One persistent field, with no visor, panels, seams or ornamental points.
function mannequinPoints() {
  const points = []
  function form(count, profile, side = 1, part = "body") {
    const spans = profile.slice(1).map((row, i) => {
      const previous = profile[i]
      return (row[0] - previous[0]) * (row[2] + row[3] + previous[2] + previous[3])
    })
    const total = spans.reduce((sum, span) => sum + span, 0)
    let segment = 0, offset = 0
    for (let i = 0; i < count; i++) {
      const distance = (i + .5) / count * total
      while (segment < spans.length - 1 && distance > offset + spans[segment]) offset += spans[segment++]
      const a = profile[segment], b = profile[segment + 1]
      const t = (distance - offset) / spans[segment]
      const at = j => a[j] + (b[j] - a[j]) * t
      const index = points.length, phase = index * GOLDEN
      const seed = hash01(index)
      points.push({ x: side * (at(1) + at(2) * Math.cos(phase)), y: at(0),
        z: at(4) + at(3) * Math.sin(phase), seed, part })
    }
  }
  form(1600, [
    [-.95, 0, .002, .002, 0], [-.93, 0, .062, .060, 0],
    [-.87, 0, .104, .088, 0], [-.79, 0, .108, .095, 0],
    [-.71, 0, .077, .075, 0], [-.66, 0, .045, .044, 0],
    [-.61, 0, .045, .046, 0], [-.56, 0, .086, .059, 0],
    [-.51, 0, .208, .085, 0], [-.43, 0, .214, .105, 0],
    [-.32, 0, .173, .091, 0], [-.19, 0, .133, .073, 0],
    [-.11, 0, .148, .081, 0], [-.02, 0, .184, .096, 0],
    [.055, 0, .175, .086, 0], [.12, 0, .080, .041, 0], [.14, 0, .002, .002, 0]
  ])
  for (const side of [-1, 1]) {
    form(420, [
      [-.52, .196, .022, .028, 0], [-.48, .226, .066, .059, 0],
      [-.40, .247, .060, .057, 0], [-.28, .270, .044, .046, 0],
      [-.17, .288, .040, .039, 0], [-.08, .312, .043, .041, 0],
      [.035, .333, .029, .029, 0], [.10, .348, .024, .022, 0],
      [.15, .350, .032, .018, 0], [.22, .354, .027, .014, 0],
      [.255, .350, .006, .005, 0]
    ], side, "arm")
    form(680, [
      [-.035, .088, .070, .079, 0], [.05, .096, .087, .089, 0],
      [.17, .104, .078, .074, 0], [.29, .112, .060, .060, 0],
      [.40, .116, .048, .050, 0], [.49, .119, .055, .057, 0],
      [.58, .123, .047, .049, 0], [.70, .127, .032, .034, 0],
      [.79, .128, .029, .032, 0], [.825, .132, .047, .064, .032],
      [.865, .132, .055, .078, .044], [.88, .132, .040, .060, .044],
      [.89, .132, .004, .006, .044]
    ], side, "leg")
  }
  if (points.length !== PARTICLE_COUNT) {
    throw new Error(`Amber mannequin field is ${points.length} points; PARTICLE_COUNT is ${PARTICLE_COUNT}`)
  }
  return points
}

function drawStipple(ctx, points, width, height, pixel, phase, dressed) {
  const scale = Math.min(width / 1.02, height / 1.96)
  const yaw = .035 * Math.sin(phase * .45), c = Math.cos(yaw), s = Math.sin(yaw)
  const breath = .009 * Math.sin(phase * .8)
  ctx.clearRect(0, 0, width, height)
  for (const p of points) {
    // A sleeve or a trouser leg stands in for the limb inside it.
    if (dressed[p.part]) continue
    // MASTER's coherent compression wave; no frame-random displacement.
    const wave = .002 * Math.sin(phase * .8) * Math.sin(4 * p.x + 6 * p.y + 2 * p.z - 1.7 * phase)
    const x = p.x * (1 + breath) + .5 * wave, y = p.y + .8 * wave, z = p.z + .3 * wave
    const depth = z * c - x * s, perspective = 1 / (1 - depth * .25)
    const dot = Math.max(1, Math.floor(pixel * (.65 + p.seed) + .5))
    ctx.globalAlpha = Math.max(.18, Math.min(.94, .57 + depth * 3.2))
    ctx.fillRect(Math.floor(width / 2 + (x * c + z * s) * perspective * scale - dot / 2),
      Math.floor(height / 2 + (y + .03) * perspective * scale - dot / 2), dot, dot)
  }
  ctx.globalAlpha = 1
}

export default class extends Controller {
  static targets = ["canvas", "toggle", "carousel", "recommendation", "caption"]
  static values = { pause: String, resume: String }

  connect() {
    this.ctx = this.canvasTarget.getContext("2d")
    if (!this.ctx) return
    this.points = mannequinPoints()
    this.motion = matchMedia("(prefers-reduced-motion: reduce)")
    this.paused = false
    this.visible = false
    this.phase = 0
    this.element.hidden = false
    this.resize = new ResizeObserver(() => this.draw())
    this.resize.observe(this.canvasTarget)
    this.intersection = new IntersectionObserver(([entry]) => {
      this.visible = entry.isIntersecting
      this.sync()
    })
    this.intersection.observe(this.element)
    this.sync = this.sync.bind(this)
    this.focus = () => { this.paused = true; this.sync() }
    this.carouselTarget.addEventListener("focusin", this.focus)
    this.motion.addEventListener("change", this.sync)
    document.addEventListener("visibilitychange", this.sync)
    // Swiper marks the outfit she wears with a class; the caption follows it.
    this.worn = new MutationObserver(() => this.describe())
    this.worn.observe(this.carouselTarget, { attributes: true, attributeFilter: ["class"], subtree: true })
    this.describe()
    this.sync()
    if (this.hasRecommendationTarget) this.showRecommendation()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.resize?.disconnect()
    this.intersection?.disconnect()
    this.worn?.disconnect()
    this.motion?.removeEventListener("change", this.sync)
    document.removeEventListener("visibilitychange", this.sync)
    if (this.hasCarouselTarget) this.carouselTarget.removeEventListener("focusin", this.focus)
    this.swiper?.autoplay?.stop()
  }

  toggle() {
    this.paused = !this.paused
    this.sync()
  }

  get swiper() { return this.hasCarouselTarget ? this.carouselTarget.swiper : null }

  recommendationTargetConnected() {
    if (this.motion) this.showRecommendation()
  }

  recommendationTargetDisconnected() {
    if (!this.motion || !this.element.isConnected || this.hasRecommendationTarget) return
    this.carouselTarget.hidden = false
    this.swiper?.update()
  }

  showRecommendation() {
    this.paused = true
    this.carouselTarget.hidden = true
    this.recommendationTarget.hidden = false
    this.describe()
    this.sync()
  }

  get outfit() {
    if (this.hasRecommendationTarget && !this.recommendationTarget.hidden) return this.recommendationTarget
    return this.carouselTarget.querySelector(".swiper-slide-active") || this.carouselTarget.querySelector(".swiper-slide")
  }

  describe() {
    const outfit = this.outfit
    if (!outfit || outfit === this.described) return
    this.described = outfit
    const wears = zone => !!outfit.querySelector(`.amber_mannequin_garment--${zone}`)
    this.dressed = { arm: wears("torso"), leg: wears("legs") }
    const index = Array.from(this.carouselTarget.querySelectorAll(".swiper-slide")).indexOf(outfit)
    this.captionTargets.forEach((caption, i) => { caption.hidden = i !== index })
    this.draw()
  }

  previous() { this.step(-1) }
  next() { this.step(1) }

  step(direction) {
    this.paused = true
    if (this.hasRecommendationTarget && !this.recommendationTarget.hidden) {
      this.recommendationTarget.hidden = true
      this.carouselTarget.hidden = false
      this.swiper?.update()
    }
    this.describe()
    this.sync()
    if (!this.swiper) return
    direction > 0 ? this.swiper.slideNext() : this.swiper.slidePrev()
  }

  sync() {
    clearTimeout(this.timer)
    const still = this.motion.matches
    this.toggleTarget.hidden = still
    this.toggleTarget.textContent = this.paused ? this.resumeValue : this.pauseValue
    if (still) this.phase = 0
    this.draw()
    const running = !still && !this.paused && this.visible && !document.hidden
    if (this.swiper) {
      this.swiper.params.speed = still ? 0 : 800
      if (!running) this.swiper.autoplay?.stop()
    }
    if (running) this.tick()
  }

  tick() {
    this.timer = setTimeout(() => {
      if (!this.carouselTarget.hidden && this.swiper && !this.swiper.autoplay?.running) this.swiper.autoplay?.start()
      this.phase += .083
      this.draw()
      this.tick()
    }, 83)
  }

  draw() {
    const canvas = this.canvasTarget
    const box = canvas.getBoundingClientRect()
    if (!box.width || !box.height) return
    const pixel = Math.min(devicePixelRatio || 1, 2)
    const width = Math.round(box.width * pixel), height = Math.round(box.height * pixel)
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width
      canvas.height = height
    }
    this.ctx.fillStyle = getComputedStyle(canvas).color
    drawStipple(this.ctx, this.points, width, height, pixel, this.phase, this.dressed || {})
  }
}
