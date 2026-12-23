"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");

const page = fs.readFileSync(path.join(__dirname, "../../RAILS/master/index.html"), "utf8");

// UX064: the live stream ends in an explicit state — finished or cancelled
// stop the poll, an expired session locks the terminal, a transport failure
// defers to the final turn response, and a hidden document pauses. The poll
// block is extracted from the page and driven against recorder mocks, no
// browser needed.
const block = page.match(/function finishLive\(\) \{[\s\S]*?\n  liveTimer = setTimeout\(poll, 1000\);\n\}/);
assert.ok(block, "the finishLive and followLive block is present in the page");
const source = block[0];

// A sandbox per scenario: every external the poll touches is a recorder.
function sandbox({ answers = [], hidden = false } = {}) {
  const calls = { setTimeout: [], clearTimeout: [], note: [], lock: [], composed: [] };
  const live = { children: [], append(node) { this.children.push(node); } };
  const spans = [];
  const root = {
    transcript: Object.assign(live, {
      textContent: "", hidden: true, scrollTop: 0, scrollHeight: 0, clientHeight: 0
    }),
    document: {
      hidden,
      createElement: () => { const span = { textContent: "", children: [], append(node) { this.children.push(node); }, setAttribute() {}, removed: false, remove() { this.removed = true; } }; spans.push(span); return span; },
      createTextNode: text => ({ text })
    },
    activeTurn: "turn-1",
    liveEpoch: 0,
    liveTimer: null,
    liveText: null,
    updateComposition: () => calls.composed.push(1),
    note: word => calls.note.push(word),
    lockTerminal: word => calls.lock.push(word),
    requestTurn: async () => {
      const answer = answers.shift();
      if (!answer) throw new Error("transport down");
      if (answer.throw) throw new Error("transport down");
      return { response: { ok: answer.ok !== false, status: answer.status || 200 }, result: answer.result || {} };
    },
    setTimeout: (fn, ms) => { const id = { fn, ms }; calls.setTimeout.push(id); return id; },
    clearTimeout: id => calls.clearTimeout.push(id)
  };
  return { root, calls, spans };
}

// Drive one tick: run the scheduled poll and flush its async body.
async function tick(scheduled) {
  scheduled.fn();
  await new Promise(resolve => setImmediate(resolve));
  await new Promise(resolve => setImmediate(resolve));
}

// The page block declares the machinery; the test starts it like the page does.
function run(source, root) {
  vm.runInNewContext(source + '\nfollowLive("turn-1");', root);
}

test("a finished stream stops the poll with its terminal state", async () => {
  const { root, calls, spans } = sandbox({ answers: [{ result: { delta: "Hello", cursor: 5, state: "finished" } }] });
  run(source, root);
  assert.equal(calls.setTimeout.length, 1, "followLive schedules exactly one poll");
  await tick(calls.setTimeout[0]);
  assert.deepEqual(calls.note, ["thinking"]);
  assert.equal(spans[0].textContent, "Generating (provisional)\n");
  assert.equal(spans[0].children[0].text, "Hello");
  assert.equal(calls.setTimeout.length, 1, "no further poll after finished");
  assert.deepEqual(calls.lock, []);
});

test("a cancelled stream stops the poll too", async () => {
  const { root, calls } = sandbox({ answers: [{ result: { delta: "He", cursor: 2 } }, { result: { state: "cancelled" } }] });
  run(source, root);
  await tick(calls.setTimeout[0]);
  await tick(calls.setTimeout[1]);
  assert.equal(calls.setTimeout.length, 2, "no further poll after cancelled");
});

test("an unfinished stream keeps polling", async () => {
  const { root, calls } = sandbox({ answers: [{ result: { delta: "He", cursor: 2 } }] });
  run(source, root);
  await tick(calls.setTimeout[0]);
  assert.equal(calls.setTimeout.length, 2, "the poll reschedules while the stream runs");
});

test("an expired session locks the terminal instead of polling on", async () => {
  const { root, calls } = sandbox({ answers: [{ status: 401 }] });
  run(source, root);
  await tick(calls.setTimeout[0]);
  assert.equal(calls.lock.length, 1);
  assert.equal(calls.setTimeout.length, 1, "no further poll after the lock");
});

test("a transport failure keeps polling and defers to the final response", async () => {
  const { root, calls } = sandbox({ answers: [{ throw: true }] });
  run(source, root);
  await tick(calls.setTimeout[0]);
  assert.deepEqual(calls.note, []);
  assert.equal(calls.setTimeout.length, 2, "the poll survives a transport failure");
});

test("a hidden document pauses the stream without losing the turn", async () => {
  const { root, calls } = sandbox({ answers: [{ result: { delta: "He", cursor: 2 } }], hidden: true });
  run(source, root);
  await tick(calls.setTimeout[0]);
  assert.deepEqual(calls.note, [], "the hidden tick never reached the answer");
  assert.equal(calls.setTimeout.length, 1, "no poll runs while the document hides");
});
