"use strict";

// Never fall back to a remote recognizer or a remote synthesis voice.
// onWord fires at each spoken word, so the face can move with real speech.
// Hands-free, dictation listens again after silence, and the page sends what
// it hears; speak's done callback says when the reply has been spoken.
// onState reports what recognition is doing: listening, downloading or idle.
function localSpeech(environment, note, transcript, language = "en-US", onWord = () => {}, onHearing = () => {}, onState = () => {}) {
  const synthesis = environment.speechSynthesis;
  const Recognition = environment.SpeechRecognition || environment.webkitSpeechRecognition;
  // Replies are spoken unless the visitor turns speech off.
  let enabled = canSpeak(), recognition = null, generation = 0, handsFree = false, reply = 0, busy = false;
  // The declared character's browser-buildable subset (speechSynthesis
  // multipliers), served in /voice.json. Without it the voice stays dry.
  let character = null;
  function setCharacter(preset) {
    if (!preset || typeof preset !== "object") { character = null; return false; }
    const rate = Number(preset.rate), pitch = Number(preset.pitch);
    if (!Number.isFinite(rate) || !Number.isFinite(pitch)) { character = null; return false; }
    character = { rate, pitch };
    return true;
  }
  const languageName = () => language === "nb-NO" ? "Norwegian" : "English";
  function voice() {
    const local = synthesis?.getVoices().filter(v => v.localService === true) || [];
    const tags = language === "nb-NO" ? ["nb", "no"] : ["en"];
    const spoken = local.filter(v => tags.includes(v.lang.toLowerCase().split("-")[0]));
    // Systems list novelty voices first. Prefer the recorded ones, best quality
    // first, then any voice that is not a joke.
    const rank = v => (/premium|enhanced|natural|neural/i.test(v.name) ? 4 : 0) +
      (/^(Ava|Zoe|Evan|Samantha|Daniel|Nora|Karen|Moira|Tessa|Microsoft|Google)\b/.test(v.name) ? 2 : 0) +
      (v.lang.toLowerCase() === language.toLowerCase() ? 1 : 0) -
      (/^(Albert|Bad News|Bahh|Bells|Boing|Bubbles|Cellos|Good News|Jester|Organ|Superstar|Trinoids|Whisper|Wobble|Zarvox|Fred|Ralph|Junior|Kathy|Eddy|Flo|Grandma|Grandpa|Reed|Rocko|Sandy|Shelley)\b/.test(v.name) ? 8 : 0);
    return spoken.sort((a, b) => rank(b) - rank(a))[0];
  }
  function canSpeak() {
    return !!synthesis && (!synthesis.getVoices().length || !!voice());
  }
  // Browsers load their voices after the page; wait for them once.
  async function settledVoice() {
    if (!voice() && synthesis && !synthesis.getVoices().length) await new Promise(resolve => {
      synthesis.addEventListener?.("voiceschanged", resolve, { once: true });
      setTimeout(resolve, 1500);
    });
    return voice();
  }
  function toggle() {
    if (enabled) {
      enabled = false;
      reply++; busy = false;
      synthesis.cancel();
      note("Speech off.");
      return false;
    }
    enabled = canSpeak();
    note(enabled ? "Local speech on." : "No installed local " + languageName() + " voice.");
    return enabled;
  }
  // Technical tokens read as prose confuse the ear. A slash command drops the
  // slash the eye reads but the voice stumbles on, and an identifier that
  // runs capital letters into digits (UX087, MN-041) is spelled. Prose, code
  // fences and ordinary words are untouched.
  function speakable(text) {
    return text
      .replace(/(^|[\s("])\/([a-z][\w-]*)/gi, "$1$2")
      .replace(/\b[A-Z]{2,}(?:[-.]?\d+)+\b/g, match => match.split("").join(" "));
  }
  // Phrasing: sentences group up to the 30-word ceiling, so the engine's
  // between-utterance pause lands on a sentence boundary instead of mid
  // clause. A sentence longer than the ceiling splits at word bounds, exactly
  // as before; no byte of the reply is dropped.
  function phrases(text) {
    const sentences = text.match(/[^.!?…]+[.!?…]+["')\]]*\s*|[^.!?…]+$/gu) || [];
    const parts = [];
    let queue = "", words = 0;
    const flush = () => { if (queue.trim()) parts.push(queue); queue = ""; words = 0; };
    for (const sentence of sentences) {
      const count = (sentence.match(/\S+/g) || []).length;
      if (count > 30) {
        flush();
        parts.push(...(sentence.match(/\s*[^\s]+(?:\s+[^\s]+){0,29}\s*/gu) || []));
        continue;
      }
      if (words + count > 30) flush();
      queue += sentence;
      words += count;
    }
    flush();
    return parts;
  }
  async function speak(text, done = () => {}) {
    let finished = false;
    const turn = ++reply;
    const finish = () => {
      if (finished) return;
      finished = true;
      if (turn !== reply) return;
      busy = false;
      done();
    };
    if (!enabled || !text?.trim()) { finish(); return; }
    // Set before any voice is found, so the microphone never hears the reply.
    busy = true;
    const selected = await settledVoice();
    if (turn !== reply || !enabled) return;
    if (!selected) { enabled = false; note("No installed local " + languageName() + " voice, so replies are shown only."); finish(); return; }
    synthesis.cancel();
    const parts = phrases(speakable(text));
    if (!parts.length) { finish(); return; }
    parts.forEach((part, index) => {
      const utterance = new environment.SpeechSynthesisUtterance(part);
      utterance.voice = selected;
      utterance.lang = selected.lang;
      if (character) {
        utterance.rate = character.rate;
        utterance.pitch = character.pitch;
      }
      utterance.onerror = event => {
        if (turn !== reply || finished) return;
        note("Speech stopped: " + event.error);
        finish();
        synthesis.cancel();
      };
      utterance.onboundary = event => { if (turn === reply && !finished && event.name !== "sentence") onWord(); };
      if (index === parts.length - 1) utterance.onend = finish;
      synthesis.speak(utterance);
    });
  }
  function setLanguage(value) {
    if (!["en-US", "nb-NO"].includes(value)) return enabled;
    stop();
    language = value;
    enabled = enabled && canSpeak();
    note("Speech language: " + languageName() + (voice() ? "." : "; local voice unavailable."));
    return enabled;
  }
  function stopRecognition() {
    generation++;
    const active = recognition;
    recognition = null;
    onHearing(false);
    onState("idle");
    active?.abort();
  }
  async function listen() {
    stopRecognition();
    const current = generation;
    if (!Recognition || typeof Recognition.available !== "function" || !("processLocally" in Recognition.prototype)) {
      note("This browser cannot recognize speech on the device. Type, or use your keyboard’s dictation.");
      return false;
    }
    try {
      const pack = { langs: [language], processLocally: true };
      let availability = await Recognition.available(pack);
      if (current !== generation) return true;
      if (["downloadable", "downloading"].includes(availability) && typeof Recognition.install === "function") {
        onState("downloading");
        note("Downloading the " + languageName() + " speech pack for this browser.");
        availability = await Recognition.install(pack) ? "available" : "failed";
        if (current !== generation) return true;
        onState("idle");
      }
      if (availability !== "available") {
        note(languageName() + " speech could not be set up in this browser. Type instead, or choose another speech language.");
        return false;
      }
      const instance = new Recognition();
      instance.processLocally = true;
      if (instance.processLocally !== true) throw new Error("local-only recognition not supported");
      instance.lang = language;
      instance.interimResults = false;
      instance.continuous = false;
      let heard = false, failure = null;
      instance.onspeechstart = () => { if (current === generation) onHearing(true); };
      instance.onspeechend = () => { if (current === generation) onHearing(false); };
      instance.onresult = event => {
        if (current !== generation) return;
        for (let i = event.resultIndex; i < event.results.length; i++) {
          if (!event.results[i].isFinal || !event.results[i][0].transcript.trim()) continue;
          heard = true;
          transcript(event.results[i][0].transcript);
        }
      };
      instance.onerror = event => {
        if (current !== generation) return;
        failure = event.error;
        onHearing(false);
        if (!(handsFree && failure === "no-speech")) note("Dictation stopped: " + failure);
      };
      instance.onend = () => {
        if (current !== generation) return;
        recognition = null;
        onHearing(false);
        onState("idle");
        // Silence is not an answer: hands-free listens again. Any other
        // failure stops, so a refused permission never loops.
        if (handsFree && !heard && (!failure || failure === "no-speech")) { listen(); return; }
        if (!handsFree) note("Dictation ended. Review the text before sending.");
      };
      recognition = instance;
      instance.start();
      onState("listening");
      note(handsFree ? "Listening on device; what you say is sent when you stop." : "Listening on device. Text is not sent automatically.");
      return true;
    } catch (error) {
      if (current !== generation) return true;
      recognition = null;
      onState("idle");
      note("Dictation unavailable: " + error.message);
      return false;
    }
  }
  function stop() {
    stopRecognition();
    reply++; busy = false;
    synthesis?.cancel();
  }
  function setHandsFree(value) { handsFree = value; }
  function speaking() { return enabled && !!synthesis?.speaking; }
  return { toggle, speak, speaking, busy: () => busy, listen, stopRecognition, stop, setLanguage, setHandsFree, setCharacter, enabled: () => enabled };
}
