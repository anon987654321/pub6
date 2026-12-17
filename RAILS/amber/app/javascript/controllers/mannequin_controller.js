import { Controller } from "@hotwired/stimulus"

const GOLDEN = Math.PI * (3 - Math.sqrt(5))

// Deterministic ellipsoid shells, not a solid mesh. Negative space describes
// the visor, joints and panel seams in the same language as MASTER's face.
function mannequinPoints() {
  const points = []
  function shell(count, x, y, rx, ry, rz, angle = 0, visor = false) {
    const c = Math.cos(angle), s = Math.sin(angle)
    for (let i = 0; i < count; i++) {
      const v = 2 * (i + .5) / count - 1
      const a = i * GOLDEN
      const r = Math.sqrt(1 - v * v)
      const u = r * Math.cos(a), z = r * Math.sin(a)
      if (visor && z > .12 && v > -.28 && v < .42) continue
      points.push({
        x: x + rx * u * c - ry * v * s,
        y: y + rx * u * s + ry * v * c,
        z: rz * z,
        light: .3 + .7 * Math.max(0, .65 * z - .35 * u - .25 * v)
      })
    }
  }

  shell(480, 0, -.82, .108, .143, .105, 0, true)
  shell(90, 0, -.65, .052, .032, .049)
  shell(740, 0, -.43, .228, .197, .112)
  shell(300, 0, -.205, .14, .07, .081)
  shell(330, 0, -.07, .169, .069, .096)

  for (const side of [-1, 1]) {
    shell(120, side * .242, -.52, .066, .069, .065)
    shell(245, side * .29, -.36, .055, .144, .052, -side * .24)
    shell(70, side * .325, -.205, .041, .038, .041)
    shell(215, side * .35, -.079, .045, .119, .045, -side * .13)
    shell(85, side * .367, .073, .038, .061, .024)
    shell(320, side * .094, .147, .081, .193, .074, -side * .07)
    shell(90, side * .11, .355, .057, .049, .054)
    shell(270, side * .113, .553, .061, .178, .063)
    shell(95, side * .115, .756, .071, .047, .099)
  }
  return points
}

export default class extends Controller {
  static targets = ["canvas", "toggle", "carousel"]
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
    this.sync()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.resize?.disconnect()
    this.intersection?.disconnect()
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

  previous() { this.step(-1) }
  next() { this.step(1) }

  step(direction) {
    this.paused = true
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
      if (this.swiper && !this.swiper.autoplay?.running) this.swiper.autoplay?.start()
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
    const ctx = this.ctx
    const scale = Math.min(width / 1.02, height / 1.96)
    const yaw = .035 * Math.sin(this.phase * .45)
    const c = Math.cos(yaw), s = Math.sin(yaw)
    const breath = Math.sin(this.phase * .8) * .018
    ctx.clearRect(0, 0, width, height)
    ctx.fillStyle = getComputedStyle(canvas).color
    for (const point of this.points) {
      const x = point.x * (1 + breath * Math.max(0, 1 - Math.abs(point.y + .4) * 3))
      const z = point.z * c - x * s
      const px = Math.round(width / 2 + (x * c + point.z * s) * scale)
      const py = Math.round(height / 2 + (point.y + .08) * scale)
      ctx.globalAlpha = Math.min(1, point.light * (.6 + Math.max(0, z) * 3))
      ctx.fillRect(px, py, 1, 1)
    }
    ctx.globalAlpha = 1
  }
}
