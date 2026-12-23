"use strict";

// The face's room: a quiet FM bed for live conversation, built with the
// oscillator vocabulary the boot score declares. The carrier hums, a
// modulator at ratio times its frequency breathes the timbre with a gain
// of carrier_hz * index, a slow wow LFO detunes the carrier, and the bed
// fades in over the attack and out on stop. Everything is oscillator- and
// gain-based, so the browser builds the declared room exactly.
function roomTone(environment, spec = {}) {
  const context = environment.audio;
  const carrierHz = Number(spec.carrier_hz) || 116;
  const ratio = Number(spec.ratio) || 2.0;
  const index = Number(spec.index) || 0.06;
  const target = Number(spec.gain) || 0.035;
  const attackMs = Number(spec.attack_ms) || 2400;
  const releaseMs = Number(spec.release_ms) || 1400;
  const wowHz = Number((spec.wow || {}).hz) || 0.18;
  const wowCents = Number((spec.wow || {}).cents) || 7;
  let bed = null;

  function start() {
    if (bed || !context) return false;
    const carrier = context.createOscillator();
    carrier.frequency.value = carrierHz;
    const modulator = context.createOscillator();
    modulator.frequency.value = carrierHz * ratio;
    const modulatorGain = context.createGain();
    modulatorGain.gain.value = carrierHz * index;
    const wow = context.createOscillator();
    wow.frequency.value = wowHz;
    const wowGain = context.createGain();
    wowGain.gain.value = wowCents;
    const bedGain = context.createGain();
    bedGain.gain.value = 0;
    carrier.connect(bedGain);
    modulator.connect(modulatorGain);
    modulatorGain.connect(carrier.frequency);
    wow.connect(wowGain);
    wowGain.connect(carrier.detune);
    bedGain.connect(context.destination);
    const now = context.currentTime;
    bedGain.gain.setValueAtTime(0, now);
    bedGain.gain.linearRampToValueAtTime(target, now + attackMs / 1000);
    carrier.start(now);
    modulator.start(now);
    wow.start(now);
    bed = { carrier, modulator, wow, bedGain };
    return true;
  }

  function stop() {
    if (!bed) return false;
    const nodes = bed;
    bed = null;
    const now = context.currentTime;
    const fade = releaseMs / 1000;
    nodes.bedGain.gain.cancelScheduledValues(now);
    nodes.bedGain.gain.setValueAtTime(nodes.bedGain.gain.value, now);
    nodes.bedGain.gain.linearRampToValueAtTime(0, now + fade);
    const end = now + fade + 0.05;
    nodes.carrier.stop(end);
    nodes.modulator.stop(end);
    nodes.wow.stop(end);
    return true;
  }

  function active() { return !!bed; }
  return { start, stop, active };
}
