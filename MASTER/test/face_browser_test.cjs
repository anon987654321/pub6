"use strict";

// Opt-in integration test: Node, Playwright, Ruby and WEBrick.
// Uses only loopback services and temporary test credentials.
const { test } = require("node:test");
const assert = require("node:assert/strict");
let playwright;
try {
  playwright = require("playwright");
} catch (error) {
  console.log(`capability: playwright unavailable (${error.code || error.message}); install it to run the browser journeys`);
  process.exit(0);
}
const { chromium, firefox, webkit } = playwright;
const { spawn } = require("node:child_process");
const { mkdtemp, rm } = require("node:fs/promises");
const { readFileSync, writeFileSync } = require("node:fs");
const { randomBytes } = require("node:crypto");
const { tmpdir, hostname } = require("node:os");
const { join } = require("node:path");
const { setTimeout: delay } = require("node:timers/promises");

const root = join(__dirname, "../..");
const origin = "http://127.0.0.1:53188";
const token = randomBytes(32).toString("hex");
const engine = process.env.MASTER_FACE_ENGINE || "webkit";
const engines = { webkit, firefox, chromium };
// One stall bound for every frame window: a longer gap is a freeze a visitor
// can see, and the idle cadence and the arrival share it.
const STALL_MS = 1500;

function refuseProduction() {
  assert.ok(!["vm23", "brgen"].includes(hostname().split(".")[0].toLowerCase()), "production host");
  assert.notEqual(process.env.MASTER_PRODUCTION, "1");
  assert.notEqual(process.getuid?.(), 0, "run as an unprivileged user");
}

async function startService(state) {
  const command = 'app = Master::Web.new(port: 53188, token: ENV.fetch("FACE_TEST_TOKEN"), provider: nil); ' +
    'Master::Web.serve_loopback(app, port: 53188)';
  const service = spawn("ruby", ["-I", "MASTER/lib", "-r", "master", "-r", "master/web", "-e", command], {
    cwd: root,
    env: { PATH: process.env.PATH, HOME: state, XDG_STATE_HOME: state, FACE_TEST_TOKEN: token },
    stdio: "inherit"
  });
  return service;
}

async function ready(service) {
  for (let i = 0; i < 60; i++) {
    assert.equal(service.exitCode, null, "Ruby server exited before readiness");
    try {
      const response = await fetch(origin + "/up");
      if (response.ok) return;
    } catch (error) {
      if (!(error instanceof TypeError)) throw error;
    }
    await delay(100);
  }
  throw new Error("Ruby server did not become ready");
}

async function stopService(service) {
  if (!service || service.exitCode !== null || service.signalCode !== null) return;
  const exited = new Promise(resolve => service.once("exit", resolve));
  service.kill("SIGTERM");
  await Promise.race([exited, delay(3000, undefined, { ref: false })]);
  if (service.exitCode === null && service.signalCode === null) {
    service.kill("SIGKILL");
    await exited;
  }
}

async function pageFor(browser, viewport, reducedMotion = "no-preference") {
  const page = await browser.newPage({ viewport, reducedMotion });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  return page;
}

async function openSettings(page) {
  const settings = page.getByRole("button", { name: "Settings", exact: true });
  if (!await settings.isVisible()) await page.getByRole("button", { name: "Show menu", exact: true }).click();
  await settings.click();
}

async function checkLayouts(browser) {
  for (const [width, height] of [[1280, 800], [390, 844], [320, 568]]) {
    const page = await pageFor(browser, { width, height }, "reduce");
    try {
      await page.goto(origin);
      await page.locator("#connect").waitFor({ state: "visible" });
      await page.locator("#token").fill(token);
      await page.locator("#connect").click();
      await page.waitForFunction(() => ready);
      const drawnSignal = await page.evaluate(() => new Promise(resolve => {
        const draw = renderer.draw;
        renderer.draw = state => {
          renderer.draw = draw;
          draw(state);
          resolve(state.signal);
        };
      }));
      const state = await page.evaluate(() => ({
        mode: renderer.mode(), frame, frameTimer, mask, maskTimer,
        canvases: document.querySelectorAll("canvas").length,
        overflow: document.documentElement.scrollWidth > innerWidth,
        heightOverflow: document.documentElement.scrollHeight > innerHeight,
        separated: document.querySelector("canvas").getBoundingClientRect().bottom <=
          document.querySelector("footer").getBoundingClientRect().top + 1
      }));
      assert.equal(state.canvases, 1);
      assert.equal(state.overflow, false);
      assert.equal(state.heightOverflow, false);
      assert.equal(state.separated, true);
      assert.equal(drawnSignal, 0);
      assert.equal(state.mask, 0);
      assert.equal(state.maskTimer, 0);
      assert.ok(["webgl", "canvas2d"].includes(state.mode));
      assert.equal(await page.locator("header button").count(), 1);
      assert.equal(await page.locator("header button").getAttribute("id"), "mic");
      assert.equal(await page.locator("#boot-details").isVisible(), false);
      assert.equal(await page.locator("#mic[data-delivered]").count(), 0);
      assert.equal(await page.locator("#send").isVisible(), false);
      await page.locator("#command").fill("/help");
      assert.equal(await page.locator("#send").isVisible(), true);
      await page.locator("#command").fill("");
      assert.equal(await page.locator("#settings-panel").isVisible(), false);
      await openSettings(page);
      assert.deepEqual(await page.locator("#settings").evaluate(el => {
        const style = getComputedStyle(el);
        return [style.paddingLeft, style.paddingRight];
      }), ["20px", "20px"]);
      // Reduced motion keeps the head in place but alive; Motion stops and starts it.
      assert.equal(await page.evaluate(() => !paused && calm()), true);
      await page.waitForFunction(previous => lastDraw > previous, await page.evaluate(() => lastDraw));
      assert.equal(await page.locator("#transcript").isVisible(), false);
      assert.equal(await page.locator("#boot-details").isVisible(), true);
      await page.getByText("Boot log", { exact: true }).click();
      assert.match(await page.locator("#boot-details pre").textContent(), /constitution/);
      await page.getByText("Boot log", { exact: true }).click();
      await page.getByRole("button", { name: "Pause motion" }).click();
      assert.equal(await page.evaluate(() => paused), true);
      await page.getByRole("button", { name: "Resume motion" }).click();
      assert.equal(await page.evaluate(() => paused), false);
      await page.keyboard.press("Escape");
      assert.equal(await page.locator("#settings-panel").isVisible(), false);
      assert.equal(await page.locator("#settings").evaluate(el => document.activeElement === el), true);
      console.log("face0: " + width + "x" + height + " " + state.mode + " PASS");
    } finally {
      if (await page.locator("#command").isEnabled()) {
        await page.locator("#command").fill("/quit");
        await page.locator("#send").click();
        await page.locator("#connect").waitFor({ state: "visible" });
      }
      await page.close();
    }
  }
}

async function authenticate(page) {
  await page.locator("#token").fill("wrong");
  await page.locator("#connect").click();
  await page.waitForFunction(() => document.querySelector("#status").textContent === "master0: Access token rejected.");
  assert.equal(await page.locator("#token").inputValue(), "");
  // The refusal reads at the field: marked invalid, described by the status
  // line one row above, and focused so the operator can retype at once.
  assert.equal(await page.locator("#token").getAttribute("aria-invalid"), "true");
  assert.equal(await page.locator("#token").getAttribute("aria-describedby"), "status");
  assert.equal(await page.locator("#token").evaluate(el => document.activeElement === el), true);
  assert.ok(await page.evaluate(() => {
    const field = document.getElementById("token").getBoundingClientRect();
    const status = document.getElementById("status").getBoundingClientRect();
    return status.bottom <= field.top && field.top - status.bottom <= 16;
  }), "the refusal message must sit one row above the field");
  console.log("face0: a refused token reports at the field (aria-invalid, described by the adjacent status) PASS");
  await page.locator("#token").fill(token);
  assert.equal(await page.locator("#token").getAttribute("aria-invalid"), null, "typing clears the invalid mark");
  await page.locator("#token").press("Enter");
  await page.waitForFunction(() => ready);
  assert.equal(await page.locator("#token").inputValue(), "");
  // A busy server is retried without a click, and the prompt takes the cursor.
  await page.route("**/turn", route => route.fulfill({ status: 409, contentType: "application/json", body: JSON.stringify({ error: "another turn is active" }) }), { times: 1 });
  await page.reload();
  await page.waitForFunction(() => ready);
  assert.equal(await page.locator("#command").evaluate(el => document.activeElement === el), true);
  await page.locator("#command").fill("/help");
}

async function checkRequest(page) {
  let release, seen, submissions = 0;
  const pending = new Promise(resolve => { release = resolve; });
  const intercepted = new Promise(resolve => { seen = resolve; });
  await page.route("**/turn", async route => {
    if (route.request().postDataJSON().text === "/help") submissions++;
    seen(); await pending; await route.continue();
  });
  try {
    await page.locator("#send").click();
    await intercepted;
    await page.waitForFunction(() => turnBusy && signal > .8);
    assert.equal(await page.locator("#send").isDisabled(), true);
    assert.equal(await page.locator("#command").evaluate(el => el.readOnly), true);
    assert.match(await page.locator("#status").textContent(), /running|thinking/);
    await page.evaluate(() => terminal.requestSubmit());
    assert.equal(submissions, 1, "a busy terminal must not submit a duplicate turn");
    console.log("face0: immediate acknowledgement and truthful busy state PASS");
  } finally {
    release();
  }
  await page.waitForFunction(() => !turnBusy && document.querySelector("#transcript").textContent.includes("/help"));
  assert.equal(submissions, 1);
  assert.equal(await page.locator("#command").evaluate(el => el.readOnly), false);
  assert.match(await page.locator("#status").textContent(), /ready/);
  console.log("face0: duplicate-submit prevention and idle recovery PASS");
  assert.equal(await page.locator("#token").isVisible(), false);
  assert.equal(await page.locator("#token").inputValue(), "");
  await page.waitForFunction(() => (frame !== 0 || frameTimer !== 0) && signal < .001);
  assert.equal(await page.evaluate(() => document.querySelector("canvas").getBoundingClientRect().bottom <=
    document.querySelector("footer").getBoundingClientRect().top + 1), true);
  assert.equal(await page.evaluate(() => document.documentElement.scrollHeight <= innerHeight), true);
}

