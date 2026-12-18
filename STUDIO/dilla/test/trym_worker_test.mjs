import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import vm from "node:vm";

const source = await readFile(new URL("../sw.js", import.meta.url), "utf8");
const scope = "https://trym.example/studio/";
const entry = new URL("dilla.html", scope).href;

function worker({ fetch, put = async () => {}, match = async () => {} }) {
  let onFetch;
  const cache = { put, match };
  vm.runInNewContext(source, {
    URL,
    Response,
    fetch,
    self: {
      registration: { scope },
      addEventListener(type, callback) {
        if (type === "fetch") onFetch = callback;
      }
    },
    location: { origin: new URL(scope).origin },
    caches: { open: async () => cache, match }
  });
  return (url, mode = "navigate") => {
    let response;
    onFetch({ request: { url, mode, method: "GET" }, respondWith: value => { response = value; } });
    return response;
  };
}

test("a successful network response survives a cache quota error", async () => {
  const navigate = worker({
    fetch: async () => new Response("fresh"),
    put: async () => { throw new Error("quota exceeded"); },
    match: async () => new Response("stale")
  });
  assert.equal(await (await navigate(entry)).text(), "fresh");
});

test("offline fallback covers the app entry, not unrelated navigations", async () => {
  const navigate = worker({
    fetch: async () => { throw new Error("offline"); },
    match: async () => new Response("cached app")
  });
  assert.equal(await (await navigate(entry)).text(), "cached app");
  assert.equal(await (await navigate(scope)).text(), "cached app");
  assert.equal(navigate(new URL("notes", scope).href), undefined);
  assert.equal(navigate("https://other.example/dilla.html"), undefined);
});

test("an HTTP error is passed through, not replaced with the cached app", async () => {
  const navigate = worker({
    fetch: async () => new Response("not found", { status: 404 }),
    match: async () => new Response("cached app")
  });
  assert.equal((await navigate(entry)).status, 404);
});

test("an asset cache failure still allows the network response", async () => {
  const request = worker({
    fetch: async () => new Response("network icon"),
    match: async () => { throw new Error("cache unavailable"); }
  });
  assert.equal(await (await request(new URL("icon.svg", scope).href, "no-cors")).text(), "network icon");
});
