"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const page = fs.readFileSync(path.join(__dirname, "../../RAILS/master/index.html"), "utf8");
const rule = selector => page.match(new RegExp(selector.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\s*\\{[^}]*\\}"));

// UX078: every surface that can carry an identifier — the transcript, the
// boot log and the status line — wraps anywhere instead of widening the
// layout or clipping the text.
test("the identifier surfaces wrap anywhere", () => {
  for (const selector of ["#transcript", "#boot-details pre", "#status"]) {
    const block = rule(selector);
    assert.ok(block, `${selector} has a rule`);
    if (selector === "#status") assert.match(block[0], /overflow-wrap:\s*anywhere/);
    else {
      assert.match(block[0], /white-space:\s*pre-wrap/);
      assert.match(block[0], /overflow-wrap:\s*anywhere/);
    }
  }
});

// UX081: the focus ring is declared on every interactive surface and cannot
// be clipped — the ring draws outside with an offset, and the command keeps
// its ring as the prompt underline, which no container clips; forced-colors
// mode restores a canvas ring on the command itself.
test("the focus ring is declared, offset and unclippable", () => {
  const ring = page.match(/input:focus-visible[^{]*\{[^}]*\}/);
  assert.ok(ring, "the interactive ring rule is present");
  assert.match(ring[0], /outline:\s*1px solid currentColor/);
  assert.match(ring[0], /outline-offset:\s*2px/);
  const select = rule("select:focus-visible");
  assert.match(select[0], /outline:\s*1px solid currentColor/);
  const zeroed = rule("#command:focus-visible");
  assert.match(zeroed[0], /outline:\s*0/);
  const prompt = rule(".prompt:focus-within");
  assert.match(prompt[0], /border-bottom-color/);
  const forced = page.match(/#command:focus-visible\s*\{\s*outline:\s*1px solid CanvasText/);
  assert.ok(forced, "forced-colors mode restores a ring on the command");
});
