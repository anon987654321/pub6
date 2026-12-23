"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");

const page = fs.readFileSync(path.join(__dirname, "../../RAILS/master/index.html"), "utf8");

// UX065: the face must keep the prompt reachable while the mobile keyboard
// is open and respect the safe areas. The viewport machinery is extracted
// from the page and driven against recorder mocks, no browser needed.
const block = page.match(/function fitViewport\(\) \{[\s\S]*?fitViewport\(\);\n/);
assert.ok(block, "the fitViewport block is present in the page");
const source = block[0];

// A recorder element: addEventListener remembers the wiring.
function element() {
  return { listeners: [], addEventListener(type, fn) { this.listeners.push([type, fn]); } };
}

// A sandbox per scenario: the mocks remember the composed style and classes.
function sandbox({ viewport, innerHeightValue = 780, coarse = false, focused = false }) {
  const command = element();
  const windowElement = element();
  const properties = {};
  const classes = [];
  const root = {
    window: Object.assign(windowElement, viewport ? { visualViewport: Object.assign(element(), viewport) } : {}),
    document: {
      documentElement: { style: { setProperty: (k, v) => { properties[k] = v; }, removeProperty: k => { delete properties[k]; } } },
      body: { classList: { toggle: (name, force) => { classes.push([name, force]); } } },
      activeElement: focused ? command : null
    },
    innerHeight: innerHeightValue,
    matchMedia: query => ({ matches: coarse && query === "(pointer: coarse)" }),
    command
  };
  root.window.addEventListener = (type, fn) => windowElement.listeners.push([type, fn]);
  return { root, properties, classes, command, windowElement };
}

test("an open keyboard composes and pins the visible height", () => {
  const { root, properties, classes } = sandbox({ viewport: { height: 420.7, scale: 1 }, innerHeightValue: 780 });
  vm.runInNewContext(source, root);
  assert.equal(properties["--visible-height"], "421px");
  assert.deepEqual(classes.at(-1), ["composing", true]);
  assert.deepEqual(root.window.visualViewport.listeners.map(([type]) => type), ["resize"]);
});

test("a closed keyboard or desktop releases composing and keeps the height honest", () => {
  const { root, properties, classes } = sandbox({ viewport: { height: 780, scale: 1 }, innerHeightValue: 780 });
  vm.runInNewContext(source, root);
  assert.equal(properties["--visible-height"], "780px");
  assert.deepEqual(classes.at(-1), ["composing", false]);
});

test("a pinch zoom never pins a scaled height", () => {
  const { root, properties, classes } = sandbox({ viewport: { height: 300, scale: 1.6 }, innerHeightValue: 780 });
  vm.runInNewContext(source, root);
  assert.equal(properties["--visible-height"], undefined);
  assert.deepEqual(classes.at(-1), ["composing", false]);
});

test("a coarse pointer focuses the command into composing without a keyboard", () => {
  const { root, properties, classes, command } = sandbox({ coarse: true, focused: true });
  vm.runInNewContext(source, root);
  assert.equal(properties["--visible-height"], undefined);
  assert.deepEqual(classes.at(-1), ["composing", true]);
  const wiring = root.window.listeners.concat(command.listeners);
  assert.deepEqual(wiring.map(([type]) => type), ["resize", "focus", "blur"]);
});

test("the page declares cover fit and the safe-area paddings", () => {
  assert.match(page, /viewport-fit=cover/);
  assert.match(page, /env\(safe-area-inset-top\)/);
  assert.match(page, /env\(safe-area-inset-bottom\)/);
});