async function checkStopSemantics(page) {
  const command = page.locator("#command");
  const stop = page.getByRole("button", { name: "Stop after current model call", exact: true });
  let release, turnId, stopped = false;
  const pending = new Promise(resolve => { release = resolve; });
  const handler = async route => {
    const request = route.request().postDataJSON();
    if (request.text === "stop fixture") {
      turnId = request.turn_id;
      await pending;
      return route.fulfill({ json: { status: "INCONCLUSIVE", reply: "", reason: "cancelled at model boundary; provider-side cancellation unverified" } });
    }
    if (request.text === "/stop" && request.turn_id === turnId) {
      stopped = true;
      await route.fulfill({ json: { status: "PASS", reply: "", output: "", reason: "stop requested; provider may still be computing" } });
      release();
      return;
    }
    return route.fallback();
  };
  await page.route("**/turn", handler);
  try {
    await command.fill("stop fixture");
    await page.locator("#send").click();
    await stop.waitFor({ state: "visible" });
    await stop.click();
    await page.waitForFunction(() => !turnBusy);
    assert.equal(stopped, true);
    assert.equal(await command.inputValue(), "stop fixture");
    assert.equal(await stop.isVisible(), false);
    assert.match(await page.locator("#status").textContent(), /provider-side cancellation unverified/);
    assert.match(await page.locator("#transcript .turn").last().locator(".asked").textContent(), /% stop fixture\n$/);
    console.log("face0: honest stop PASS");
  } finally {
    release();
    await page.unroute("**/turn", handler);
  }
}

async function checkMobileRecovery(page) {
  const command = page.locator("#command");
  await command.fill("draft\nsecond line");
  await openSettings(page);
  await page.getByRole("button", { name: "Previous command" }).click();
  assert.equal(await command.inputValue(), "/help");
  await openSettings(page);
  await page.getByRole("button", { name: "Next command" }).click();
  assert.equal(await command.inputValue(), "draft\nsecond line");
  let draftAttempts = 0;
  const expireDraft = route => {
    const request = route.request().postDataJSON();
    if (request.text !== "draft\nsecond line") return route.fallback();
    draftAttempts++;
    return route.fulfill({ status: draftAttempts === 1 ? 401 : 500, contentType: "application/json",
      body: JSON.stringify({ error: draftAttempts === 1 ? "session expired" : "duplicate draft submission" }) });
  };
  await page.route("**/turn", expireDraft);
  await page.locator("#send").click();
  await page.locator("#connect").waitFor({ state: "visible" });
  assert.equal(await command.inputValue(), "draft\nsecond line");
  assert.equal(await page.locator("#transcript").isVisible(), false);
  await page.locator("#token").fill(token);
  await page.locator("#connect").click();
  await page.waitForFunction(() => ready);
  assert.equal(await command.inputValue(), "draft\nsecond line");
  assert.equal(await page.locator("#transcript").isVisible(), true);
  assert.equal(draftAttempts, 1, "reconnect must not resubmit the preserved draft");
  await page.unroute("**/turn", expireDraft);
  console.log("face0: reconnect without duplicate turn PASS");
  await command.fill("/new");
  await page.locator("#send").click();
  await page.waitForFunction(() => !turnBusy && history.length === 0);
  assert.equal(await command.isEnabled(), true);
  assert.equal(await page.locator("#transcript").isVisible(), false);
}

async function checkConversationShape(page) {
  const reply = '`unclosed\n\n  indented æ\n<em>literal</em>\n\n```ruby\n  puts "hei"\n```\n`unclosed';
  await page.route("**/turn", route => {
    const request = route.request().postDataJSON();
    if (request.text !== "format fixture") return route.fallback();
    return route.fulfill({ json: { status: "PASS", reply, reason: "fixture", lane: "public" } });
  });
  await page.locator("#command").fill("format fixture");
  await page.locator("#send").click();
  await page.waitForFunction(() => !turnBusy && document.querySelector("#transcript .turn"));
  const turn = page.locator("#transcript .turn").last();
  assert.match(await turn.textContent(), /`unclosed\n\n  indented æ\n<em>literal<\/em>\n\n  puts "hei"\n`unclosed\n$/u);
  assert.equal(await turn.locator("em").count(), 0);
  assert.equal(await page.locator("#transcript").evaluate(el => getComputedStyle(el).whiteSpace), "pre-wrap");
}

async function checkAccessibleControls(page) {
  await openSettings(page);
  assert.equal(await page.getByRole("button", { name: /\S/ }).count(), await page.locator("button:visible").count());
  assert.equal(await page.getByRole("textbox", { name: "MASTER command" }).isVisible(), true);
  await page.keyboard.press("Escape");
  if (engine !== "chromium") return;
  await page.emulateMedia({ forcedColors: "active" });
  assert.equal(await page.evaluate(() => matchMedia("(forced-colors: active)").matches), true);
  await page.keyboard.press("Shift+Tab");
  await page.locator("#command").focus();
  assert.equal(await page.locator("#command").evaluate(el => getComputedStyle(el).outlineStyle), "solid");
}

async function checkFallback(page) {
  assert.equal(await page.evaluate(() => renderer.mode()), "webgl", "WebGL required to prove context-loss recovery");
  await page.evaluate(() => {
    document.querySelector("canvas").getContext("webgl").getExtension("WEBGL_lose_context").loseContext();
  });
  await page.waitForFunction(() => renderer.mode() === "canvas2d");
  assert.equal(await page.locator("canvas").count(), 1);
}

async function checkPreview(page) {
  await page.goto(origin + "/preview");
  await openSettings(page);
  for (const id of ["terminal", "mic", "cam", "tts"]) {
    assert.equal(await page.locator("#" + id).isVisible(), false);
  }
  assert.equal(await page.getByRole("button", { name: /motion/i }).isVisible(), true);
  assert.equal(await page.locator("#open-master").isVisible(), true);
}

async function stubMicrophone(page) {
  await page.addInitScript(() => {
    Object.defineProperty(navigator, "mediaDevices", {
      value: { getUserMedia: async () => ({ getTracks: () => [{ stop() {} }] }) }
    });
    window.AudioContext = class {
      async resume() {}
      async close() {}
      createAnalyser() { return { getByteTimeDomainData: samples => samples.fill(128) }; }
      createMediaStreamSource() { return { connect() {} }; }
    };
    window.SpeechRecognition = class {
      get processLocally() { return true; }
      set processLocally(value) { if (!value) throw new Error("expected on-device recognition"); }
      static async available() { return "available"; }
      start() { window.testRecognition = this; }
      abort() { window.testRecognition = null; }
    };
  });
}

async function checkVoiceIndicator(page) {
  await page.route("**/turn", async route => {
    const { text } = route.request().postDataJSON();
    if (text !== "voice success" && text !== "voice failure") return route.fallback();
    await route.fulfill({ json: text === "voice success" ?
      { status: "PASS", reply: "Model fixture", reason: "public reply", lane: "public" } :
      { status: "INCONCLUSIVE", reply: "", reason: "no model", lane: "public" } });
  });
  const mic = page.locator("#mic");
  const delivered = page.locator("#mic[data-delivered]");
  assert.equal(await page.getByRole("button", { name: "Voice", exact: true }).isVisible(), true);
  // Dictation appends to the draft, and the stop check keeps its cancelled
  // draft; start empty so each utterance is the fixture text alone.
  await page.locator("#command").fill("");
  await mic.click();
  await page.waitForFunction(() => !!window.testRecognition);
  assert.equal(await mic.getAttribute("aria-pressed"), "true");
  assert.equal(await delivered.count(), 0);
  for (const text of ["voice failure", "voice success"]) {
    await page.waitForFunction(() => !!window.testRecognition && !turnBusy);
    await page.evaluate(() => window.testRecognition.onspeechstart());
    assert.equal(await page.locator("#mic[data-hearing]").count(), 1);
    assert.equal(await delivered.count(), 0);
    await page.evaluate(text => {
      const result = Object.assign([{ transcript: text }], { isFinal: true });
      window.testRecognition.onresult({ resultIndex: 0, results: [result] });
    }, text);
    await page.waitForFunction(() => !turnBusy);
    assert.equal(await delivered.count(), Number(text === "voice success"));
    if (text === "voice success" && engine === "chromium") {
      // The mic state now fades in over .3s; sample after it settles.
      await page.waitForTimeout(400);
      const fill = await mic.evaluate(el => getComputedStyle(el, "::before").backgroundColor);
      assert.notEqual(fill, "rgba(0, 0, 0, 0)");
    }
  }
  await mic.click();
  assert.equal(await delivered.count(), 0);
  assert.equal(await mic.getAttribute("aria-pressed"), "false");
}

