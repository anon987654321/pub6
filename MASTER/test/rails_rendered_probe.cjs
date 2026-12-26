"use strict";
// Rendered quality probe for the RAILS fleet: overflow, contrast, focus order,
// reduced motion and the shipped error pages, measured in a real browser.
//
// The apps must already be booted, because this probe never starts a server:
//   RAILS/amber    bin/rails server -p 53211
//   RAILS/brgen    bin/rails server -p 53212
//   RAILS/bsdports bin/rails server -p 53210
// Run one app at a time:
//   BASE=http://127.0.0.1:53211 ROUTES=/ ,/about,/demo NODE_PATH=... node MASTER/test/rails_rendered_probe.cjs
//
// It prints one receipt per measurement and exits nonzero on any violation.
let playwright;
try {
  playwright = require("playwright");
} catch (error) {
  console.log(`capability: playwright unavailable (${error.code || error.message}); install it to run the rendered probe`);
  process.exit(0);
}
const { chromium } = playwright;
const { exit } = require("node:process");

const BASE = process.env.BASE || "http://127.0.0.1:53210";
const ROUTES = (process.env.ROUTES || "/,/about").split(",");
const DEEP = (process.env.DEEP || ROUTES[0]).split(",");
const WIDTHS = (process.env.WIDTHS || "320x568,390x844,768x1024,1280x800")
  .split(",")
  .map(pair => pair.split("x").map(Number));
const MISSING = process.env.MISSING || "/no-such-route-for-the-probe";
const ENGINE = process.env.MASTER_BROWSER_EXECUTABLE || "/usr/bin/chromium";
const TAB_STOPS = 12;

const overflow = () => {
  const doc = document.documentElement;
  const offenders = [];
  for (const element of document.querySelectorAll("body *")) {
    const box = element.getBoundingClientRect();
    if (box.width > 0 && box.right > doc.clientWidth + 1) {
      offenders.push(`${element.tagName.toLowerCase()}${element.id ? "#" + element.id : ""} right=${Math.round(box.right)}`);
    }
  }
  return { scrollWidth: doc.scrollWidth, clientWidth: doc.clientWidth, offenders: offenders.slice(0, 4) };
};

// WCAG 2.1 relative luminance and contrast, judged only where the ground is
// resolvable. Text over a photograph, a gradient or a pseudo-element ground
// needs pixels, not computed style, so those elements are counted apart.
const contrast = () => {
  const parse = value => {
    const legacy = value.match(/rgba?\(([^)]+)\)/);
    if (legacy) {
      const parts = legacy[1].split(",").map(Number);
      return { r: parts[0], g: parts[1], b: parts[2], a: parts.length > 3 ? parts[3] : 1 };
    }
    const modern = value.match(/color\(srgb ([^)]+)\)/);
    if (!modern) return null;
    const parts = modern[1].split(/[\s/]+/).filter(Boolean).map(Number);
    return { r: parts[0] * 255, g: parts[1] * 255, b: parts[2] * 255, a: parts.length > 3 ? parts[3] : 1 };
  };
  const channel = value => {
    const unit = value / 255;
    return unit <= 0.03928 ? unit / 12.92 : Math.pow((unit + 0.055) / 1.055, 2.4);
  };
  const luminance = colour => 0.2126 * channel(colour.r) + 0.7152 * channel(colour.g) + 0.0722 * channel(colour.b);
  const ratio = (one, two) => {
    const [light, dark] = [luminance(one), luminance(two)].sort((a, b) => b - a);
    return (light + 0.05) / (dark + 0.05);
  };
  const ground = element => {
    for (let node = element; node; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (style.backgroundImage && style.backgroundImage !== "none") return null;
      const colour = parse(style.backgroundColor);
      if (colour && colour.a > 0.5) return colour;
    }
    return null;
  };
  const media = [...document.querySelectorAll("img, video, canvas, picture")].map(node => node.getBoundingClientRect());
  const underMedia = box => media.some(mediaBox => mediaBox.width > 0 && mediaBox.height > 0 &&
    mediaBox.left < box.right && mediaBox.right > box.left && mediaBox.top < box.bottom && mediaBox.bottom > box.top);

  const judged = [];
  const unjudged = [];
  for (const element of document.querySelectorAll("body *")) {
    const text = [...element.childNodes].filter(node => node.nodeType === 3 && node.textContent.trim())
      .map(node => node.textContent.trim()).join(" ");
    if (!text) continue;
    const box = element.getBoundingClientRect();
    if (box.width < 2 || box.height < 2) continue;
    const style = getComputedStyle(element);
    if (style.visibility === "hidden" || style.display === "none" || parseFloat(style.opacity) < 0.5) continue;
    const ink = parse(style.color);
    if (!ink) continue;
    if (underMedia(box)) { unjudged.push(text.slice(0, 24)); continue; }
    const back = ground(element);
    if (!back) { unjudged.push(text.slice(0, 24)); continue; }
    const size = parseFloat(style.fontSize);
    const weight = Number(style.fontWeight) || 400;
    const floor = size >= 24 || (size >= 18.66 && weight >= 700) ? 3 : 4.5;
    judged.push({ text: text.slice(0, 32), ratio: Math.round(ratio(ink, back) * 100) / 100, floor, size, weight });
  }
  const failing = judged.filter(item => item.ratio < item.floor);
  return { judged: judged.length, unjudged: unjudged.length, failing,
    minimum: judged.reduce((low, item) => Math.min(low, item.ratio), Infinity) };
};

