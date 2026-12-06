"use strict";

// Never fall back to a remote recognizer or a remote synthesis voice.
function localSpeech(environment, note, transcript, language = "en-US") {
  const synthesis = environment.speechSynthesis;
  const Recognition = environment.SpeechRecognition;
  let enabled = false, recognition = null, generation = 0;
  function voice() {
    return synthesis?.getVoices().find(v => v.localService === true && v.lang.toLowerCase().startsWith(language.slice(0, 2).toLowerCase()));
  }
  function toggle() {
    if (enabled) {
      enabled = false;
      synthesis.cancel();
      note("Speech off.");
      return false;
    }
    enabled = !!voice();
    note(enabled ? "Local speech on." : "No installed local English voice.");
    return enabled;
  }
  function speak(text) {
    if (!enabled || !text?.trim()) return;
    const selected = voice();
    if (!selected) { enabled = false; note("Local voice unavailable."); return; }
    synthesis.cancel();
    // Split at whitespace without dropping any content, including long words.
    for (const part of text.match(/[^\s]+(?:\s+[^\s]+){0,29}\s*/gu) || []) {
      const utterance = new environment.SpeechSynthesisUtterance(part);
      utterance.voice = selected;
      utterance.lang = selected.lang;
      utterance.onerror = event => note("Speech stopped: " + event.error);
      synthesis.speak(utterance);
    }
  }
  function stopRecognition() {
    generation++;
    const active = recognition;
    recognition = null;
    active?.abort();
  }
  async function listen() {
    stopRecognition();
    const current = generation;
    if (!Recognition || typeof Recognition.available !== "function" || !("processLocally" in Recognition.prototype)) {
      note("On-device dictation unavailable. Use the terminal.");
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
      instance.onresult = event => {
        if (current !== generation) return;
        for (let i = event.resultIndex; i < event.results.length; i++) {
          if (event.results[i].isFinal) transcript(event.results[i][0].transcript);
        }
      };
      instance.onerror = event => { if (current === generation) note("Dictation stopped: " + event.error); };
      instance.onend = () => {
        if (current !== generation) return;
        recognition = null;
        note("Dictation ended. Review the text before sending.");
      };
      recognition = instance;
      instance.start();
      note("Listening on device. Text is not sent automatically.");
    } catch (error) { if (current === generation) { recognition = null; note("Dictation unavailable: " + error.message); } }
  }
  function stop() {
    stopRecognition();
    synthesis?.cancel();
  }
  return { toggle, speak, listen, stopRecognition, stop };
}