async function checkInteraction(browser) {
  const page = await pageFor(browser, { width: 390, height: 844 });
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));
  try {
    await stubMicrophone(page);
    await page.goto(origin);
    await page.locator("#connect").waitFor({ state: "visible" });
    await page.waitForFunction(() => performance.now() - origin >= 5300 && (frame !== 0 || frameTimer !== 0));
    assert.ok(await page.evaluate(() => signal < .001));
    const first = await page.evaluate(() => lastDraw);
    await page.waitForFunction(previous => lastDraw > previous, first);
    await page.mouse.move(350, 100);
    await page.waitForFunction(() => gazeX > .5 && gazeY < -.5);
    await page.evaluate(() => {
      tiltEnabled = true;
      resetTilt();
      orient({ beta: 30, gamma: 0 });
      orient({ beta: 42, gamma: 18 });
    });
    await page.waitForFunction(() => gazeX > .4 && gazeY > .2);
    await page.evaluate(() => { tiltEnabled = false; resetTilt(); });
    await page.waitForFunction(() => Math.abs(gazeX) < .05 && Math.abs(gazeY) < .05);
    // Exercise the full alternate without waiting for the idle interval.
    const alternate = await page.evaluate(() => {
      const targets = maskTargets();
      const now = performance.now();
      maskStarted = now - 4000;
      draw(now);
      const full = mask;
      draw(now, true);
      return { count: targets.length, finite: targets.every(p => Object.values(p).every(Number.isFinite)),
        phases: [0, 2, 4, 10, 12, 14].map(idleMaskPhase), full, restored: mask, canvases: document.querySelectorAll("canvas").length };
    });
    assert.deepEqual(alternate, { count: 3800, finite: true, phases: [0, .5, 1, 1, .5, 0], full: 1, restored: 0, canvases: 1 });
    // A system reduced-motion change cancels a live morph and its timer.
    await page.evaluate(() => {
      mask = 1;
      maskStarted = performance.now() - 4000;
      scheduleMask();
    });
    await page.emulateMedia({ reducedMotion: "reduce" });
    await page.waitForFunction(() => calm() && mask === 0 && maskStarted === null && maskTimer === 0);
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await page.waitForFunction(() => !calm());
    // A pending voice lookup must not resurrect cancelled or superseded speech.
    const speechRace = await page.evaluate(async () => {
      const queued = [], callbacks = [];
      let voices = [], loaded, words = 0;
      const synthesis = {
        getVoices: () => voices,
        addEventListener: (_name, callback) => { loaded = callback; },
        cancel: () => {},
        speak: utterance => queued.push(utterance)
      };
      const engine = localSpeech({
        speechSynthesis: synthesis,
        SpeechSynthesisUtterance: class { constructor(text) { this.text = text; } }
      }, () => {}, () => {}, "en-US", () => words++);
      const stale = engine.speak("stale", () => callbacks.push("stale"));
      engine.stop();
      voices = [{ name: "Local", lang: "en-US", localService: true }];
      loaded();
      await stale;
      await engine.speak("old", () => callbacks.push("old"));
      await engine.speak("new", () => callbacks.push("new"));
      queued[0].onboundary({ name: "word" });
      queued[0].onend();
      queued[1].onboundary({ name: "word" });
      queued[1].onend();
      return { queued: queued.map(item => item.text), callbacks, words, busy: engine.busy() };
    });
    assert.deepEqual(speechRace, { queued: ["old", "new"], callbacks: ["new"], words: 1, busy: false });
    // Exercise the real Canvas2D rasterizer at the browser backing resolution.
    const stipple = await page.evaluate(() => {
      const results = [];
      {
        const canvas = document.createElement("canvas");
        Object.defineProperty(canvas, "getBoundingClientRect", { value: () => ({ width: 540, height: 440 }) });
        // Disable WebGL only on the clone, recording the actual Canvas2D marks.
        canvas.cloneNode = () => {
          const clone = document.createElement("canvas");
          clone.getContext = () => null;
          return clone;
        };
        const context = canvas.getContext("2d");
        const draws = [];
        context.fillRect = (...args) => draws.push(args);
        const face = particleRenderer(canvas);
        const state = { t: 0, settle: 1, turn: 0, breath: 1, signal: 0, mask: 0, ripple: 0 };
        face.draw(state);
        const first = draws.splice(0);
        face.draw(state);
        results.push(first.length === 3801 && JSON.stringify(first) === JSON.stringify(draws) &&
          first.slice(1).every(mark => mark.every(Number.isInteger) && mark[2] >= 1 && mark[2] === mark[3]));
      }
      return results.every(Boolean);
    });
    assert.equal(stipple, true);
    const font = await page.evaluate(async () => {
      const faces = await document.fonts.load('400 14px "JetBrainsMono Nerd Font"');
      const style = getComputedStyle(document.querySelector("#command"));
      return { loaded: faces.some(face => face.status === "loaded"), family: style.fontFamily,
        ligatures: style.fontVariantLigatures };
    });
    assert.equal(font.loaded, true);
    assert.match(font.family, /JetBrainsMono Nerd Font/);
    assert.equal(font.ligatures, "none");
    await authenticate(page);
    await checkRequest(page);
    assert.equal(await page.locator("body").evaluate(el => el.classList.contains("conversing")), true);
    await openSettings(page);
    await page.getByRole("button", { name: "Larger conversation" }).click();
    assert.equal(await page.locator("body").evaluate(el => el.classList.contains("focus-output")), true);
    assert.equal(await page.locator("#transcript").evaluate(el => document.activeElement === el), true);
    await page.keyboard.press("Escape");
    assert.equal(await page.locator("body").evaluate(el => el.classList.contains("focus-output")), false);
    await checkMobileRecovery(page);
    await checkConversationShape(page);
    await checkAccessibleControls(page);
    await openSettings(page);
    await page.locator("#command").focus();
    assert.equal(await page.locator("#command").evaluate(el => document.activeElement === el), true);
    await page.getByRole("button", { name: "About", exact: true }).click();
    assert.equal(await page.locator("#info-panel").isVisible(), true);
    await openSettings(page);
    assert.equal(await page.locator("#info-panel").isVisible(), false);
    await page.getByText("Boot log", { exact: true }).click();
    assert.match(await page.locator("#boot-details pre").textContent(), /constitution/);
    await page.getByRole("button", { name: "Pause motion" }).click();
    assert.equal(await page.evaluate(() => frame), 0);
    assert.equal(await page.evaluate(() => frameTimer), 0);
    await page.emulateMedia({ reducedMotion: "reduce" });
    await checkStopSemantics(page);
    await checkFallback(page);
    await page.keyboard.press("Escape");
    await checkVoiceIndicator(page);
    await page.locator("#command").fill("/quit");
    await page.locator("#send").click();
    await page.locator("#connect").waitFor({ state: "visible" });
    await page.reload();
    await page.locator("#connect").waitFor({ state: "visible" });
    assert.equal(await page.locator("#command").isDisabled(), true);
    await checkPreview(page);
    await page.goto(origin + "/offline");
    assert.equal(await page.locator("#terminal").isVisible(), false);
    assert.match(await page.locator("#status").textContent(), /Offline; inference unavailable/);
    assert.equal(await page.getByRole("link", { name: "Reconnect" }).isVisible(), true);
    assert.deepEqual(errors, []);
  } finally {
    await page.close();
  }
}

test(`MASTER breathes, follows input, restores sessions and recovers in ${engine}`, { timeout: 60000 }, async () => {
  assert.ok(Object.hasOwn(engines, engine), "MASTER_FACE_ENGINE must be webkit, firefox or chromium");
  refuseProduction();
  // An existing listener must never be mistaken for this test's service.
  try {
    await fetch(origin + "/up", { signal: AbortSignal.timeout(1000) });
    assert.fail("staging port already in use");
  } catch (error) {
    if (!(error instanceof TypeError)) throw error;
  }
  const state = await mkdtemp(join(tmpdir(), "master-face-test-"));
  let service, browser;
  try {
    service = await startService(state);
    await ready(service);
    const options = engine === "chromium" ? {
      args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
      ...(process.env.MASTER_FACE_EXECUTABLE ? { executablePath: process.env.MASTER_FACE_EXECUTABLE } : {}),
    } : {};
    browser = await engines[engine].launch(options);
    console.log(`browser0: ${engine} ${browser.version()}`);
    await checkLayouts(browser);
    await checkInteraction(browser);
  } finally {
    if (browser) await browser.close();
    await stopService(service);
    await rm(state, { recursive: true, force: true });
  }
});

// Chapter 13 surfaces: the wordmarks stay original, the products keep their
// own identities, the face's operational output carries the dmesg aesthetic,
// and the breathing is throttled and calm under reduced motion. Chromium
// only, because the measurements are pixel- and timing-honest there.
const AMBER_LOGO = join(root, "RAILS/amber/app/views/shared/_logo.html.erb");
const BIZ_DOCUMENT = join(root, "BIZ/fetat.html");

