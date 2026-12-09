"use strict";

// Only public static assets. Never cache a connected page or operator data.
const CACHE = "master-static-__MASTER_ASSET_VERSION__";
const STATIC = ["/offline", "/particles.js", "/speech.js", "/fonts/JetBrainsMonoNerdFont-Regular.woff2", "/manifest.webmanifest", "/icon.svg"];

self.addEventListener("install", event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.addAll(
    STATIC.map(path => new Request(path, { credentials: "omit", cache: "reload" }))
  )));
});
self.addEventListener("activate", event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(keys
    .filter(key => key.startsWith("master-static-") && key !== CACHE)
    .map(key => caches.delete(key)))));
});
self.addEventListener("fetch", event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== "GET" || url.origin !== self.location.origin || url.search) return;
  const fallback = request.mode === "navigate" && url.pathname === "/" ? "/offline" :
    STATIC.includes(url.pathname) ? url.pathname : null;
  if (!fallback) return;
  event.respondWith(fetch(request).catch(async error => {
    const cached = await (await caches.open(CACHE)).match(fallback);
    if (!cached) throw error;
    return cached;
  }));
});
