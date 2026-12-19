import { createRequire } from "node:module"
import { existsSync } from "node:fs"
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises"
import { hostname, tmpdir } from "node:os"
import { join, resolve } from "node:path"

if (["vm23", "brgen"].includes(hostname().toLowerCase().split(".")[0]) ||
    ["MASTER_PRODUCTION", "PUB5_CI_GUARD"].some(key => process.env[key] === "1") ||
    ["/var/db/pub4_vps", "/var/db/pub5_vps"].some(existsSync)) {
  throw new Error("build:pwa is off-host only")
}

const args = process.argv.slice(2)
if (args.length && (args.length !== 1 || args[0] !== "--check")) throw new Error("usage: npm run build:pwa -- [--check]")
const check = args[0] === "--check"
const root = resolve(import.meta.dirname, "../../..", "RAILS")
// Dependencies live with RAILS/package-lock.json, not under MASTER.
const require = createRequire(join(root, "package.json"))
const { build } = require("esbuild")
const { injectManifest } = require("workbox-build")
const { version } = require("workbox-build/package.json")
const apps = ["amber", "brgen", "bsdports"]
const source = join(root, "__shared", "pwa", "service_worker.js")
const temp = await mkdtemp(join(tmpdir(), "pub6-workbox-"))

// Keep the stable shell already in the precache. Editorial images, tenant
// icons, the playlist tunnel and digested assets are cached on demand instead.
// Never precache the signed-in home page or a deployment's asset digests.
const shell = ["404.html", "406-unsupported-browser.html", "422.html", "500.html", "icon.svg", "icon.png",
  "icon-192.png", "icon-mono-192.png", "icon-mono-512.png", "apple-touch-icon.png", "favicon.ico",
  "swiper-bundle.min.css", "fonts/**/*.{woff,woff2}"]

async function compile(app) {
  const bundled = join(temp, `${app}.js`)
  const compiled = join(temp, `${app}-manifest.js`)
  const destination = join(root, app, "app", "views", "pwa", "service-worker.js")
  await build({
    entryPoints: [source], outfile: bundled, bundle: true, minify: true, format: "iife",
    target: ["chrome96", "firefox102", "safari16"], define: { __APP_NAME__: JSON.stringify(app) },
    banner: { js: `/* Workbox ${version} generated for ${app}; npm run build:pwa */` },
  })
  const result = await injectManifest({
    swSrc: bundled, swDest: compiled, globDirectory: join(root, app, "public"),
    globPatterns: [`{${shell.join(",")}}`], globFollow: false,
    globIgnores: ["service-worker.js", "assets/**"],
    additionalManifestEntries: [{ url: "/offline", revision: "offline-v1" }],
    maximumFileSizeToCacheInBytes: 4 * 1024 * 1024,
    manifestTransforms: [async manifest => ({
      manifest: manifest.sort((a, b) => a.url < b.url ? -1 : a.url > b.url ? 1 : 0), warnings: [],
    })],
  })
  if (result.warnings.length) throw new Error(`${app}: ${result.warnings.join("; ")}`)
  console.log(`${app}: ${result.count} precached resources, ${result.size} bytes (static files)`)
  return { destination, body: await readFile(compiled) }
}

try {
  const candidates = []
  for (const app of apps) candidates.push(await compile(app))
  for (const { destination, body } of candidates) {
    if (check) {
      if (!(await readFile(destination)).equals(body)) {
        console.error(`${destination}: stale; run npm run build:pwa`)
        process.exitCode = 1
      }
    } else await writeFile(destination, body)
  }
} finally {
  await rm(temp, { recursive: true, force: true })
}
