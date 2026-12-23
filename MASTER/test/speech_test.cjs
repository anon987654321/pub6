"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../../RAILS/master/speech.js"), "utf8");
const make = vm.runInNewContext(source + "\nlocalSpeech", { setTimeout });

test("remote speech voices are refused and local voices retain the full text", async () => {
  const spoken = [];
  const notes = [];
  const voices = [{ lang: "en-US", localService: false }];
  const env = {
    speechSynthesis: { getVoices: () => voices, cancel() {}, speak: utterance => spoken.push(utterance) },
    SpeechSynthesisUtterance: class { constructor(text) { this.text = text; } }
  };
  const speech = make(env, msg => notes.push(msg), () => {});
  assert.equal(speech.enabled(), false);
  assert.equal(speech.toggle(), false);
  assert.match(notes.at(-1), /No installed local/);
  assert.equal(speech.enabled(), false);
  await speech.speak("Not sent");
  assert.equal(spoken.length, 0);
  voices.push({ lang: "en-US", localService: true });
  assert.equal(speech.toggle(), true);
  assert.equal(speech.enabled(), true);
  const text = "  " + Array.from({ length: 90 }, (_, i) => "word" + i).join(" \n") + "\t";
  await speech.speak(text);
  assert.equal(spoken.map(u => u.text).join(""), text);
  assert.ok(spoken.every(u => u.voice.localService));
});

