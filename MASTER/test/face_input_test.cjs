"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");

const page = fs.readFileSync(path.join(__dirname, "../../RAILS/master/index.html"), "utf8");

// UX005: the input stays stable while the stream runs — read-only with the
// draft intact and visible, never hidden or cleared mid-stream, the Stop
// button standing in for Send, the stream writing only to the transcript,
// a cancelled turn keeping the draft, and the finally restoring everything.
const block = page.match(/terminal\.addEventListener\("submit"[\s\S]*?\n\}\);/);
assert.ok(block, "the submit handler is present in the page");
const source = block[0];

function sandbox({ answer } = {}) {
  const calls = { note: [], follow: [], activity: 0, finish: 0, append: [], resume: 0, request: [] };
  const root = {
    terminal: { addEventListener(type, fn) { root.submit = fn; } },
    connected: true, ready: true, turnBusy: false, sendWhenReady: false, voiceSubmission: false,
    command: { value: "hello", readOnly: false, disabled: false, focus() {} },
    send: { disabled: false, hidden: false },
    stopTurn: { hidden: true, disabled: false },
    history: [], historyIndex: 0, draft: "",
    authGeneration: 1, activeTurn: null,
    promptLabel: { textContent: "you", classList: { toggle() {} } },
    speech: { stopRecognition() {}, enabled: () => false, speak() {} },
    preferences: { language: "nb-NO" },
    activity: () => { calls.activity += 1; },
    note: word => calls.note.push(word),
    newTurnId: () => "turn-9",
    followLive: turn => calls.follow.push(turn),
    finishLive: () => { calls.finish += 1; },
    append: (text, reply, label) => calls.append.push([text, reply, label]),
    showPrompt: () => {},
    lockTerminal: () => {},
    clearOutput: () => {},
    updateHistoryControls: () => {},
    releaseMedia: () => {},
    confirmVoiceDelivery: () => {},
    resumeListening: () => { calls.resume += 1; },
    toggleSpeech: () => {}, stopMic: () => {}, mic: { click() {} }, connect: { focus() {} },
    requestTurn: async (...args) => {
      calls.request.push(args);
      if (!answer) return new Promise(() => {});
      return answer;
    }
  };
  return { root, calls };
}

const flush = () => new Promise(resolve => setImmediate(resolve));

test("a running turn keeps the draft visible, read-only and untouched by the stream", async () => {
  const { root, calls } = sandbox();
  vm.runInNewContext(source, root);
  root.submit({ preventDefault() {} });
  await flush();
  assert.equal(root.command.readOnly, true, "the input is read-only during the turn");
  assert.equal(root.command.value, "hello", "the draft survives mid-stream");
  assert.equal(root.command.hidden, undefined, "the input is never hidden");
  assert.equal(root.send.hidden, true, "send stands down while streaming");
  assert.deepEqual(root.stopTurn, { hidden: false, disabled: false }, "stop takes over");
  assert.deepEqual(calls.follow, ["turn-9"]);
  assert.deepEqual(calls.note, ["thinking"]);
});

test("a second submit while the turn runs is refused, not queued", async () => {
  const { root, calls } = sandbox();
  vm.runInNewContext(source, root);
  root.submit({ preventDefault() {} });
  await flush();
  root.submit({ preventDefault() {} });
  assert.equal(calls.request.length, 1, "no second request");
  assert.deepEqual(calls.note, ["thinking"], "no new note");
  assert.equal(root.command.value, "hello");
});

test("a finished turn restores the input and spends the draft", async () => {
  const { root, calls } = sandbox({
    answer: { response: { ok: true, status: 200 }, result: { status: "PASS", reason: "done", reply: "Hi" } }
  });
  vm.runInNewContext(source, root);
  root.submit({ preventDefault() {} });
  await flush(); await flush(); await flush();
  assert.deepEqual(calls.append[0][0], "Hi");
  assert.equal(root.command.value, "", "a finished turn clears the draft");
  assert.equal(root.command.readOnly, false, "the input is writable again");
  assert.equal(root.send.hidden, false, "send returns");
  assert.equal(root.stopTurn.hidden, true, "stop stands down");
  assert.equal(root.turnBusy, false);
  assert.equal(calls.resume, 1);
});

test("a cancelled turn restores the input and keeps the draft", async () => {
  const { root, calls } = sandbox({
    answer: { response: { ok: true, status: 200 }, result: { status: "PASS", reason: "cancelled at model boundary; provider-side cancellation unverified" } }
  });
  vm.runInNewContext(source, root);
  root.submit({ preventDefault() {} });
  await flush(); await flush(); await flush();
  assert.equal(root.command.value, "hello", "a cancelled turn keeps the draft");
  assert.equal(root.command.readOnly, false, "the input is writable again");
  assert.match(calls.note.at(-1), /cancelled at model boundary/);
});
