import { Controller } from "@hotwired/stimulus"

const DEFAULT_STYLE = "https://tiles.openfreemap.org/styles/positron"
const DEFAULT_CENTER = [5.3256, 60.4669]
const DEFAULT_ZOOM = 13.4
const POLL_INTERVAL_MS = 50
const POLL_LIMIT = 100

export default class extends Controller {
  static targets = ["canvas"]
  static values = {
    centerLat: Number,
    centerLng: Number,
    zoom: Number,
    pitch: Number,
    bearing: Number,
    styleUrl: String,
    mapboxToken: String,
    points: Array
  }

  connect() {
    this.points = this.hasPointsValue ? this.pointsValue : []
    this.markers = []
    this.map = null
    this._resizeObserver = null
    this._maplibreTimer = null
    this._waitForMapLibre()
  }

  disconnect() {
    this._stopPolling()
    if (this._resizeObserver) this._resizeObserver.disconnect()
    this._resizeObserver = null
    this._clearMarkers()
    this._removeMap()
  }

  _canvas() {
    return this.hasCanvasTarget ? this.canvasTarget : null
  }

  _stopPolling() {
    if (!this._maplibreTimer) return
    clearInterval(this._maplibreTimer)
    this._maplibreTimer = null
  }

  _clearMarkers() {
    this.markers.forEach(marker => marker.remove())
    this.markers = []
  }

  _removeMap() {
    if (!this.map) return
    this.map.remove()
    this.map = null
  }

  _waitForMapLibre() {
    if (window.maplibregl) return this._boot()

    let attempts = 0
    this._maplibreTimer = setInterval(() => {
      attempts += 1
      if (!window.maplibregl && attempts < POLL_LIMIT) return

      this._stopPolling()
      this._boot()
    }, POLL_INTERVAL_MS)
  }

  _center() {
    const lat = this.hasCenterLatValue ? this.centerLatValue : DEFAULT_CENTER[1]
    const lng = this.hasCenterLngValue ? this.centerLngValue : DEFAULT_CENTER[0]
    return [lng, lat]
  }

  _styleUrl() {
    return this.hasStyleUrlValue && this.styleUrlValue ? this.styleUrlValue : DEFAULT_STYLE
  }

  _mapboxToken() {
    return this.hasMapboxTokenValue ? this.mapboxTokenValue : ""
  }

  _boot() {
    const canvas = this._canvas()
    if (!canvas || !window.maplibregl) return this._fallback()

    const style = this._styleUrl()
    window.maplibregl.accessToken = style.startsWith("mapbox://") ? this._mapboxToken() : ""

    this.map = new window.maplibregl.Map({
      container: canvas,
      style: style,
      center: this._center(),
      zoom: this.hasZoomValue ? this.zoomValue : DEFAULT_ZOOM,
      pitch: this.hasPitchValue ? this.pitchValue : 0,
      bearing: this.hasBearingValue ? this.bearingValue : 0,
      antialias: true,
      attributionControl: true
    })

    this._observeResize(canvas)
    this._addControls()

    this.map.on("error", () => {
      if (this.map && !this.map.isStyleLoaded()) this._fallback()
    })

    this.map.on("load", () => {
      this.map.resize()
      this._addMarkers()
    })
  }

  _observeResize(canvas) {
    this._resizeObserver = new ResizeObserver(() => {
      if (this.map) this.map.resize()
    })
    this._resizeObserver.observe(canvas)
  }

  _addControls() {
    this.map.addControl(new window.maplibregl.NavigationControl({ visualizePitch: false }), "bottom-right")
    this.map.addControl(new window.maplibregl.GeolocateControl({
      positionOptions: { enableHighAccuracy: true },
      trackUserLocation: true,
      showUserHeading: true
    }), "bottom-right")
  }

  _addMarkers() {
    this.points.forEach(point => {
      const lat = Number(point.lat)
      const lng = Number(point.lng)
      if (!Number.isFinite(lat) || !Number.isFinite(lng)) return

      const marker = new window.maplibregl.Marker({ element: this._markerElement(point), anchor: "bottom" })
        .setLngLat([lng, lat])
        .setPopup(this._popup(point))
        .addTo(this.map)

      this.markers.push(marker)
    })
  }

  _markerElement(point) {
    const element = document.createElement("a")
    element.href = point.url || "#"
    element.className = `hjerterom-heart-marker hjerterom-heart-marker--${this._typeName(point)}`
    element.setAttribute("aria-label", point.title || "Hjerterom punkt")
    element.innerHTML = `<span class="hjerterom-heart-marker__heart"></span><span class="hjerterom-heart-marker__pulse"></span>`
    return element
  }

  _typeName(point) {
    return String(point.type || "").replace(/[^a-z0-9_-]/gi, "") || "resource"
  }

  _popup(point) {
    return new window.maplibregl.Popup({ offset: 20, closeButton: false }).setHTML(`
      <div class="map-popup">
        <strong>${this._escape(point.title || "Hjerterom punkt")}</strong>
        <p>${this._escape(point.subtitle || "Åsane")}</p>
        <a href="${this._escape(point.url || "#")}">Åpne</a>
      </div>
    `)
  }

  _fallback() {
    const canvas = this._canvas()
    if (!canvas) return

    this._clearMarkers()
    this._removeMap()
    canvas.classList.add("map-home-fallback")
    canvas.innerHTML = this.points.map(point => `
      <a class="map-home-pin-card" href="${this._escape(point.url || "#")}">
        <span>${this._escape(point.type || "point")}</span>
        <strong>${this._escape(point.title || "Hjerterom punkt")}</strong>
        <small>${this._escape(point.subtitle || "")}</small>
      </a>
    `).join("") || `<p class="map-home-empty">Ingen kartpunkter ennå.</p>`
  }

  _escape(value) {
    return String(value || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
  }
}