const describe = () => {
  const element = document.activeElement;
  if (!element || element === document.body) return null;
  const style = getComputedStyle(element);
  const ring = style.outlineStyle !== "none" && parseFloat(style.outlineWidth) > 0;
  const shadow = style.boxShadow !== "none";
  return { tag: element.tagName.toLowerCase(), id: element.id, ring: ring || shadow,
    text: (element.textContent || "").replace(/\s+/g, " ").trim().slice(0, 20) };
};

const running = () => document.getAnimations()
  .filter(animation => animation.playState === "running" && animation.effect?.getTiming().iterations === Infinity)
  .map(animation => animation.animationName || animation.transitionProperty || "animation");

(async () => {
  const failures = [];
  const browser = await chromium.launch({ executablePath: ENGINE });
  try {
    for (const [width, height] of WIDTHS) {
      for (const route of ROUTES) {
        const page = await browser.newPage({ viewport: { width, height } });
        await page.goto(BASE + route, { waitUntil: "load" });
        const result = await page.evaluate(overflow);
        const pass = result.scrollWidth <= result.clientWidth + 1;
        console.log(`rails0: ${width}x${height} ${route} overflow ${pass ? "PASS" : "FAIL"} ${result.scrollWidth}/${result.clientWidth}${result.offenders.length ? " " + result.offenders.join(" | ") : ""}`);
        if (!pass) failures.push(`overflow ${route} at ${width}px`);
        await page.close();
      }
    }

    for (const route of DEEP) {
      const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
      await page.goto(BASE + route, { waitUntil: "load" });
      const result = await page.evaluate(contrast);
      const pass = result.failing.length === 0;
      console.log(`rails0: ${route} contrast ${pass ? "PASS" : "FAIL"} judged ${result.judged} minimum ${result.minimum} unjudged ${result.unjudged}`);
      for (const item of result.failing) {
        console.log(`rails0:   below floor ${item.ratio} < ${item.floor} ${item.size}px/${item.weight} ${JSON.stringify(item.text)}`);
      }
      if (!pass) failures.push(`contrast ${route}`);
      await page.close();
    }

    for (const route of DEEP) {
      const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
      await page.goto(BASE + route, { waitUntil: "load" });
      const stops = [];
      for (let index = 0; index < TAB_STOPS; index++) {
        await page.keyboard.press("Tab");
        stops.push(await page.evaluate(describe));
      }
      const reached = stops.filter(Boolean);
      const bare = reached.filter(stop => !stop.ring);
      const ordered = await page.evaluate(() => {
        const seen = [];
        for (const element of document.querySelectorAll("a[href], button, input, select, textarea, [tabindex]:not([tabindex='-1'])")) {
          if (element.getBoundingClientRect().width > 0) seen.push(element);
        }
        return seen.length;
      });
      const pass = reached.length >= TAB_STOPS - 2 && bare.length === 0;
      console.log(`rails0: ${route} focus ${pass ? "PASS" : "FAIL"} stops ${reached.length} bare ${bare.length} focusable ${ordered} first ${JSON.stringify(reached[0] && reached[0].text)}`);
      if (!pass) failures.push(`focus ${route}`);
      await page.close();
    }

    const calm = await browser.newPage({ viewport: { width: 1280, height: 800 }, reducedMotion: "reduce" });
    await calm.goto(BASE + DEEP[0], { waitUntil: "load" });
    await calm.waitForTimeout(1200);
    const moving = await calm.evaluate(running);
    console.log(`rails0: reduced motion ${moving.length === 0 ? "PASS" : "FAIL"} infinite-running ${moving.length} ${JSON.stringify(moving)}`);
    if (moving.length > 0) failures.push("reduced motion");
    await calm.close();

    for (const page of ["404.html", "422.html", "500.html"]) {
      for (const width of [320, 390]) {
        const view = await browser.newPage({ viewport: { width, height: 640 } });
        const response = await view.goto(`${BASE}/${page}`, { waitUntil: "load" });
        const result = await view.evaluate(overflow);
        const text = (await view.locator("body").innerText()).replace(/\s+/g, " ").trim().slice(0, 60);
        const pass = response.status() === 200 && result.scrollWidth <= result.clientWidth + 1;
        console.log(`rails0: ${page} ${width}px ${pass ? "PASS" : "FAIL"} ${result.scrollWidth}/${result.clientWidth} ${JSON.stringify(text)}`);
        if (!pass) failures.push(`${page} at ${width}px`);
        await view.close();
      }
    }

    const missing = await browser.newPage();
    const response = await missing.goto(BASE + MISSING);
    const status = response.status();
    console.log(`rails0: unknown route ${status === 404 ? "PASS" : "FAIL"} status ${status}`);
    if (status !== 404) failures.push("unknown route status");
    await missing.close();
  } finally {
    await browser.close();
  }

  console.log(failures.length === 0 ? "rails0: PASS every rendered check held" : `rails0: FAIL ${failures.length} checks: ${failures.join(", ")}`);
  exit(failures.length === 0 ? 0 : 1);
})();
