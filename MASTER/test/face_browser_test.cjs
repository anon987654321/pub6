"use strict";

// Opt-in integration test: Node, Playwright, Ruby and WEBrick.
// Uses only loopback services and temporary test credentials.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { chromium, firefox, webkit } = require("playwright");
const { spawn } = require("node:child_process");
const { mkdtemp, rm } = require("node:fs/promises");
const { readFileSync } = require("node:fs");
const { randomBytes } = require("node:crypto");
const { tmpdir, hostname } = require("node:os");
const { join } = require("node:path");
const { setTimeout: delay } = require("node:timers/promises");

const root = join(__dirname, "../..");
const origin = "http://127.0.0.1:53188";
const token = randomBytes(32).toString("hex");
const engine = process.env.MASTER_FACE_ENGINE || "webkit";
const engines = { webkit, firefox, chromium };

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
  await page.locator("#token").fill(token);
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
  // prefers-reduced-motion the head keeps breathing but stays in place.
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
    assert.ok(idle.worst < 1500, `no long stall in the frame cadence (worst gap ${idle.worst.toFixed(1)}ms)`);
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
  } finally {
    await page.close();
  }
}

test(`chapter 13 surfaces keep identity, aesthetics and measured calm in chromium`, { timeout: 120000, skip: engine !== "chromium" }, async () => {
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
  } finally {
    if (browser) await browser.close();
    await stopService(service);
    await rm(state, { recursive: true, force: true });
  }
});