test("the declared character reaches every utterance and a bad preset is refused", async () => {
  const spoken = [];
  const voices = [{ lang: "en-US", localService: true }];
  const env = {
    speechSynthesis: { getVoices: () => voices, cancel() {}, speak: utterance => spoken.push(utterance) },
    SpeechSynthesisUtterance: class { constructor(text) { this.text = text; this.rate = 1; this.pitch = 1; } }
  };
  const speech = make(env, () => {}, () => {});
  assert.equal(speech.enabled(), true);
  assert.equal(speech.setCharacter({ rate: 0.92, pitch: 0.94 }), true);
  await speech.speak("One voice under one name.");
  assert.equal(spoken.at(-1).rate, 0.92);
  assert.equal(spoken.at(-1).pitch, 0.94);
  assert.equal(speech.setCharacter({ rate: "loud", pitch: 0.94 }), false);
  assert.equal(speech.setCharacter(null), false);
  await speech.speak("Dry again.");
  assert.equal(spoken.at(-1).rate, 1);
  assert.equal(spoken.at(-1).pitch, 1);
  assert.equal(speech.setCharacter({ rate: 1.02, pitch: 1.08 }), true);
  await speech.speak("Engineer.");
  assert.equal(spoken.at(-1).rate, 1.02);
  assert.equal(spoken.at(-1).pitch, 1.08);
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

test("Norwegian selection uses only local Norwegian voices and stops prior speech", async () => {
  const spoken = [];
  const notes = [];
  let stopped = 0;
  const voices = [{ lang: "en-US", localService: true }, { lang: "nb-NO", localService: false }, { lang: "no-NO", localService: true }];
  const env = {
    speechSynthesis: { getVoices: () => voices, cancel() { stopped++; }, speak: utterance => spoken.push(utterance) },
    SpeechSynthesisUtterance: class { constructor(text) { this.text = text; } }
  };
  const speech = make(env, msg => notes.push(msg), () => {});
  assert.equal(speech.enabled(), true);
  assert.equal(speech.setLanguage("nb-NO"), true);
  await speech.speak("Hei MASTER.");
  assert.equal(spoken[0].voice.lang, "no-NO");
  assert.equal(spoken[0].voice.localService, true);
  assert.ok(stopped > 0);
  assert.equal(speech.setLanguage("invalid"), true);
  voices.pop();
  assert.equal(speech.setLanguage("nb-NO"), false);
  assert.match(notes.at(-1), /local voice unavailable/);
  assert.equal(speech.enabled(), false);
  await speech.speak("No local voice");
  assert.equal(spoken.length, 1);
});

test("a spoken reply reports done once, after its last part", async () => {
  const spoken = [];
  const env = {
    speechSynthesis: { getVoices: () => [{ lang: "en-US", localService: true }], cancel() {}, speak: u => spoken.push(u) },
    SpeechSynthesisUtterance: class { constructor(text) { this.text = text; } }
  };
  const speech = make(env, () => {}, () => {});
  let done = 0;
  assert.equal(speech.enabled(), true);
  assert.equal(speech.toggle(), false);
  await speech.speak("nothing yet", () => done++);
  assert.equal(done, 1, "speech off is done at once");
  assert.equal(speech.toggle(), true);
  await speech.speak(Array.from({ length: 70 }, () => "word").join(" "), () => done++);
  assert.equal(spoken.length, 3);
  assert.equal(spoken[0].onend, undefined);
  spoken.at(-1).onend();
  spoken.at(-1).onerror({ error: "interrupted" });
  assert.equal(done, 2);
});

test("stopping a reply before asynchronous voice selection queues no stale speech", async () => {
  const spoken = [];
  let loaded, voices = [];
  const env = {
    speechSynthesis: {
      getVoices: () => voices,
      addEventListener: (_, callback) => { loaded = callback; },
      cancel() {},
      speak: u => spoken.push(u)
    },
    SpeechSynthesisUtterance: class { constructor(text) { this.text = text; } }
  };
  const speech = make(env, () => {}, () => {});
  let done = 0;
  const stale = speech.speak("stale", () => done++);
  assert.equal(speech.busy(), true);
  speech.stop();
  voices = [{ lang: "en-US", localService: true }];
  loaded();
  await stale;
  assert.equal(speech.busy(), false);
  assert.equal(spoken.length, 0);
  assert.equal(done, 0);
  await speech.speak("current", () => done++);
  assert.equal(spoken[0].text, "current");
  spoken[0].onend();
  assert.equal(done, 1);
});

test("hands-free dictation listens again after silence but never after a refusal", async () => {
  const started = [];
  class Recognition {
    get processLocally() { return this.local; }
    set processLocally(value) { this.local = value; }
    static async available() { return "available"; }
    start() { started.push(this); }
    abort() {}
  }
  const notes = [], heard = [];
  const speech = make({ SpeechRecognition: Recognition }, msg => notes.push(msg), text => heard.push(text));
  const settle = () => new Promise(resolve => setTimeout(resolve, 0));
  speech.setHandsFree(true);
  await speech.listen();
  started[0].onerror({ error: "no-speech" });
  started[0].onend();
  await settle();
  assert.equal(started.length, 2, "silence listens again");
  assert.ok(!notes.some(msg => msg.includes("no-speech")));
  started[1].onresult({ resultIndex: 0, results: [Object.assign([{ transcript: "hello" }], { isFinal: true })] });
  started[1].onend();
  await settle();
  assert.deepEqual(heard, ["hello"]);
  assert.equal(started.length, 2, "a heard phrase waits for the reply");
  await speech.listen();
  started[2].onerror({ error: "not-allowed" });
  started[2].onend();
  await settle();
  assert.equal(started.length, 3, "a refusal stops");
});

test("hearing is speech, not permission, and clears when recognition stops", async () => {
  let active;
  class Recognition {
    get processLocally() { return true; }
    set processLocally(value) { assert.equal(value, true); }
    static async available() { return "available"; }
    start() { active = this; }
    abort() {}
  }
  const hearing = [];
  const speech = make({ SpeechRecognition: Recognition }, () => {}, () => {},
    "en-US", () => {}, value => hearing.push(value));
  await speech.listen();
  assert.equal(hearing.at(-1), false);
  active.onspeechstart();
  assert.equal(hearing.at(-1), true);
  active.onspeechend();
  assert.equal(hearing.at(-1), false);
  active.onspeechstart();
  speech.stopRecognition();
  active.onspeechstart();
  assert.equal(hearing.at(-1), false);
});