function renderAmberLogo() {
  const erb = readFileSync(AMBER_LOGO, "utf8");
  const svg = erb.slice(erb.indexOf("<svg"), erb.indexOf("</svg>") + 6);
  const rendered = svg
    .replace("<%= view_box %>", "0 0 1000 500")
    .replaceAll("<%= id_prefix %>", "amber-logo")
    .replace(/<%= tag\.attributes\(naming\) %>/, 'role="img" aria-label="amber"')
    .replace(/<% unless decorative %><title><%= t\("amber\.logo_aria"\) %><\/title><% end %>/, "<title>amber</title>")
    .replace(/<%#[\s\S]*?%>/g, "");
  if (/<%/.test(rendered)) throw new Error("unrendered ERB remains in the amber logo");
  return rendered;
}

// The mark the shared partial renders: type only, city name, no TLD.
const brgenMarkPage = `<!doctype html><meta charset="utf-8"><body>` +
  `<header><a href="/" class="brand_mark brgen_logo_mark">` +
  `<span class="brand_text">brgen<span class="brand_text__particles" aria-hidden="true">brgen</span></span>` +
  `</a></header></body>`;

async function sampleMotion(page, limit) {
  return page.evaluate(async span => {
    const times = [];
    const breaths = [];
    const draw = renderer.draw;
    renderer.draw = state => { times.push(performance.now()); breaths.push(state.breath); draw.call(renderer, state); };
    await new Promise(resolve => setTimeout(resolve, span));
    renderer.draw = draw;
    const deltas = times.slice(1).map((time, index) => time - times[index]).sort((a, b) => a - b);
    return {
      draws: times.length,
      median: deltas[Math.floor(deltas.length / 2)] || 0,
      worst: deltas[deltas.length - 1] || 0,
      samples: breaths.length,
      breathDeviation: breaths.length ? Math.max(...breaths.map(value => Math.abs(value - 1))) : 0
    };
  }, limit);
}

async function connect(page) {
  await page.goto(origin);
  await page.locator("#connect").waitFor({ state: "visible" });
  await page.locator("#token").fill(token);
  await page.locator("#connect").click();
  await page.waitForFunction(() => ready);
}

// A product page: the same loopback-only route guard the face pages use, so
// a document's font links cannot reach the network during a measurement.
async function plainPage(browser, options = {}) {
  const page = await browser.newPage(options);
  await page.route("**/*", route => route.abort());
  return page;
}

async function checkWordmarks(browser) {
  // Amber's logo renders from fixed geometry: the static-ink rect and the
  // hairlines survive rasterization with fonts and network off, so the
  // wordmark cannot drift with a theme or a missing typeface.
  const page = await plainPage(browser);
  try {
    await page.setContent(`<!doctype html><meta charset="utf-8"><div id="mark">${renderAmberLogo()}</div>`);
    const identity = await page.evaluate(() => new Promise(resolve => {
      const svg = document.querySelector("#mark svg");
      const geometry = {
        viewBox: svg.getAttribute("viewBox"),
        glyphs: svg.querySelectorAll("defs > path").length,
        clipUses: svg.querySelectorAll("clipPath use").length,
        hairlines: svg.querySelectorAll("path[stroke]").length,
        rectFill: svg.querySelector("rect").getAttribute("fill"),
        label: svg.getAttribute("aria-label"),
        title: svg.querySelector("title") ? svg.querySelector("title").textContent : ""
      };
      const image = new Image();
      image.onload = () => {
        const canvas = document.createElement("canvas");
        canvas.width = 1000;
        canvas.height = 500;
        const ctx = canvas.getContext("2d");
        ctx.drawImage(image, 0, 0, 1000, 500);
        const { data } = ctx.getImageData(0, 100, 1000, 300);
        let peach = 0, white = 0;
        for (let i = 0; i < data.length; i += 4) {
          if (data[i + 3] < 200) continue;
          const [r, g, b] = [data[i], data[i + 1], data[i + 2]];
          if (Math.abs(r - 255) < 12 && Math.abs(g - 185) < 12 && Math.abs(b - 153) < 12) peach++;
          if (r > 240 && g > 240 && b > 240) white++;
        }
        resolve({ ...geometry, peach, white });
      };
      image.src = "data:image/svg+xml;base64," + btoa(svg.outerHTML);
    }));
    assert.equal(identity.viewBox, "0 0 1000 500");
    assert.equal(identity.glyphs, 6);
    assert.equal(identity.clipUses, 6);
    assert.equal(identity.hairlines, 9);
    assert.equal(identity.rectFill, "#ffb999");
    assert.equal(identity.label, "amber");
    assert.equal(identity.title, "amber");
    assert.ok(identity.peach > 5000, "the word renders from fixed ink, not a webfont");
    assert.ok(identity.white > 200, "the retro hairlines survive rasterization");
    console.log(`face0: amber wordmark ${identity.glyphs} glyphs ${identity.peach} peach px PASS`);
  } finally {
    await page.close();
  }

  // Brgen's mark is the city name alone: the accessible name is the wordmark,
  // the grain overlay stays aria-hidden, and nothing decorative rides along.
  const page2 = await plainPage(browser);
  try {
    await page2.setContent(brgenMarkPage);
    const link = page2.getByRole("link", { name: "brgen", exact: true });
    assert.equal(await link.count(), 1);
    const mark = await page2.evaluate(() => {
      const anchor = document.querySelector(".brgen_logo_mark");
      const grain = anchor.querySelector(".brand_text__particles");
      const family = getComputedStyle(anchor).fontFamily;
      const masterTokens = ["--color-active", "--color-danger", "--spinner-tint", "--bg"]
        .map(name => [name, getComputedStyle(document.documentElement).getPropertyValue(name)])
        .filter(([, value]) => value && value.trim());
      return {
        text: anchor.querySelector(".brand_text").childNodes[0].textContent,
        grainHidden: grain.getAttribute("aria-hidden"),
        canvases: document.querySelectorAll("canvas").length,
        transcript: document.querySelectorAll("#transcript").length,
        family,
        masterTokens
      };
    });
    assert.equal(mark.text, "brgen");
    assert.equal(mark.grainHidden, "true");
    assert.equal(mark.canvases, 0);
    assert.equal(mark.transcript, 0);
    assert.doesNotMatch(mark.family, /JetBrainsMono/);
    assert.deepEqual(mark.masterTokens, [], "master's terminal tokens never reach the product mark");
    console.log("face0: brgen wordmark type-only PASS");
  } finally {
    await page2.close();
  }
}

async function checkProductIndependence(browser) {
  // A BIZ document keeps its own serif identity: the terminal face's
  // monospace and token vocabulary stay out of the product surface.
  const page = await plainPage(browser);
  try {
    await page.setContent(readFileSync(BIZ_DOCUMENT, "utf8"));
    const surface = await page.evaluate(() => {
      const prose = document.querySelector("p, li, td") || document.body;
      const code = document.querySelector("code");
      const masterTokens = ["--color-active", "--color-danger", "--spinner-tint"]
        .map(name => [name, getComputedStyle(document.documentElement).getPropertyValue(name)])
        .filter(([, value]) => value && value.trim());
      return {
        proseFamily: getComputedStyle(prose).fontFamily,
        codeFamily: code ? getComputedStyle(code).fontFamily : "",
        transcript: document.querySelectorAll("#transcript").length,
        dotNav: document.querySelectorAll(".dot_nav").length,
        masterTokens
      };
    });
    assert.match(surface.proseFamily, /Source Serif 4|serif/);
    assert.doesNotMatch(surface.proseFamily, /JetBrainsMono/);
    if (surface.codeFamily) assert.doesNotMatch(surface.codeFamily, /JetBrainsMono/);
    assert.equal(surface.transcript, 0);
    assert.equal(surface.dotNav, 0);
    assert.deepEqual(surface.masterTokens, []);
    console.log("face0: biz document keeps its serif identity PASS");
  } finally {
    await page.close();
  }
}

async function checkFaceAesthetics(browser) {
  // The transcript is the operational surface: monospace, token ink, plain
  // source: message lines, no decorative bytes.
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  try {
    await connect(page);
    await page.evaluate(() => append("web0: PASS 4 aesthetic floors measured"));
    await page.waitForFunction(() => document.getElementById("transcript").textContent.includes("PASS"));
    const aesthetics = await page.evaluate(() => {
      const transcript = document.getElementById("transcript");
      const style = getComputedStyle(transcript);
      const noise = [...transcript.textContent].some(ch => {
        const code = ch.codePointAt(0);
        return (code >= 0x2500 && code <= 0x257F) || (code >= 0x2600 && code <= 0x27BF) ||
               (code >= 0x1F300 && code <= 0x1FAFF);
      });
      const token = getComputedStyle(document.documentElement).getPropertyValue("--text").trim();
      const channel = token.match(/^#([0-9a-f]{6})$/i);
      const expected = channel ? [1, 3, 5].map(at => parseInt(channel[1].slice(at, at + 2), 16)) : null;
      const measured = style.color.match(/\d+/g).slice(0, 3).map(Number);
      const inkMatch = expected && expected.every((part, at) => Math.abs(part - measured[at]) <= 2);
      return {
        hidden: transcript.hidden,
        line: transcript.textContent.trim().split("\n").find(line => line.includes("PASS")),
        font: style.fontFamily,
        noise,
        inkMatch
      };
    });
    assert.equal(aesthetics.hidden, false);
    assert.match(aesthetics.line, /^web0: PASS 4 aesthetic floors/);
    assert.match(aesthetics.font, /JetBrainsMono/);
    assert.equal(aesthetics.noise, false, "the operational surface stays free of decorative bytes");
    assert.equal(aesthetics.inkMatch, true, "transcript ink is the shared token, not a local guess");
    console.log("face0: transcript carries the dmesg aesthetic PASS");
  } finally {
    if (await page.locator("#command").isEnabled()) {
      await page.locator("#command").fill("/quit");
      await page.locator("#send").click();
      await page.locator("#connect").waitFor({ state: "visible" });
    }
    await page.close();
  }
}

async function checkMotionPerformance(browser) {
  // Idle rendering is throttled on a fixed budget and never unbounded; under
  // prefers-reduced-motion the head holds still.
  const fast = await browser.newPage({ viewport: { width: 1280, height: 800 }, reducedMotion: "no-preference" });
  await fast.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  try {
    await connect(fast);
    await fast.waitForFunction(previous => lastDraw > previous, await fast.evaluate(() => lastDraw));
    // The 5.2s arrival window is deliberately active at 32ms; idle cadence
    // starts after it.
    await fast.waitForTimeout(5400);
    const idle = await sampleMotion(fast, 1200);
    assert.ok(idle.draws >= 6, `the face keeps drawing (${idle.draws} draws in 1.2s)`);
    assert.ok(idle.median >= 40, `idle rendering is throttled, not unbounded (median ${idle.median.toFixed(1)}ms)`);
    assert.ok(idle.worst < STALL_MS, `no long stall in the frame cadence (worst gap ${idle.worst.toFixed(1)}ms)`);
    assert.ok(idle.breathDeviation > 0.02 && idle.breathDeviation <= 0.045,
      `the idle breath follows the declared shallow contour, not the voice spike (${idle.breathDeviation.toFixed(4)})`);
    console.log(`face0: idle cadence median ${idle.median.toFixed(1)}ms worst ${idle.worst.toFixed(1)}ms breath ${idle.breathDeviation.toFixed(4)} PASS`);

    // A hidden document suspends the loop at once and resumes on return.
    const stopped = await fast.evaluate(() => {
      Object.defineProperty(document, "hidden", { value: true, configurable: true });
      Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true });
      document.dispatchEvent(new Event("visibilitychange"));
      return { frame, frameTimer };
    });
    assert.equal(stopped.frame, 0);
    assert.equal(stopped.frameTimer, 0, "a hidden page holds no frame or timer");
    const resumed = await fast.evaluate(() => {
      Object.defineProperty(document, "hidden", { value: false, configurable: true });
      Object.defineProperty(document, "visibilityState", { value: "visible", configurable: true });
      document.dispatchEvent(new Event("visibilitychange"));
      return lastDraw;
    });
    await fast.waitForFunction(previous => lastDraw > previous, resumed);
    console.log("face0: hidden page suspends the render loop and resumes PASS");
    if (await fast.locator("#command").isEnabled()) {
      await fast.locator("#command").fill("/quit");
      await fast.locator("#send").click();
      await fast.locator("#connect").waitFor({ state: "visible" });
    }
  } finally {
    await fast.close();
  }

  const calmPage = await browser.newPage({ viewport: { width: 1280, height: 800 }, reducedMotion: "reduce" });
  await calmPage.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  try {
    await connect(calmPage);
    await calmPage.waitForTimeout(5400);
    const state = await calmPage.evaluate(() => ({ calm: calm(), mask, maskTimer, paused }));
    assert.equal(state.calm, true, "the system reduced-motion request is honoured");
    assert.equal(state.paused, false, "reduced motion is calm, not frozen");
    assert.equal(state.mask, 0);
    assert.equal(state.maskTimer, 0, "no arrival, turning or morphing under reduced motion");
    const breathing = await sampleMotion(calmPage, 1200);
    assert.ok(breathing.draws >= 4, `breathing continues under reduced motion (${breathing.draws} draws)`);
    assert.ok(breathing.median >= 40, `reduced-motion rendering stays on the budget (median ${breathing.median.toFixed(1)}ms)`);
    assert.equal(breathing.breathDeviation, 0, `reduced motion removes even the shallow breath (${breathing.breathDeviation})`);
    console.log(`face0: reduced motion keeps breathing on the budget, amplitude flat PASS`);
  } finally {
    if (await calmPage.locator("#command").isEnabled()) {
      await calmPage.locator("#command").fill("/quit");
      await calmPage.locator("#send").click();
      await calmPage.locator("#connect").waitFor({ state: "visible" });
    }
    await calmPage.close();
  }
}

