"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../../RAILS/master/speech.js"), "utf8");
const make = vm.runInNewContext(source + "\nlocalSpeech");

test("remote speech voices are refused and local voices retain the full text", () => {
  const spoken = [];
  const notes = [];
  const voices = [{ lang: "en-US", localService: false }];
  const env = {
    speechSynthesis: { getVoices: () => voices, cancel() {}, speak: utterance => spoken.push(utterance) },
    SpeechSynthesisUtterance: class { constructor(text) { this.text = text; } }
  };
  const speech = make(env, msg => notes.push(msg), () => {});
  assert.equal(speech.toggle(), false);
  speech.speak("Not sent");
  assert.equal(spoken.length, 0);
  voices.push({ lang: "en-US", localService: true });
  assert.equal(speech.toggle(), true);
  const text = Array.from({ length: 90 }, (_, i) => "word" + i).join(" ");
  speech.speak(text);
  assert.equal(spoken.map(u => u.text).join(""), text);
  assert.ok(spoken.every(u => u.voice.localService));
});

test("only installed on-device recognizers start and return editable text", async () => {
  let active, availability = "unavailable", starts = 0;
  const values = [];
  class Recognition {
    get processLocally() { return this.local; }
    set processLocally(value) { this.local = value; }
    static async available(options) { assert.equal(options.processLocally, true); return availability; }
    start() { assert.equal(this.processLocally, true); starts++; active = this; }
    abort() {}
  }
  const speech = make({ SpeechRecognition: Recognition }, () => {}, text => values.push(text));
  await speech.listen();
  assert.equal(starts, 0);
  availability = "available";
  await speech.listen();
  assert.equal(starts, 1);
  const result = [{ transcript: "draft only" }];
  result.isFinal = true;
  active.onresult({ resultIndex: 0, results: [result] });
  assert.deepEqual(values, ["draft only"]);
  speech.stopRecognition();
  active.onresult({ resultIndex: 0, results: [result] });
  assert.deepEqual(values, ["draft only"]);
});
