"use strict";

// Never fall back to a remote recognizer or a remote synthesis voice.
// onWord fires at each spoken word, so the face can move with real speech.
// Hands-free, dictation listens again after silence, and the page sends what
// it hears; speak's done callback says when the reply has been spoken.
function localSpeech(environment, note, transcript, language = "en-US", onWord = () => {}, onHearing = () => {}) {
  const synthesis = environment.speechSynthesis;
  const Recognition = environment.SpeechRecognition;
  let enabled = false, recognition = null, generation = 0, handsFree = false;
  const languageName = () => language === "nb-NO" ? "Norwegian" : "English";
  function voice() {
    const local = synthesis?.getVoices().filter(v => v.localService === true) || [];
    const tags = language === "nb-NO" ? ["nb", "no"] : ["en"];
    return local.find(v => v.lang.toLowerCase() === language.toLowerCase()) ||
      local.find(v => tags.includes(v.lang.toLowerCase().split("-")[0]));
  }
  function toggle() {
    if (enabled) {
      enabled = false;
      synthesis.cancel();
      note("Speech off.");
      return false;
    }
    enabled = !!voice();
    note(enabled ? "Local speech on." : "No installed local " + languageName() + " voice.");
    return enabled;
  }
  function speak(text, done = () => {}) {
    let finished = false;
    const finish = () => { if (!finished) { finished = true; done(); } };
    if (!enabled || !text?.trim()) { finish(); return; }
    const selected = voice();
    if (!selected) { enabled = false; note("Local voice unavailable."); finish(); return; }
    synthesis.cancel();
    // Split at whitespace without dropping any content, including long words.
    const parts = text.match(/[^\s]+(?:\s+[^\s]+){0,29}\s*/gu) || [];
    if (!parts.length) { finish(); return; }
    parts.forEach((part, index) => {
      const utterance = new environment.SpeechSynthesisUtterance(part);
      utterance.voice = selected;
      utterance.lang = selected.lang;
      utterance.onerror = event => { note("Speech stopped: " + event.error); finish(); };
      utterance.onboundary = event => { if (event.name !== "sentence") onWord(); };
      if (index === parts.length - 1) utterance.onend = finish;
      synthesis.speak(utterance);
    });
  }
  function setLanguage(value) {
    if (!["en-US", "nb-NO"].includes(value)) return enabled;
    stop();
    language = value;
    enabled = enabled && !!voice();
    note("Speech language: " + languageName() + (voice() ? "." : "; local voice unavailable."));
    return enabled;
  }
  function stopRecognition() {
    generation++;
    const active = recognition;
    recognition = null;
    onHearing(false);
    active?.abort();
  }
  async function listen() {
    stopRecognition();
    const current = generation;
    if (!Recognition || typeof Recognition.available !== "function" || !("processLocally" in Recognition.prototype)) {
      note("On-device dictation unavailable. Type or use your keyboard’s dictation; check its privacy settings.");
      return;
    }
    try {
      const availability = await Recognition.available({ langs: [language], processLocally: true });
      if (current !== generation) return;
      if (availability !== "available") { note("Install the local speech language pack in your browser first."); return; }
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
        // Silence is not an answer: hands-free listens again. Any other
        // failure stops, so a refused permission never loops.
        if (handsFree && !heard && (!failure || failure === "no-speech")) { listen(); return; }
        if (!handsFree) note("Dictation ended. Review the text before sending.");
      };
      recognition = instance;
      instance.start();
      note(handsFree ? "Listening on device; what you say is sent when you stop." : "Listening on device. Text is not sent automatically.");
    } catch (error) { if (current === generation) { recognition = null; note("Dictation unavailable: " + error.message); } }
  }
  function stop() {
    stopRecognition();
    synthesis?.cancel();
  }
  function setHandsFree(value) { handsFree = value; }
  return { toggle, speak, listen, stopRecognition, stop, setLanguage, setHandsFree, enabled: () => enabled };
}