async function checkSpeechDiscipline(browser) {
  // A local voice double, installed before the page scripts run, records
  // every utterance parameter and every cancel, so the speech discipline is
  // measured at the utterance level without a live synthesizer.
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  await page.addInitScript(() => {
    const events = [];
    const voice = { name: "Microsoft Ava Online (Natural)", lang: "en-US", localService: true, default: false };
    class Utterance {
      constructor(text) { this.text = text; events.push({ type: "utterance", text, rate: null, pitch: null, voice: null }); }
    }
    const synthesis = {
      cancelled: 0,
      speaking: false,
      getVoices: () => [voice],
      speak(utterance) {
        const record = events[events.length - 1];
        record.rate = utterance.rate;
        record.pitch = utterance.pitch;
        record.voice = utterance.voice && utterance.voice.name;
        synthesis.speaking = true;
        if (!/hold/.test(utterance.text)) {
          setTimeout(() => { synthesis.speaking = false; if (utterance.onend) utterance.onend(); }, 4);
        }
      },
      cancel() { synthesis.cancelled++; synthesis.speaking = false; events.push({ type: "cancel" }); },
      addEventListener: () => {}
    };
    window.__speech = { events, synthesis };
    // speechSynthesis is a native getter on Window; a plain assignment would
    // silently fail, so replace the property itself.
    Object.defineProperty(window, "speechSynthesis", { value: synthesis, configurable: true, writable: true });
    Object.defineProperty(window, "SpeechSynthesisUtterance", { value: Utterance, configurable: true, writable: true });
  });
  try {
    await page.goto(origin);
    await page.waitForFunction(() => !!voicePayload && !!(voicePayload.characters));
    // The boot character is the served archivist preset, distinct from the
    // engineer preset in the same payload.
    const boot = await page.evaluate(async () => {
      const presets = voicePayload.characters;
      await speech.speak("first line for the declared character");
      return {
        presets,
        spoken: window.__speech.events.filter(event => event.type === "utterance"),
        distinct: presets.archivist.rate !== presets.engineer.rate && presets.archivist.pitch !== presets.engineer.pitch
      };
    });
    assert.equal(boot.distinct, true, "the served presets are distinct characters");
    const archivist = boot.spoken.find(event => event.rate !== null);
    assert.ok(archivist, "the face spoke with the applied character");
    assert.equal(archivist.rate, boot.presets.archivist.rate);
    assert.equal(archivist.pitch, boot.presets.archivist.pitch);
    assert.equal(archivist.voice, "Microsoft Ava Online (Natural)");
    // A second character preset moves the same utterance channel.
    const engineer = await page.evaluate(async () => {
      speech.setCharacter(voicePayload.characters.engineer);
      await speech.speak("second line for the engineer character");
      return window.__speech.events.filter(event => event.type === "utterance").at(-1);
    });
    assert.equal(engineer.rate, boot.presets.engineer.rate);
    assert.equal(engineer.pitch, boot.presets.engineer.pitch);
    assert.notEqual(engineer.rate, archivist.rate);
    console.log(`face0: distinct council characters applied (archivist ${archivist.rate}/${archivist.pitch}, engineer ${engineer.rate}/${engineer.pitch}) PASS`);

    // A held reply never overlaps the next one: the new turn cancels the
    // held queue first, and the stale turn can never complete afterwards.
    const overlap = await page.evaluate(async () => {
      const before = window.__speech.synthesis.cancelled;
      let heldDone = false;
      speech.speak("hold the first reply open", () => { heldDone = true; });
      await speech.speak("second reply interrupts the held one");
      return {
        before,
        after: window.__speech.synthesis.cancelled,
        heldDone,
        order: window.__speech.events.filter(event => event.type !== "utterance" || event.text.includes("reply")).map(event => event.type)
      };
    });
    assert.ok(overlap.after > overlap.before, "the second turn cancels the held queue");
    assert.equal(overlap.heldDone, false, "a cancelled turn can no longer complete");
    console.log("face0: overlapping speech is prevented by the turn token PASS");

    // Turning speech off interrupts the current utterance at once and frees
    // the busy flag; the microphone never hears a cancelled reply.
    const interrupt = await page.evaluate(async () => {
      const before = window.__speech.synthesis.cancelled;
      speech.speak("hold while speech is turned off", () => {});
      speech.toggle();
      return { enabled: speech.enabled(), busy: speech.busy(), cancelled: window.__speech.synthesis.cancelled, before };
    });
    assert.equal(interrupt.enabled, false);
    assert.equal(interrupt.busy, false, "the busy flag frees at once");
    assert.ok(interrupt.cancelled > interrupt.before, "the live utterance is cancelled");
    console.log("face0: speech interruption cancels and frees the lane PASS");

    // MN-069: speech cadence. Sentences group up to the 30-word ceiling, so
    // the engine's between-utterance pause lands on a sentence boundary; a
    // sentence longer than the ceiling still splits at word bounds; not one
    // byte is dropped; and the character's declared rate rides every part.
    // MN-089: technical tokens read as declared — a slash command drops the
    // slash, an identifier that runs capitals into digits is spelled.
    const cadence = await page.evaluate(async () => {
      const before = window.__speech.events.filter(event => event.type === "utterance").length;
      if (!speech.enabled()) speech.toggle();
      const first = "The council gathers the field and the carriers settle into one readable form with room to breathe. ";
      const second = "Signal travels across the whole surface while the paper keeps every carrier right where it belongs. ";
      const long = Array.from({ length: 32 }, (_, i) => "word" + i).join(" ") + ". ";
      await speech.speak(first + second + long + "Run /fix for UX087 and MN-041.");
      const utterances = window.__speech.events.filter(event => event.type === "utterance").slice(before);
      return { parts: utterances.map(event => event.text),
        rates: utterances.map(event => event.rate), pitches: utterances.map(event => event.pitch) };
    });
    assert.equal(cadence.parts.length, 5, `the reply phrased into sentence-boundary parts, got ${cadence.parts.length}`);
    const words = part => (part.match(/\S+/g) || []).length;
    assert.ok(cadence.parts.every(part => words(part) <= 30), `every part keeps the 30-word ceiling (${cadence.parts.map(words).join(", ")})`);
    assert.ok(cadence.parts[0].endsWith("breathe. "), "the first pause lands on the sentence boundary");
    assert.ok(cadence.parts[1].endsWith("belongs. "), "the second pause lands on the sentence boundary");
    assert.equal(words(cadence.parts[2]), 30, "a long sentence splits at the word ceiling");
    assert.equal(words(cadence.parts[3]), 2, "the long sentence keeps its tail");
    assert.equal(cadence.parts[4], "Run fix for U X 0 8 7 and M N - 0 4 1.", "technical tokens are spoken as declared");
    const spoken = "The council gathers the field and the carriers settle into one readable form with room to breathe. " +
      "Signal travels across the whole surface while the paper keeps every carrier right where it belongs. " +
      Array.from({ length: 32 }, (_, i) => "word" + i).join(" ") + ". " + "Run fix for U X 0 8 7 and M N - 0 4 1.";
    assert.equal(cadence.parts.join(""), spoken, "not one byte of the reply is dropped or reordered");
    assert.deepEqual(cadence.rates, cadence.rates.map(() => cadence.rates[0]), "one declared rate across the parts");
    assert.notEqual(cadence.rates[0], null, "the character's declared rate rides every part");
    assert.deepEqual(cadence.pitches, cadence.pitches.map(() => cadence.pitches[0]), "one declared pitch across the parts");
    console.log(`face0: speech cadence phrased at sentence bounds (${cadence.parts.length} parts, words ${cadence.parts.map(words).join("/")}, rate ${cadence.rates[0]}) PASS`);
    console.log("face0: technical tokens spoken as declared (slash dropped, UX087 and MN-041 spelled) PASS");
  } finally {
    await page.close();
  }
}

// MN-100: microphone-response latency. The spoken result is dispatched
// through the scripted recognizer; the wire timestamp is taken when the
// voice-initiated /turn request arrives. The floor is browser work only —
// under 100ms from the final result to the wire.
async function checkVoiceLatency(browser) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  await stubMicrophone(page);
  try {
    await connect(page);
    let wireAt = 0;
    await page.route("**/turn", async route => {
      const request = route.request().postDataJSON();
      if (request.text !== "latency fixture") return route.fallback();
      wireAt = Date.now();
      return route.fulfill({ json: { status: "PASS", reply: "Model fixture", reason: "public reply", lane: "public" } });
    });
    await page.locator("#mic").click();
    await page.waitForFunction(() => !!window.testRecognition && !turnBusy);
    const sentAt = await page.evaluate(() => {
      const result = Object.assign([{ transcript: "latency fixture" }], { isFinal: true });
      const at = Date.now();
      window.testRecognition.onspeechstart();
      window.testRecognition.onresult({ resultIndex: 0, results: [result] });
      return at;
    });
    await page.waitForFunction(() => !turnBusy);
    const latency = wireAt - sentAt;
    assert.ok(latency >= 0, `the wire timestamp precedes the dispatch (${latency}ms)`);
    assert.ok(latency <= 100, `the voice result reached the wire inside the floor (${latency}ms > 100ms)`);
    await page.waitForTimeout(400);
    assert.equal(await page.locator("#mic[data-delivered]").count(), 1, "the delivered fill tracks the real submission");
    console.log(`face0: microphone response reaches the wire in ${latency}ms (floor 100ms) PASS`);
  } finally {
    if (await page.locator("#command").isEnabled()) {
      await page.locator("#command").fill("/quit");
      await page.locator("#send").click();
      await page.locator("#connect").waitFor({ state: "visible" });
    }
    await page.close();
  }
}

// MN-070: remove redundant wording. The real server answers /help; the
// compact reply (one rendered line by design, MN-090) says each thing once:
// no duplicated lines, and the command roster itself lists no command twice.
// A later prose mention of a command is wording, not a second listing.
async function checkHelpWording(browser) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  try {
    await connect(page);
    await page.locator("#command").fill("/help");
    await page.locator("#send").click();
    await page.waitForFunction(() => !turnBusy && document.querySelector("#transcript").textContent.includes("/help"));
    const wording = await page.evaluate(() => {
      const turn = [...document.querySelectorAll("#transcript .turn")].at(-1);
      const asked = turn.querySelector(".asked");
      const reply = [...turn.childNodes].filter(node => node !== asked).map(node => node.textContent).join("");
      const lines = reply.split("\n").map(line => line.trim()).filter(Boolean);
      const roster = reply.split(";")[0];
      const commands = [...roster.matchAll(/\/[a-z-]+/g)].map(match => match[0]);
      const repeated = commands.filter((name, index) => commands.indexOf(name) !== index);
      const sentences = reply.split(/(?<=[.;])\s+/).map(sentence => sentence.trim()).filter(Boolean);
      const duplicateSentences = sentences.filter((sentence, index) => sentences.indexOf(sentence) !== index);
      return { lines, duplicates: lines.filter((line, index) => lines.indexOf(line) !== index),
        commands, repeated: [...new Set(repeated)], duplicateSentences };
    });
    if (process.env.MASTER_CAPTURE_DEBUG) console.error("wording0: " + JSON.stringify(wording));
    assert.ok(wording.lines.length >= 1, `the help reply rendered (${wording.lines.length} lines)`);
    assert.ok(wording.commands.length >= 5, `the roster lists the commands (${wording.commands.join(", ")})`);
    assert.deepEqual(wording.duplicates, [], `duplicated lines in the help reply: ${wording.duplicates.join(" | ")}`);
    assert.deepEqual(wording.duplicateSentences, [], `duplicated sentences in the help reply: ${wording.duplicateSentences.join(" | ")}`);
    assert.deepEqual(wording.repeated, [], `the roster lists a command twice: ${wording.repeated.join(", ")}`);
    console.log(`face0: /help says each thing once (${wording.commands.length} commands listed once, ${wording.lines.length} line, 0 duplicate lines or sentences) PASS`);
  } finally {
    if (await page.locator("#command").isEnabled()) {
      await page.locator("#command").fill("/quit");
      await page.locator("#send").click();
      await page.locator("#connect").waitFor({ state: "visible" });
    }
    await page.close();
  }
}

