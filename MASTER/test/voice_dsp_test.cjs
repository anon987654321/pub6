"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../../RAILS/master/voice_dsp.js"), "utf8");
const make = vm.runInNewContext(source + "\nroomTone", {});

// A recorder AudioContext: every node remembers its parameters and
// connections, so the test asserts the declared graph, not sound.
function recorder(now = 0) {
  const nodes = [];
  const node = kind => {
    const record = { kind, connected: [], started: null, stopped: null };
    if (kind === "oscillator") {
      record.frequency = { value: 0 };
      record.detune = { value: 0 };
    } else {
      record.gain = { value: 0, ramps: [],
        setValueAtTime(value) { this.value = value; },
        linearRampToValueAtTime(value, time) { this.value = value; this.ramps.push([value, time]); },
        cancelScheduledValues() {} };
    }
    record.connect = to => { record.connected.push(to); return to; };
    record.start = time => { record.started = time; };
    record.stop = time => { record.stopped = time; };
    nodes.push(record);
    return record;
  };
  const context = {
    currentTime: now,
    destination: { kind: "destination" },
    createOscillator: () => node("oscillator"),
    createGain: () => node("gain")
  };
  return { context, nodes };
}

const bedGain = nodes => nodes.filter(n => n.kind === "gain").at(-1);

test("the room bed is built from the declared FM spec", () => {
  const spec = { carrier_hz: 116, ratio: 2.0, index: 0.06, wow: { hz: 0.18, cents: 7 }, gain: 0.035, attack_ms: 2400, release_ms: 1400 };
  const { context, nodes } = recorder(10);
  const room = make({ audio: context }, spec);
  assert.equal(room.active(), false);
  assert.equal(room.start(), true);
  assert.equal(room.active(), true);
  const carriers = nodes.filter(n => n.kind === "oscillator");
  assert.equal(carriers.length, 3);
  assert.equal(carriers[0].frequency.value, 116);
  assert.equal(carriers[1].frequency.value, 232);
  assert.equal(carriers[2].frequency.value, 0.18);
  assert.equal(carriers[0].connected[0], bedGain(nodes));
  assert.equal(carriers[1].connected[0].gain.value, 116 * 0.06);
  assert.equal(carriers[1].connected[0].connected[0], carriers[0].frequency);
  assert.equal(carriers[2].connected[0].gain.value, 7);
  assert.equal(carriers[2].connected[0].connected[0], carriers[0].detune);
  assert.deepEqual(bedGain(nodes).gain.ramps, [[0.035, 12.4]]);
  carriers.forEach(carrier => assert.equal(carrier.started, 10));
  assert.equal(bedGain(nodes).connected.at(-1).kind, "destination");
});

test("start refuses to double-build and stop fades out then stops the oscillators", () => {
  const { context, nodes } = recorder(0);
  const room = make({ audio: context }, { attack_ms: 2400, release_ms: 1400 });
  assert.equal(room.start(), true);
  assert.equal(room.start(), false);
  assert.equal(nodes.filter(n => n.kind === "oscillator").length, 3);
  assert.equal(room.stop(), true);
  assert.equal(room.stop(), false);
  assert.deepEqual(bedGain(nodes).gain.ramps.at(-1), [0, 1.4]);
  nodes.filter(n => n.kind === "oscillator").forEach(carrier => assert.equal(carrier.stopped, 1.45));
  assert.equal(room.active(), false);
});

test("a room without a context stays inert and defaults hold", () => {
  const room = make({}, {});
  assert.equal(room.start(), false);
  assert.equal(room.stop(), false);
  const { context, nodes } = recorder(0);
  const declared = make({ audio: context }, {});
  assert.equal(declared.start(), true);
  assert.equal(nodes.filter(n => n.kind === "oscillator")[0].frequency.value, 116);
  assert.equal(bedGain(nodes).gain.ramps.at(-1)[0], 0.035);
});
