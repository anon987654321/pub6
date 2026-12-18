const CACHE = "trym-release-13";
const ASSETS = ["./dilla.html", "./manifest.webmanifest", "./icon.svg", "./icon-maskable.svg"];
const ENTRY = ASSETS[0];
const scopeURL = new URL(self.registration.scope);
const entryURL = new URL(ENTRY, scopeURL);

self.addEventListener("install", event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.addAll(ASSETS)));
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if ((key.startsWith("trym-") || key.startsWith("rg69-")) && key !== CACHE) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

async function cached(request) {
  try {
    const cache = await caches.open(CACHE);
    return await cache.match(request);
  } catch {
    // The cache is optional for online use, including in low-storage mode.
    return undefined;
  }
}

async function navigate(request, isEntry) {
  let response;
  try {
    response = await fetch(request);
  } catch {
    return await cached(ENTRY) || Response.error();
  }
  if (response.ok && isEntry) {
    try {
      const cache = await caches.open(CACHE);
      await cache.put(ENTRY, response.clone());
    } catch {
      // A failed refresh must not replace a successful network response.
      return response;
    }
  }
  return response;
}

async function asset(request) {
  return await cached(request) || fetch(request);
}

self.addEventListener("fetch", event => {
  const { request } = event;
  const url = new URL(request.url);
  if (request.method !== "GET" || url.origin !== scopeURL.origin) return;

  if (request.mode === "navigate") {
    const isEntry = url.pathname === entryURL.pathname;
    if (isEntry || url.pathname === scopeURL.pathname) event.respondWith(navigate(request, isEntry));
    return;
  }

  if (ASSETS.some(path => new URL(path, scopeURL).pathname === url.pathname)) {
    event.respondWith(asset(request));
  }
});