const DESIGN_INK = { canvas: [255, 255, 255], ink: [0, 0, 0], dim: [107, 107, 107], rule: [217, 217, 217],
  darkBg: [0, 0, 0], darkText: [239, 239, 239], darkSignal: [212, 212, 212], darkSignalInk: [8, 8, 8] };

function relativeLuminance([r, g, b]) {
  const channel = value => {
    const scaled = value / 255;
    return scaled <= 0.04045 ? scaled / 12.92 : Math.pow((scaled + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
}

function contrastRatio(a, b) {
  const la = relativeLuminance(a), lb = relativeLuminance(b);
  const [lighter, darker] = la >= lb ? [la, lb] : [lb, la];
  return (lighter + 0.05) / (darker + 0.05);
}

function parseRGB(text) {
  const parts = text.match(/\d+/g);
  return parts ? parts.slice(0, 3).map(Number) : null;
}

function onGrid(px) {
  const value = parseFloat(px);
  return value <= 3 || value % 4 === 0;
}

async function pauseMotion(page) {
  await openSettings(page);
  const motion = page.getByRole("button", { name: "Pause motion" });
  if (await motion.isVisible()) await motion.click();
  await page.waitForFunction(() => paused && frame === 0 && frameTimer === 0);
  await page.keyboard.press("Escape");
}

// The dot nav animates its inline-size for 220ms once it is ready, and the
// mono webfont swaps in asynchronously; a capture taken before either
// settles measures the loading, not the surface.
async function settleChrome(page) {
  await page.waitForFunction(() => { const nav = document.querySelector(".dot_nav"); return nav && nav.hasAttribute("data-ready"); });
  await page.evaluate(() => document.fonts.load('400 14px "JetBrainsMono Nerd Font"'));
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(350);
}

// Captures land on one fixed chrome state: closed nav, no focus ring, no
// half-finished 220ms inline-size transition. A pointerdown outside the nav
// closes it (the hidden standalone trigger cannot be clicked); the nav's
// close() then focuses the trigger, so the blur follows it.
async function defocus(page) {
  await page.mouse.click(5, 5);
  await page.waitForFunction(() => !document.querySelector(".dot_nav").hasAttribute("data-open"));
  await page.evaluate(() => { if (document.activeElement && document.activeElement.blur) document.activeElement.blur(); });
  await page.waitForTimeout(300);
}

// The design floors: the same viewport rasterizes identically across reloads,
// the chrome aligns to one inset, type and spacing sit on the declared scale,
// hit areas keep the 44px floor, decoration stays out of the operational
// surface, the declared light material holds under a dark agent while the
// declared dark sibling clears its own floor, the arrival sequence is
// continuous and settles, and every control stays usable under keyboard and
// reduced motion. Each receipt names the measured numbers, so the row it
// closes carries evidence, not a vote.
async function checkDesignFloors(browser) {
  // MN-051: identical viewport captures. The motion preference is seeded off
  // before either load, so both captures follow the same interaction path:
  // the dot nav settles, the pose pins to t=0 stillness, the whole viewport
  // is captured across a reload, and the bytes must match, because
  // screenshot acceptance is meaningless without this.
  const main = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await main.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  await main.addInitScript(() => {
    window.localStorage.setItem("master.presentation.v1", JSON.stringify({ motion: "off", language: "en-US", voice: "off" }));
  });
  try {
    await connect(main);
    await settleChrome(main);
    await pauseMotion(main);
    await defocus(main);
    await main.evaluate(() => draw(origin + 12000, true));
    const first = await main.screenshot();
    await main.reload();
    await main.waitForFunction(() => ready);
    await settleChrome(main);
    await pauseMotion(main);
    await defocus(main);
    await main.evaluate(() => draw(origin + 12000, true));
    const second = await main.screenshot();
    if (process.env.MASTER_CAPTURE_DEBUG) {
      writeFileSync("/tmp/capture_a.png", first);
      writeFileSync("/tmp/capture_b.png", second);
      const probe = page => page.evaluate(() => {
        const nav = document.querySelector(".dot_nav");
        const trigger = document.querySelector(".dot_nav_trigger");
        const r = nav.getBoundingClientRect();
        return { rect: [r.x, r.y, r.width, r.height].map(v => Math.round(v)), open: nav.hasAttribute("data-open"),
          ready: nav.hasAttribute("data-ready"), expanded: trigger.getAttribute("aria-expanded"),
          active: document.activeElement && (document.activeElement.id || document.activeElement.tagName) };
      });
      writeFileSync("/tmp/capture_a.json", JSON.stringify(await probe(main), null, 1));
    }
    assert.equal(await main.evaluate(() => paused), true, "the seeded motion preference holds across the reload");
    assert.equal(Buffer.compare(first, second), 0, "two captures of the same pinned viewport differ");
    const mobile = await browser.newPage({ viewport: { width: 390, height: 844 } });
    await mobile.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
    await mobile.addInitScript(() => {
      window.localStorage.setItem("master.presentation.v1", JSON.stringify({ motion: "off", language: "en-US", voice: "off" }));
    });
    try {
      await connect(mobile);
      await settleChrome(mobile);
      await pauseMotion(mobile);
      await defocus(mobile);
      await mobile.evaluate(() => draw(origin + 12000, true));
      const firstSmall = await mobile.screenshot();
      await mobile.reload();
      await mobile.waitForFunction(() => ready);
      await settleChrome(mobile);
      await pauseMotion(mobile);
      await defocus(mobile);
      await mobile.evaluate(() => draw(origin + 12000, true));
      const secondSmall = await mobile.screenshot();
      if (process.env.MASTER_CAPTURE_DEBUG) {
        writeFileSync("/tmp/capture_ma.png", firstSmall);
        writeFileSync("/tmp/capture_mb.png", secondSmall);
      }
      assert.equal(Buffer.compare(firstSmall, secondSmall), 0, "the mobile viewport is not reproducible");
    } finally {
      if (await mobile.locator("#command").isEnabled()) {
        await mobile.locator("#command").fill("/quit");
        await mobile.locator("#send").click();
        await mobile.locator("#connect").waitFor({ state: "visible" });
      }
      await mobile.close();
    }
    console.log("face0: identical viewport captures (1280x800, 390x844, pinned pose) PASS");
  } finally {
    if (await main.locator("#command").isEnabled()) {
      await main.locator("#command").fill("/quit");
      await main.locator("#send").click();
      await main.locator("#connect").waitFor({ state: "visible" });
    }
    await main.close();
  }

  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  try {
    await connect(page);

    // MN-054: optical alignment. One inset owns the chrome, the canvas owns
    // the axis, and columns line up inside the settings panel.
    const alignment = await page.evaluate(() => {
      const rect = el => el.getBoundingClientRect();
      const canvas = rect(document.querySelector("canvas"));
      const mainRect = rect(document.querySelector("main"));
      const footer = rect(document.querySelector("footer"));
      const h1 = rect(document.querySelector("h1"));
      const mic = rect(document.querySelector("#mic"));
      return {
        canvasCenterDrift: Math.abs((canvas.left + canvas.right) / 2 - (mainRect.left + mainRect.right) / 2),
        footerCenterDrift: Math.abs((footer.left + footer.right) / 2 - innerWidth / 2),
        headerAxisDrift: Math.abs((h1.top + h1.bottom) / 2 - (mic.top + mic.bottom) / 2)
      };
    });
    assert.ok(alignment.canvasCenterDrift <= 1, `canvas centred on its axis (${alignment.canvasCenterDrift.toFixed(2)}px)`);
    assert.ok(alignment.footerCenterDrift <= 1, `footer centred on the viewport (${alignment.footerCenterDrift.toFixed(2)}px)`);
    assert.ok(alignment.headerAxisDrift <= 1, `header items share one axis (${alignment.headerAxisDrift.toFixed(2)}px)`);
    await openSettings(page);
    const rows = await page.evaluate(() => {
      const rect = el => el.getBoundingClientRect();
      const buttons = [...document.querySelectorAll("#settings-panel button")].filter(el => el.offsetParent !== null);
      const summary = document.querySelector("#boot-details summary");
      const label = document.querySelector("#language-row");
      const panel = document.querySelector("#settings-panel");
      const lefts = buttons.map(el => el.getBoundingClientRect().left);
      const svgLefts = buttons.filter(el => el.querySelector("svg"))
        .map(el => el.querySelector("svg").getBoundingClientRect().left);
      const textLefts = buttons.filter(el => el.querySelector("span"))
        .map(el => el.querySelector("span").getBoundingClientRect().left);
      const panelStyle = getComputedStyle(panel);
      const inset = panel.getBoundingClientRect().left + parseFloat(panelStyle.borderLeftWidth) + parseFloat(panelStyle.paddingLeft);
      const drift = values => Math.max(...values) - Math.min(...values);
      return {
        rowDrift: drift(lefts), iconDrift: drift(svgLefts), columnDrift: drift(textLefts),
        summaryInset: rect(summary).left - inset,
        labelInset: rect(label).left - inset,
        rowCount: buttons.length
      };
    });
    assert.equal(rows.rowDrift <= 1, true, `settings rows share a left edge (${rows.rowDrift}px)`);
    assert.equal(rows.iconDrift <= 1, true, `icon column aligned (${rows.iconDrift}px)`);
    assert.equal(rows.columnDrift <= 1, true, `icon-button text column aligned (${rows.columnDrift}px)`);
    assert.equal(Math.abs(rows.summaryInset) <= 1, true, `boot summary sits on the panel inset (${rows.summaryInset}px)`);
    assert.equal(Math.abs(rows.labelInset) <= 1, true, `language row sits on the panel inset (${rows.labelInset}px)`);
    console.log(`face0: optical alignment <=1px (canvas, footer, header axis, ${rows.rowCount} settings rows, one panel inset) PASS`);
    await page.keyboard.press("Escape");

    // MN-055: typographic rhythm. One family, the declared line-height
    // ratios, and every chrome gap, margin and padding on the 4px grid.
    const rhythm = await page.evaluate(() => {
      const onGrid = px => {
        const value = parseFloat(px);
        return value <= 3 || value % 4 === 0;
      };
      const visible = [...document.querySelectorAll("body *")].filter(el =>
        el.offsetParent !== null && !el.closest(".dot_nav") &&
        (el.textContent.trim() || ["input", "textarea", "select"].includes(el.tagName.toLowerCase())));
      const families = new Set(visible.map(el => getComputedStyle(el).fontFamily));
      const ratios = new Set(visible.filter(el => el.textContent.trim())
        .map(el => parseFloat(getComputedStyle(el).lineHeight) / parseFloat(getComputedStyle(el).fontSize)));
      const spacingOffenders = [];
      const chrome = [...document.querySelectorAll("footer, footer *, #settings-panel, #settings-panel *, #info-panel, #info-panel *")]
        .filter(el => el.offsetParent !== null);
      for (const el of chrome) {
        const style = getComputedStyle(el);
        for (const prop of ["marginTop", "marginBottom", "paddingTop", "paddingBottom", "paddingLeft", "paddingRight"]) {
          if (!onGrid(style[prop])) spacingOffenders.push(`${el.id || el.tagName.toLowerCase()}.${prop}=${style[prop]}`);
        }
        if (style.gap && style.gap !== "normal" && !style.gap.split(" ").every(onGrid)) {
          spacingOffenders.push(`${el.id || el.tagName.toLowerCase()}.gap=${style.gap}`);
        }
      }
      return {
        familyCount: families.size,
        families: [...families],
        ratios: [...ratios].map(value => Math.round(value * 100) / 100),
        spacingOffenders
      };
    });
    assert.equal(rhythm.familyCount, 1, `one family on the face (${rhythm.families.join(" | ")})`);
    assert.ok(rhythm.ratios.every(r => r === 1.5 || r === 1), `declared leading ratios only, got ${rhythm.ratios.join(", ")}`);
    assert.deepEqual(rhythm.spacingOffenders, [], `spacing off the declared 4px grid: ${rhythm.spacingOffenders.join(", ")}`);
    console.log(`face0: type rhythm 1 family, ratios ${rhythm.ratios.join("/")},
 chrome spacing on the declared 4px grid PASS`.replace("\n", " "));

    // MN-056: interface density. Every control keeps the 44px hit floor, the
    // footer keeps its 72ch measure, and settings rows keep a full hit pitch.
    const density = await page.evaluate(() => {
      const controls = [...document.querySelectorAll("button, input, textarea, select, summary, a")]
        .filter(el => el.offsetParent !== null);
      const undersized = controls.filter(el => {
        const r = el.getBoundingClientRect();
        return Math.min(r.width, r.height) < 44 - 0.5;
      });
      const footer = document.querySelector("footer");
      const ruler = document.createElement("span");
      ruler.style.cssText = "position:absolute;visibility:hidden;white-space:pre;font:inherit";
      ruler.textContent = "0".repeat(72);
      footer.appendChild(ruler);
      const measure = ruler.getBoundingClientRect().width;
      ruler.remove();
      const rows = [...document.querySelectorAll("#settings-panel > *")].filter(el => el.offsetParent !== null);
      const tops = rows.map(el => el.getBoundingClientRect().top);
      const pitches = tops.slice(1).map((top, i) => top - tops[i]);
      return {
        controls: controls.length, undersized: undersized.map(el => el.id || el.getAttribute("aria-label")),
        footerPx: footer.getBoundingClientRect().width, measure72ch: measure,
        pitches: pitches.filter(p => p > 1)
      };
    });
    assert.deepEqual(density.undersized, [], `controls under the 44px hit floor: ${density.undersized.join(", ")}`);
    assert.ok(density.footerPx <= density.measure72ch + 1,
      `footer keeps the 72ch measure (${density.footerPx.toFixed(0)}px vs ${density.measure72ch.toFixed(0)}px)`);
    assert.ok(density.pitches.every(p => p >= 44 - 0.5), `settings row pitch keeps a hit area (${density.pitches.map(p => p.toFixed(0)).join(", ")})`);
    console.log(`face0: density ${density.controls} controls >=44px, footer <=72ch, row pitch >=44px PASS`);

    // MN-057: meaningless decoration. No decorative bytes in any visible
    // text, flat chrome (no radius, shadow or gradient outside the circular
    // dot glyphs), one canvas, and the mic fill the only transition.
    const decoration = await page.evaluate(() => {
      const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
      const noise = [];
      while (walker.nextNode()) {
        const node = walker.currentNode;
        const el = node.parentElement;
        if (!el || el.offsetParent === null) continue;
        for (const ch of node.textContent) {
          const code = ch.codePointAt(0);
          if ((code >= 0x2500 && code <= 0x257F) || (code >= 0x2600 && code <= 0x27BF) ||
              (code >= 0x1F300 && code <= 0x1FAFF)) noise.push(ch);
        }
      }
      const flat = [];
      const chrome = [...document.querySelectorAll("header, header *, footer, footer *")]
        .filter(el => el.offsetParent !== null && !el.closest(".dot_nav"));
      for (const el of chrome) {
        const style = getComputedStyle(el);
        if (style.borderRadius !== "0px") flat.push(`${el.id || el.tagName.toLowerCase()}.radius=${style.borderRadius}`);
        if (style.boxShadow !== "none") flat.push(`${el.id || el.tagName.toLowerCase()}.shadow`);
        if (style.backgroundImage !== "none") flat.push(`${el.id || el.tagName.toLowerCase()}.image=${style.backgroundImage}`);
      }
      const micFill = getComputedStyle(document.querySelector("#mic"), "::before").transitionProperty;
      return {
        noise, flat,
        canvases: document.querySelectorAll("main canvas").length,
        images: document.querySelectorAll("img").length,
        micFill
      };
    });
    assert.deepEqual(decoration.noise, [], `decorative bytes in visible text: ${decoration.noise.join(" ")}`);
    assert.deepEqual(decoration.flat, [], `non-flat chrome: ${decoration.flat.join(", ")}`);
    assert.equal(decoration.canvases, 1);
    assert.equal(decoration.images, 0);
    assert.equal(decoration.micFill, "border-color, background-color", "the mic fill is the declared semantic transition");
    console.log("face0: no decorative ink (0 noise bytes, flat chrome, 1 canvas, mic fill the only transition) PASS");

    // MN-058: compare light and dark. The served face declares light; a dark
    // agent cannot break it, and the declared dark sibling clears the same
    // signal floor from its own tokens.
    const light = await page.evaluate(() => {
      const parseRGB = text => { const parts = text.match(/\d+/g); return parts ? parts.slice(0, 3).map(Number) : null; };
      const luminance = ([r, g, b]) => {
        const channel = value => {
          const scaled = value / 255;
          return scaled <= 0.04045 ? scaled / 12.92 : Math.pow((scaled + 0.055) / 1.055, 2.4);
        };
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
      };
      const contrast = (a, b) => {
        const la = luminance(a), lb = luminance(b);
        const [hi, lo] = la >= lb ? [la, lb] : [lb, la];
        return (hi + 0.05) / (lo + 0.05);
      };
      const style = getComputedStyle(document.documentElement);
      const root = style;
      const ink = parseRGB(style.color), canvas = parseRGB(style.backgroundColor);
      const dim = parseRGB(getComputedStyle(document.querySelector("#status")).color);
      const theme = document.querySelector('meta[name="theme-color"]').content;
      return {
        scheme: root.colorScheme,
        canvas: style.backgroundColor, ink: style.color, dim: getComputedStyle(document.querySelector("#status")).color,
        inkContrast: contrast(ink, canvas), dimContrast: contrast(dim, canvas),
        themeColor: theme.trim().toUpperCase(), renderedBg: style.backgroundColor
      };
    });
    assert.match(light.scheme, /light/);
    assert.equal(light.renderedBg, "rgb(255, 255, 255)");
    assert.equal(light.themeColor, "#FFFFFF");
    assert.ok(light.inkContrast >= 7, `ink on paper clears the signal floor (${light.inkContrast.toFixed(1)}:1)`);
    assert.ok(light.dimContrast >= 4.5, `secondary ink clears the text floor (${light.dimContrast.toFixed(2)}:1)`);
    await page.emulateMedia({ colorScheme: "dark" });
    const dark = await page.evaluate(() => {
      const style = getComputedStyle(document.documentElement);
      return { scheme: style.colorScheme, bg: style.backgroundColor, ink: style.color };
    });
    assert.match(dark.scheme, /light/, "the declared scheme survives a dark agent");
    assert.equal(dark.bg, "rgb(255, 255, 255)", "no half-dark render under a dark agent");
    assert.equal(dark.ink, "rgb(0, 0, 0)");
    await page.emulateMedia({ colorScheme: "light" });
    const sibling = contrastRatio(DESIGN_INK.darkText, DESIGN_INK.darkBg);
    const siblingSignal = contrastRatio(DESIGN_INK.darkSignal, DESIGN_INK.darkBg);
    const siblingInk = contrastRatio(DESIGN_INK.darkSignalInk, DESIGN_INK.darkSignal);
    assert.ok(sibling >= 7 && siblingSignal >= 7, `declared dark sibling clears the signal floor (${sibling.toFixed(1)}:1, ${siblingSignal.toFixed(1)}:1)`);
    assert.ok(siblingInk >= 4.5, `dark sibling ink-on-signal clears the text floor (${siblingInk.toFixed(2)}:1)`);
    console.log(`face0: light holds under a dark agent (paper ${light.inkContrast.toFixed(0)}:1 ink, ${light.dimContrast.toFixed(2)}:1 dim); declared dark sibling ${sibling.toFixed(1)}:1 text, ${siblingSignal.toFixed(1)}:1 signal PASS`);

    // MN-060: protect usability. Every control carries an accessible name,
    // the prompt keeps its placeholder contrast, focus is visible on the
    // chrome, and the calm path keeps its motion control.
    const usability = await page.evaluate(() => {
      const luminance = ([r, g, b]) => {
        const channel = value => {
          const scaled = value / 255;
          return scaled <= 0.04045 ? scaled / 12.92 : Math.pow((scaled + 0.055) / 1.055, 2.4);
        };
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
      };
      const contrast = (a, b) => {
        const la = luminance(a), lb = luminance(b);
        const [hi, lo] = la >= lb ? [la, lb] : [lb, la];
        return (hi + 0.05) / (lo + 0.05);
      };
      const controls = [...document.querySelectorAll("button, input, textarea, select, summary, a")]
        .filter(el => el.offsetParent !== null);
      const unnamed = controls.filter(el => {
        const label = el.getAttribute("aria-label") || el.getAttribute("aria-labelledby") ||
          (el.labels && el.labels.length) || el.textContent.trim();
        return !label;
      });
      const placeholder = getComputedStyle(document.querySelector("#command"), "::placeholder").color;
      const placeholderContrast = contrast(placeholder.match(/\d+/g).slice(0, 3).map(Number), [255, 255, 255]);
      return { unnamed, placeholderContrast };
    });
    assert.deepEqual(usability.unnamed, [], `controls without a name: ${usability.unnamed.length}`);
    assert.ok(usability.placeholderContrast >= 4.5, `placeholder clears the text floor (${usability.placeholderContrast.toFixed(2)}:1)`);
    await page.keyboard.press("Escape");
    await page.locator("#command").focus();
    await page.keyboard.press("Shift+Tab");
    assert.equal(await page.locator("#mic").evaluate(el => getComputedStyle(el).outlineStyle), "solid",
      "focus is visible on the chrome");
    const calm = await browser.newPage({ viewport: { width: 1280, height: 800 }, reducedMotion: "reduce" });
    await calm.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
    try {
      await connect(calm);
      await openSettings(calm);
      assert.equal(await calm.getByRole("button", { name: "Pause motion" }).isVisible(), true,
        "the calm path keeps its motion control");
      assert.equal(await calm.evaluate(() => calm()), true, "the calm page starts settled");
    } finally {
      if (await calm.locator("#command").isEnabled()) {
        await calm.locator("#command").fill("/quit");
        await calm.locator("#send").click();
        await calm.locator("#connect").waitFor({ state: "visible" });
      }
      await calm.close();
    }
    console.log(`face0: usability floors (every control named, placeholder ${usability.placeholderContrast.toFixed(2)}:1, focus visible, calm control present) PASS`);
  } finally {
    if (await page.locator("#command").isEnabled()) {
      await page.locator("#command").fill("/quit");
      await page.locator("#send").click();
      await page.locator("#connect").waitFor({ state: "visible" });
    }
    await page.close();
  }
}

// MN-059: frame-sequence motion review. A page of its own plays the
// arrival. The compositor proves the visible canvas moves while the arrival
// runs; the drawn state sequence proves each frame stays within the declared
// contour, the gather never runs backwards, and the arrival settles at
// t≈5.2s on the active cadence.
async function checkFrameSequence(browser) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  try {
    await page.bringToFront();
    await page.goto(origin);
    await page.waitForFunction(() => renderer && renderer.draw);
    const early = await page.screenshot();
    await page.waitForTimeout(1200);
    const later = await page.screenshot();
    assert.notEqual(Buffer.compare(early, later), 0, "the visible canvas did not move during the arrival");
    const review = await page.evaluate(async () => {
      const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
      let draws = 0;
      const draw = renderer.draw;
      const frames = [];
      renderer.draw = state => {
        draws++;
        frames.push({ at: performance.now(), t: state.t, settle: state.settle, breath: state.breath, turn: state.turn, ripple: state.ripple });
        draw.call(renderer, state);
      };
      await wait(4800);
      renderer.draw = draw;
      return { draws, frames, mode: renderer.mode() };
    });
    // The cadence floor belongs to checkMotionPerformance; this window only
    // has to show the arrival ran without a stall, so it measures continuity.
    // Measured on this host: 58, 123 and 124 draws for the same code, so a
    // draw count alone reads the host's graphics, not the face.
    const gaps = review.frames.slice(1).map((frame, index) => frame.at - review.frames[index].at);
    const worstGap = Math.max(...gaps);
    assert.ok(review.draws >= 24, `the face kept drawing through the window (${review.draws} draws)`);
    assert.ok(worstGap < STALL_MS, `no stall interrupts the arrival (worst gap ${worstGap.toFixed(0)}ms)`);
    for (const frame of review.frames) {
      assert.ok(Number.isFinite(frame.t) && Number.isFinite(frame.settle) && Number.isFinite(frame.breath), "every frame carries finite state");
      assert.ok(Math.abs(frame.breath - 1) <= 0.045, `the breath stays on the declared shallow contour (${frame.breath.toFixed(4)})`);
      assert.ok(frame.settle >= 0 && frame.settle <= 1, `settle stays a unit value (${frame.settle.toFixed(4)})`);
    }
    const settles = review.frames.map(frame => frame.settle);
    assert.ok(settles[0] < 0.9, `the window opened inside the arrival (settle ${settles[0].toFixed(3)})`);
    for (let i = 1; i < settles.length; i++) {
      assert.ok(settles[i] >= settles[i - 1] - 0.001, `the gather never runs backwards (${settles[i - 1].toFixed(4)} -> ${settles[i].toFixed(4)})`);
      assert.ok(settles[i] - settles[i - 1] <= 0.15, `no frame jumps ahead of the declared gather (${settles[i - 1].toFixed(3)} -> ${settles[i].toFixed(3)})`);
    }
    assert.equal(settles[settles.length - 1], 1, "the arrival settles inside the window");
    console.log(`face0: arrival frame sequence runs and settles (${review.draws} draws, worst gap ${worstGap.toFixed(0)}ms, ` +
      `settle ${settles[0].toFixed(2)}->1, pixels move, gather monotone) PASS`);
  } finally {
    if (await page.locator("#command").isEnabled()) {
      await page.locator("#command").fill("/quit");
      await page.locator("#send").click();
      await page.locator("#connect").waitFor({ state: "visible" });
    }
    await page.close();
  }
}

// Text scale and prompt alignment: the sigil and the typed text share one
// baseline at every width, and the face survives 200% text without sideways
// scroll, a clipped wordmark or a control under the 44px floor.
async function checkTextScale(browser) {
  const metrics = () => {
    const read = el => {
      const style = getComputedStyle(el);
      const box = el.getBoundingClientRect();
      const context = document.createElement("canvas").getContext("2d");
      context.font = `${style.fontStyle} ${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
      const measure = context.measureText("Hxg");
      const lineHeight = parseFloat(style.lineHeight);
      const top = box.top + parseFloat(style.borderTopWidth) + parseFloat(style.paddingTop);
      return top + (lineHeight - measure.fontBoundingBoxAscent - measure.fontBoundingBoxDescent) / 2 +
        measure.fontBoundingBoxAscent;
    };
    return Math.abs(read(document.querySelector('label[for="command"]')) - read(document.getElementById("command")));
  };
  for (const [width, height] of [[1280, 800], [390, 844], [320, 568]]) {
    const page = await pageFor(browser, { width, height });
    try {
      await connect(page);
      const delta = await page.evaluate(metrics);
      assert.ok(delta <= 1, `prompt baseline at ${width} is ${delta.toFixed(2)}px off the typed text`);
      const heading = await page.evaluate(() => {
        const h1 = document.querySelector("h1");
        const range = document.createRange();
        range.selectNodeContents(h1);
        const box = h1.getBoundingClientRect();
        return { lines: new Set([...range.getClientRects()].map(r => Math.round(r.top))).size,
          clipped: h1.scrollWidth > h1.clientWidth + 1, right: box.right,
          overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
      });
      assert.equal(heading.lines, 1, `the wordmark wraps at ${width}px`);
      assert.equal(heading.clipped, false, `the wordmark clips at ${width}px`);
      assert.equal(heading.overflow, 0, `the face scrolls sideways at ${width}px`);
      assert.ok(heading.right <= width, `wordmark runs past the ${width}px viewport`);
      console.log(`face0: prompt baseline ${delta.toFixed(2)}px and one-line wordmark at ${width}x${height} PASS`);
    } finally {
      await page.close();
    }
  }
  for (const width of [320, 390]) {
    const page = await pageFor(browser, { width, height: 844 });
    try {
      await connect(page);
      await page.evaluate(() => { document.documentElement.style.fontSize = "200%"; });
      await page.waitForTimeout(300);
      const zoom = await page.evaluate(() => {
        const doc = document.documentElement;
        const canvas = document.querySelector("canvas").getBoundingClientRect();
        const footer = document.querySelector("footer").getBoundingClientRect();
        const h1 = document.querySelector("h1");
        const range = document.createRange();
        range.selectNodeContents(h1);
        const controls = [...document.querySelectorAll("button, input, textarea, select")]
          .filter(el => el.offsetParent).map(el => el.getBoundingClientRect().height);
        return { overflowX: doc.scrollWidth - doc.clientWidth, overflowY: doc.scrollHeight - doc.clientHeight,
          canvasBottom: Math.round(canvas.bottom), footerTop: Math.round(footer.top),
          lines: new Set([...range.getClientRects()].map(r => Math.round(r.top))).size,
          headingRight: h1.getBoundingClientRect().right, viewport: doc.clientWidth,
          minControl: Math.round(Math.min(...controls)), controls: controls.length };
      });
      assert.equal(zoom.overflowX, 0, `200% text scrolls sideways at ${width}px`);
      assert.equal(zoom.overflowY, 0, `200% text scrolls the page at ${width}px`);
      assert.equal(zoom.lines, 1, `the wordmark wraps at ${width}px under 200% text`);
      assert.ok(zoom.headingRight <= zoom.viewport, `the wordmark clips at ${width}px under 200% text`);
      assert.ok(zoom.canvasBottom <= zoom.footerTop, `the canvas overlaps the prompt at ${width}px under 200% text`);
      assert.ok(zoom.minControl >= 44, `a control falls to ${zoom.minControl}px under 200% text`);
      console.log(`face0: 200% text ${width}px no scroll, wordmark ${Math.round(zoom.headingRight)}/${zoom.viewport}px, ` +
        `controls ${zoom.controls} at ${zoom.minControl}px PASS`);
    } finally {
      await page.close();
    }
  }
}

test(`chapter 13 surfaces keep identity, aesthetics and measured calm in chromium`, { timeout: 300000, skip: engine !== "chromium" }, async () => {
  refuseProduction();
  try {
    await fetch(origin + "/up", { signal: AbortSignal.timeout(1000) });
    assert.fail("staging port already in use");
  } catch (error) {
    if (!(error instanceof TypeError)) throw error;
  }
  const state = await mkdtemp(join(tmpdir(), "master-face-test-"));
  let service, browser;
  try {
    service = await startService(state);
    await ready(service);
    const options = {
      args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
      ...(process.env.MASTER_FACE_EXECUTABLE ? { executablePath: process.env.MASTER_FACE_EXECUTABLE } : {}),
    };
    browser = await chromium.launch(options);
    console.log(`browser0: ${browser.version()}`);
    await checkWordmarks(browser);
    await checkProductIndependence(browser);
    await checkFaceAesthetics(browser);
    await checkMotionPerformance(browser);
    await checkSpeechDiscipline(browser);
    await checkVoiceLatency(browser);
    await checkHelpWording(browser);
    await checkDesignFloors(browser);
    await checkTextScale(browser);
    await checkFrameSequence(browser);
  } finally {
    if (browser) await browser.close();
    await stopService(service);
    await rm(state, { recursive: true, force: true });
  }
});

