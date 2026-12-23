"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const rails = path.join(__dirname, "../../RAILS");
const read = name => fs.readFileSync(path.join(rails, name), "utf8");

// UX079: every surface that shows a ticking number renders it with tabular
// numerals, so the digits hold their columns instead of jittering each
// second. The playlist transport duration is the live ticker; amber and
// bsdports already declare the feature on their numeric surfaces.
test("the playlist transport duration renders tabular numerals", () => {
  const css = read("brgen/app/assets/stylesheets/_brgen_vertical_surfaces.scss");
  const rule = css.match(/\.playlist_transport_time \{[^}]*\}/);
  assert.ok(rule, "the transport time rule is present");
  assert.match(rule[0], /font-variant-numeric:\s*tabular-nums/);
});

test("amber and bsdports keep tabular numerals on their numeric surfaces", () => {
  assert.match(read("amber/app/assets/stylesheets/application.scss"), /font-variant-numeric:\s*lining-nums tabular-nums/);
  assert.match(read("bsdports/app/assets/stylesheets/application.scss"), /font-variant-numeric:\s*tabular-nums/);
});
