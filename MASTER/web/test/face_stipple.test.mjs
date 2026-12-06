import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runInNewContext } from "node:vm";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const publicDir = join(root, "public");
const manifest = readFileSync(join(root, "config", "face_assets.yml"), "utf8");
const system = readFileSync(join(publicDir, "face_stipple_system.js"), "utf8");
const playground = readFileSync(join(publicDir, "face_playground.js"), "utf8");
const css = readFileSync(join(publicDir, "face.css"), "utf8");
const faceMotionSource = readFileSync(join(root, "styles", "face", "40_accessibility_motion.css"), "utf8");
const faceStateSource = readFileSync(join(publicDir, "face_state.js"), "utf8");
const primaryFaceFrame = readFileSync(join(publicDir, "face.part3.txt"), "utf8");
const faceSource = readFileSync(join(publicDir, "face.part2.txt"), "utf8");
const faceWorld = readFileSync(join(publicDir, "face_world.js"), "utf8");
const sparseField = readFileSync(join(publicDir, "face_sparse_field.js"), "utf8");
const microInteractions = readFileSync(join(publicDir, "face_micro_interactions.js"), "utf8");
const faceParticles = readFileSync(join(publicDir, "face_particles.js"), "utf8");
const phosphorTrail = readFileSync(join(publicDir, "face_phosphor_trail.js"), "utf8");
const tokens = readFileSync(join(root, "..", "..", "MASTER", "data", "tokens.yml"), "utf8");

test("face primer press stays still when reduced motion is requested", () => {
  assert.match(faceMotionSource, /#primer:active \.primer-title\s*\{\s*transform: none;/);
  assert.match(css, /#primer:active \.primer-title\s*\{\s*transform: none;/);
});

test("shared face budgets classify coarse pointers and declared reduced motion", () => {
  assert.match(faceStateSource, /mediaMatches\("\(pointer: coarse\)"\)/);
  assert.match(faceStateSource, /function reducedMotionEnabled\(snapshotValue = state\)/);
  assert.match(faceStateSource, /reducedMotion: reducedMotionEnabled/);
  assert.match(faceStateSource, /const mediaQueryCache = new Map\(\)/);
  assert.match(faceStateSource, /window\.MASTER_FACE\?\.State\?\.reducedMotion/);
  assert.match(faceStateSource, /dataset\?\.reducedMotion === "1"/);
  assert.match(sparseField, /function reducedMotionEnabled\(state = \{\}\)/);
  assert.match(sparseField, /MASTER_FACE_STATE\?\.reducedMotion/);
  assert.match(sparseField, /window\.MASTER_FACE\?\.State\?\.reducedMotion/);
  assert.match(sparseField, /window\.matchMedia\?\.\("\(pointer: coarse\)"\)/);
  assert.match(sparseField, /const reduced = reducedMotionEnabled\(state\)/);
});

test("particle introduction converges into the face on the shared render clock", () => {
  assert.match(tokens, /intro_duration_ms: 5200/);
  assert.match(system, /const introScatter = new Float32Array\(samples\.length \* 3\)/);
  assert.match(system, /introScatter\[j\] = \(rand\(index, 41\) - 0\.5\) \* 2\.8/);
  assert.match(system, /geometry\.setAttribute\("aIntroScatter", new THREE\.BufferAttribute\(introScatter, 3\)\)/);
  assert.match(system, /uniform float uIntroProgress;/);
  assert.match(system, /float localProgress = smoothstep\(aThreshold \* 0\.62,/);
  assert.match(system, /vec3 p = mix\(aIntroScatter, position, localProgress\)/);
  assert.match(system, /system\.material\.uniforms\.uIntroProgress\.value = introProgress/);
  assert.match(system, /const reducedMotion = reducedMotionEnabled\(state\)/);
  assert.match(system, /const durationMs = clamp\(window\.MASTER_FACE_CONTRACT\?\.stipple\?\.intro_duration_ms, 5200, 400, 8000\)/);
  assert.match(system, /const rawProgress = reducedMotion \? 1 :/);
  assert.doesNotMatch(system, /requestAnimationFrame/);
});
test("live stipple keeps one deterministic solid carrier near the left eye", () => {
  assert.match(system, /function selectSoloMark\(input\)/);
  assert.match(system, /const samples = selectSoloMark\(Array\.from\(input \|\| \[\]\)\.slice\(0, MAX_POINTS\)\)/);
  assert.match(system, /geometry\.setAttribute\("aSolo", new THREE\.BufferAttribute\(soloMarks, 1\)\)/);
  assert.match(system, /attribute float aSolo;/);
  assert.match(system, /vSolo = aSolo;/);
  assert.equal((system.match(/varying float vSolo;/g) || []).length, 2);
  assert.match(system, /gl_PointSize = 3\.0;/);
  assert.match(system, /if \(vSolo < 0\.5 && vThreshold > uDensity\) discard;/);
  assert.match(system, /gl_FragColor = vec4\(vec3\(0\.9333333\), 1\.0\)/);
  assert.match(system, /vAlpha = 1\.0/);

  const window = {
    location: { search: "" },
    MASTER_FACE_CONTRACT: {},
    addEventListener() {}
  };
  const document = { documentElement: { dataset: {} }, body: { classList: { contains: () => false } }, hidden: false };
  runInNewContext(system, {
    window, document, URLSearchParams,
    performance: { now: () => 0 },
    navigator: { hardwareConcurrency: 8 }
  });
  const input = [
    { id: "left-eye", x: -0.30, y: 0.17, z: 0.2, zone: 1 },
    { id: "right-eye", x: 0.31, y: 0.17, z: 0.2, zone: 1 },
    { id: "left-brow", x: -0.30, y: 0.42, z: 0.16, zone: 2 },
    { id: "left-chin", x: -0.38, y: -0.55, z: 0.1, zone: 5 }
  ];
  const select = window.MASTER_FACE_STIPPLE.selectSoloMark;
  const first = select(input);
  const second = select(input);
  assert.equal(first.filter((sample) => sample.solo).length, 1);
  assert.equal(first.find((sample) => sample.solo).id, "left-eye");
  assert.equal(second.find((sample) => sample.solo).id, "left-eye");

  const stipple = window.MASTER_FACE_STIPPLE;
  // Spacing opened to 1.15 and density scaled to 0.45 on 11-25 (662bb6351).
  assert.equal(stipple.particleSpacingScale(), 1.15);
  const voids = stipple.voidConfiguration();
  assert.equal(voids.eyeApertureScale, 1.14);
  assert.equal(voids.faultline.states.join(","), "error");
  assert.equal(voids.faultline.strength, 0.82);
  assert.equal(stipple.faultlineStrengthForState("error"), 0.82);
  assert.equal(stipple.faultlineStrengthForState("ready"), 0, "ready removes the temporary fracture");
  assert.equal(stipple.faultlineStrengthForState("idle"), 0, "stillness does not carry a decorative crack");

  const samples = stipple.defaultSamples(512);
  assert.equal(samples.length, 512, "opening the voids does not discard carriers");
  const eyeRadii = samples.filter((sample) => sample.zone === 1).map((sample) => {
    const centre = Math.abs(sample.x + 0.31) < Math.abs(sample.x - 0.31) ? -0.31 : 0.31;
    return Math.hypot(sample.x - centre, (sample.y - 0.17) / 0.56);
  });
  assert.ok(eyeRadii.length > 0);
  assert.ok(Math.min(...eyeRadii) >= 0.18 * 1.14 - 1e-9, "orbital carriers keep a wider central void");
  assert.equal(JSON.stringify(samples), JSON.stringify(stipple.defaultSamples(512)), "the new geometry remains deterministic");
});

test("fingerprint ornament is disabled while radial signal waves remain bounded", () => {
  assert.match(tokens, /fingerprint:\s*\n\s+enabled: false\s*\n\s+spacing: 22\.0\s*\n\s+strength: 0\.48/);
  assert.match(tokens, /intro_wave_strength: 0\.28/);
  assert.match(tokens, /desktop_points: 10800\s*\n\s+mobile_points: 3200/);
  assert.match(system, /function fingerprintConfiguration\(\)/);
  assert.match(system, /uniform float uFingerprintStrength;/);
  assert.match(system, /float waveRadius = uIntroProgress \* 2\.0/);
  assert.match(system, /float waveFront = exp\(-abs\(scatterRadius - waveRadius\) \* 7\.0\)/);
  assert.match(system, /float ridgeCoordinate = ridgeRadius \+/);
  assert.match(system, /float ridgePattern = 0\.5 \+ 0\.5 \* cos\(/);
  assert.match(system, /floor\(gl_PointCoord \* 3\.0\)/);
  assert.match(system, /gl_PointSize = 3\.0;/);
  assert.doesNotMatch(system, /requestAnimationFrame/);
});

test("Hollow Gaze and Faultline are semantic, bounded voids in the fixed-size field", () => {
  assert.match(tokens, /particle_spacing_scale:\s*1\.15/);
  assert.match(tokens, /voids:\s*\n\s+eye_aperture_scale:\s*1\.14/);
  assert.match(tokens, /mouth_width:\s*0\.225/);
  assert.match(tokens, /mouth_height:\s*0\.072/);
  assert.match(tokens, /faultline:\s*\n\s+enabled: true\s+states: \[error\]/);
  assert.match(system, /function voidConfiguration\(\)/);
  assert.match(system, /uFaultlineHalfWidth: \{ value: voidConfiguration\(\)\.faultline\.halfWidth \}/);
  assert.match(system, /vFaultline = \(1\.0 - smoothstep\(uFaultlineHalfWidth/);
  assert.match(system, /if \(vSolo < 0\.5 && fault > 0\.62\) discard;/);
  assert.match(system, /faultlineStrengthForState\(mode, voids\.faultline\)/);
  assert.match(system, /gl_PointSize = 3\.0;/);
  assert.match(tokens, /density_scale:\s*0\.45/);
});

test("aliased face contours use bounded tokenised position quantisation without enlarging points", () => {
  assert.match(tokens, /aliasing:\s*\n\s+enabled: true\s*\n\s+grid: 0\.012\s*\n\s+strength: 0\.30/);
  assert.match(system, /function aliasingConfiguration\(\)/);
  assert.match(system, /uAliasGrid: \{ value: aliasing\.grid \}/);
  assert.match(system, /uniform float uAliasGrid;/);
  assert.match(system, /floor\(p\.xy \/ uAliasGrid \+ 0\.5\) \* uAliasGrid/);
  assert.match(system, /p\.xy = mix\(p\.xy, stepped, uAliasStrength\)/);
  assert.match(system, /gl_PointSize = 3\.0;/);
});

test("MASTER randomly morphs among the four original abstract face expressions", () => {
  assert.match(tokens, /expressions:\s*\n\s+enabled: true\s*\n\s+order: \[waterform, architect, forest_geometry, monument\]/);
  assert.match(tokens, /min_interval_ms: 9000/);
  assert.match(tokens, /max_interval_ms: 16000/);
  assert.match(system, /function expressionConfiguration\(\)/);
  assert.match(system, /function updateExpressions\(system, time, reducedMotion\)/);
  assert.match(system, /nextExpression\(cycle\.from, config\.order\.length\)/);
  assert.match(system, /uExpressionFrom: \{ value: 0 \}/);
  assert.match(system, /uExpressionTo: \{ value: 0 \}/);
  assert.match(system, /uExpressionBlend: \{ value: 1 \}/);
  assert.match(system, /vec3 expressionPoint\(vec3 point, float expression\)/);
  assert.match(system, /C \/ Waterform/);
  assert.match(system, /A \/ Architect/);
  assert.match(system, /E \/ Forest Geometry/);
  assert.match(system, /F \/ Monument/);
  const architectStep = /float steppedY = floor\(point\.y \* 34\.0 \+ 0\.5\) \/ 34\.0;\s*point\.y = mix\(point\.y, steppedY, 0\.82\);/;
  assert.match(system, architectStep);
  assert.match(faceSource, architectStep);
  const expressionBody = (source, name) => {
    const declaration = source.indexOf("vec3 " + name + "(");
    assert.notEqual(declaration, -1, name + " declaration is required");
    const opening = source.indexOf("{", declaration);
    assert.notEqual(opening, -1, name + " opening brace is required");
    let depth = 0;
    for (let index = opening; index < source.length; index += 1) {
      if (source[index] === "{") depth += 1;
      if (source[index] === "}") {
        depth -= 1;
        if (depth === 0) return source.slice(opening + 1, index);
      }
    }
    assert.fail(name + " body is not closed");
  };
  const normalizeExpression = (body) => body.replace(/\/\/[^\n]*/g, "").replace(/\s+/g, "");
  assert.equal(
    normalizeExpression(expressionBody(system, "expressionPoint")),
    normalizeExpression(expressionBody(faceSource, "masterExpressionPoint"))
  );
  assert.match(system, /updateExpressions\(system, time, reducedMotion\)/);
  assert.match(system, /expression: \{/);
  assert.match(system, /const rotationPaused = reducedMotion \|\| subjectSuppressed/);
  assert.match(faceWorld, /document\.documentElement\.dataset\.faceSubject = form/);
  assert.match(faceSource, /uniform float uExpressionFrom;/);
  assert.match(faceSource, /vec3 masterExpressionPoint\(vec3 point, float expression\)/);
  assert.match(faceSource, /masterExpressionPoint\(p, uExpressionTo\)/);
  assert.match(faceSource, /uExpressionFrom:\{value:0\}/);
});

test("face expression cycle preserves its exact blend across reduced motion and subject suppression", () => {
  const listeners = new Map();
  const window = {
    location: { search: "" },
    MASTER_FACE_CONTRACT: {
      stipple: {
        density_scale: 0.45,
        expressions: {
          enabled: true,
          order: ["waterform", "architect", "forest_geometry", "monument"],
          min_interval_ms: 9000,
          max_interval_ms: 9000,
          transition_ms: 1800,
          strength: 0.78
        }
      }
    },
    addEventListener(name, callback) {
      if (!listeners.has(name)) listeners.set(name, []);
      listeners.get(name).push(callback);
    }
  };
  const document = {
    body: { classList: { contains: () => false } },
    documentElement: { dataset: { faceSubject: "face" } },
    hidden: false
  };
  const deterministicMath = Object.create(Math);
  deterministicMath.random = () => 0.25;
  runInNewContext(system, {
    window, document, Math: deterministicMath, URLSearchParams,
    performance: { now: () => 0 }, navigator: { hardwareConcurrency: 8 }
  });

  const uniform = () => ({ value: 0 });
  const faceSystem = {
    material: {
      uniforms: {
        uExpressionFrom: uniform(),
        uExpressionTo: uniform(),
        uExpressionBlend: uniform(),
        uExpressionStrength: uniform()
      }
    }
  };
  const update = window.MASTER_FACE_STIPPLE.updateExpressions;
  assert.equal(typeof update, "function");

  update(faceSystem, 0, false);
  const first = faceSystem.expressionCycle.to;
  update(faceSystem, 9.1, false);
  assert.notEqual(faceSystem.expressionCycle.from, faceSystem.expressionCycle.to);
  assert.equal(faceSystem.expressionCycle.from, first);
  update(faceSystem, 9.7, false);
  const blendBeforePause = faceSystem.material.uniforms.uExpressionBlend.value;
  assert.ok(blendBeforePause > 0 && blendBeforePause < 1);

  update(faceSystem, 11, true);
  const pausedBlend = faceSystem.material.uniforms.uExpressionBlend.value;
  const pausedTarget = faceSystem.expressionCycle.to;
  update(faceSystem, 50, true);
  assert.equal(faceSystem.material.uniforms.uExpressionBlend.value, pausedBlend);
  assert.equal(faceSystem.expressionCycle.to, pausedTarget);

  update(faceSystem, 51, false);
  assert.equal(faceSystem.material.uniforms.uExpressionBlend.value, pausedBlend);
  update(faceSystem, 51.3, false);
  assert.ok(faceSystem.material.uniforms.uExpressionBlend.value > pausedBlend);

  document.documentElement.dataset.faceSubject = "profile";
  update(faceSystem, 51.4, false);
  assert.equal(faceSystem.material.uniforms.uExpressionStrength.value, 0);
  const subjectPausedBlend = faceSystem.material.uniforms.uExpressionBlend.value;
  update(faceSystem, 60, false);
  assert.equal(faceSystem.material.uniforms.uExpressionBlend.value, subjectPausedBlend);

  document.documentElement.dataset.faceSubject = "face";
  update(faceSystem, 62.3, false);
  assert.equal(faceSystem.material.uniforms.uExpressionStrength.value, 0.78);
  // The pair the pause interrupted is still the pair in flight — rotation
  // cadence shifted by exactly the pause, so nothing rotates behind the
  // operator's back. But a suppression hides the expression behind
  // strength 0, so the interrupted transition itself kept running on the
  // wall clock: the face returns to the arrived expression, not a stale
  // half-blend. (A reduced-motion hold is visible, so that resume replays
  // the frozen frame exactly instead — see the t=51 assertion above.)
  assert.equal(faceSystem.expressionCycle.to, pausedTarget);
  assert.ok(faceSystem.material.uniforms.uExpressionBlend.value > subjectPausedBlend);
});

// The stipple is uniform opaque monochrome ink: no luminance breath modulates
// it, and its only motion is the spatial scale reduced motion zeroes.
test("stipple ink is uniform and unbreathing; spatial motion freezes for reduced motion", () => {
  assert.doesNotMatch(system, /uBreathScale|float breath/);
  assert.match(system, /u\.uMotionScale\.value = motion;/);
  assert.match(system, /gl_PointSize = 3\.0;/);
});

test("radio audio telemetry drives a bounded inward face warp and respects stillness", () => {
  assert.match(system, /window\.addEventListener\("audio:update", \(event\) => \{/);
  assert.match(system, /audioEnergy = Math\.max\(bass \* 0\.58 \+ onset \* 0\.30 \+ rms \* 0\.12, audioEnergy \* 0\.72\)/);
  assert.match(system, /uAudioWarp: \{ value: 0 \}/);
  assert.match(system, /uniform float uAudioWarp;/);
  assert.match(system, /float audioInward = clamp\(uAudioWarp \* 0\.035 \* uMotionScale, 0\.0, 0\.035\)/);
  assert.match(system, /const audioFreshness = clamp\(1 - \(performance\.now\(\) - audioUpdatedAt\) \/ 180, 0, 0, 1\)/);
  assert.match(system, /u\.uAudioWarp\.value = reducedMotionEnabled\(state\) \|\| stillMode \? 0 : audioEnergy \* audioFreshness;/);
  assert.match(system, /audioWarp: value\("uAudioWarp"\)/);
});

test("the primary face settles to neutral idle and wakes on pointer activity", () => {
  assert.match(primaryFaceFrame, /const motionFrozen = reducedMotion \|\| idleStill/);
  assert.match(primaryFaceFrame, /stillAfterActivityMs \?\? 700/);
  assert.match(primaryFaceFrame, /State\.lastTouch = performance\.now\(\)/);
  assert.match(primaryFaceFrame, /else if \(idleStill\) \{\s+head\.rotation\.set\(0, 0, -0\.021\)/);
  assert.match(primaryFaceFrame, /head\.scale\.setScalar\(1\)/);
  assert.match(primaryFaceFrame, /if \(reducedMotion\) \{\s+nodImpulse = 0/);
  assert.match(primaryFaceFrame, /if \(motionFrozen\) \{\s*State\.pulse = 0; State\.flash = 0; \}/);
});

test("stipple discovery accepts Group containers with point children", () => {
  assert.match(system, /function hasFacePoints\(node\)/);
  assert.match(system, /scene\.children\.some\(hasFacePoints\)/);
  assert.match(system, /scene\.children\.find\(hasFacePoints\)/);
});

test("particle emissions share the canonical reduced-motion policy", () => {
  let reduced = true;
  let spawns = 0;
  const listeners = new Map();
  const window = {
    MASTER_FACE_STATE: { reducedMotion: () => reduced },
    ParticleKernel: { spawn: () => { spawns += 1; } },
    addEventListener: (name, callback) => listeners.set(name, callback)
  };
  const performance = { now: () => 1000 };
  const document = { documentElement: { dataset: { reducedMotion: "0" } } };
  runInNewContext(faceParticles, { window, document, performance, matchMedia: () => ({ matches: false }) });
  listeners.get("audio:update")({ detail: { onset: 0.9, mid: 0.5, bass: 0.5, high: 0.3, rms: 0.2 } });
  const state = { reducedMotion: false, confidence: 0.9, pressureFields: {}, emotionalGhosts: [] };
  const pool = {};
  window.MASTER_FACE_PARTICLES.reactAudio(state, pool);
  window.MASTER_FACE_PARTICLES.spawnEmotionalGhost(state, pool, "thinking");
  assert.equal(spawns, 0);
  reduced = false;
  window.MASTER_FACE_PARTICLES.reactAudio(state, pool);
  window.MASTER_FACE_PARTICLES.spawnEmotionalGhost(state, pool, "thinking");
  assert.ok(spawns > 0);
});

test("phosphor afterimage capture stops when canonical reduced motion is active", () => {
  let reduced = true;
  let draws = 0;
  let creations = 0;
  const context = {
    globalCompositeOperation: "source-over", globalAlpha: 1, fillStyle: "",
    drawImage() { draws += 1; }, fillRect() {},
  };
  const body = { dataset: { runtimeProfile: "calm" }, appendChild() {} };
  const document = {
    body, documentElement: { dataset: { aesthetic: "", reducedMotion: "0" } },
    createElement() { creations += 1; return { id: "", style: {}, width: 0, height: 0, getContext: () => context }; }
  };
  const window = {
    MASTER_FACE_STATE: { snapshot: () => ({}), reducedMotion: () => reduced },
    addEventListener() {}
  };
  runInNewContext(phosphorTrail, { window, document, matchMedia: () => ({ matches: false }) });
  window.MASTER_PHOSPHOR_TRAIL.capture({ width: 32, height: 32 });
  assert.equal(draws, 0);
  assert.equal(creations, 0);
  assert.equal(window.MASTER_PHOSPHOR_TRAIL.reducedMotion(), true);
  reduced = false;
  window.MASTER_PHOSPHOR_TRAIL.capture({ width: 32, height: 32 });
  assert.equal(draws, 1);
  assert.equal(creations, 1);
});

test("micro-interactions remove continuous motion and crown spawns under reduced motion", () => {
  assert.match(microInteractions, /function reducedMotionActive\(state = st\(\)\)/);
  assert.match(microInteractions, /if \(reducedMotionActive\(\)\) return/);
  assert.doesNotMatch(microInteractions, /phase \+= 0\.08/);
  assert.match(microInteractions, /ecology\?\.agents \|\| reducedMotionActive\(\)/);
  assert.match(microInteractions, /cv\.addEventListener\("pointermove", \(e\) => \{\s*if \(reducedMotionActive\(\)\) return;/);
  let spawns = 0;
  let reduced = true;
  const pool = { count: 1, alive: new Uint8Array([1]), cells: new Float32Array(16) };
  const window = {
    MASTER_FACE_STATE: { reducedMotion: () => reduced },
    MASTER_FACE: { State: { reducedMotion: false }, eyePool: pool, mouthPool: pool },
    ParticleKernel: { spawn: () => { spawns += 1; }, FIELDS_PER_CELL: 16, FIELD: { attention: 0, pressure: 1 } },
    addEventListener() {}, dispatchEvent() {}
  };
  const document = { getElementById: () => null, documentElement: { dataset: { reducedMotion: "1" } } };
  runInNewContext(microInteractions, {
    window, document, matchMedia: () => ({ matches: false }),
    setInterval() { return 1; },
    CustomEvent: class CustomEvent { constructor(type, options = {}) { this.type = type; this.detail = options.detail; } }
  });
  window.MASTER_FACE_MICRO.spawnCrown(3);
  assert.equal(spawns, 0);
  reduced = false;
  window.MASTER_FACE_MICRO.spawnCrown(3);
  assert.equal(spawns, 3);
});

test("micro and nano expressions reuse blendshapes and respect reduced motion", () => {
  const listeners = new Map();
  const expressions = [];
  const state = { mode: "thinking", valence: 0.2, arousal: 0.3, eyeMaskBiasX: 0, eyeMaskBiasY: 0 };
  let reduced = false;
  const pool = { count: 0, alive: new Uint8Array(0), cells: new Float32Array(0) };
  const window = {
    MASTER_FACE_STATE: { reducedMotion: () => reduced },
    MASTER_FACE: { State: state, eyePool: pool, mouthPool: pool },
    MASTER_FACE_BLEND: { applyExpression: (value) => expressions.push(value), applyMouthDrive() {} },
    ParticleKernel: { FIELDS_PER_CELL: 16, FIELD: { attention: 0, pressure: 1 }, spawn() {} },
    MASTEREcology: { agents: [] },
    addEventListener(name, callback) {
      if (!listeners.has(name)) listeners.set(name, []);
      listeners.get(name).push(callback);
    },
    dispatchEvent() {}
  };
  const document = { getElementById: () => null, documentElement: { dataset: { reducedMotion: "0", masterMode: "thinking" }, style: { getPropertyValue: () => "0.86" } } };
  runInNewContext(microInteractions, {
    window, document, matchMedia: () => ({ matches: false }), innerWidth: 1000, innerHeight: 800,
    setInterval() { return 1; },
    CustomEvent: class CustomEvent { constructor(type, options = {}) { this.type = type; this.detail = options.detail; } }
  });
  for (const listener of listeners.get("master:visual") || []) listener({ detail: { mode: "thinking" } });
  assert.ok(expressions.length > 0);
  assert.ok(Math.abs(state.eyeMaskBiasX) <= 0.035);
  assert.ok(Math.abs(state.eyeMaskBiasY) <= 0.035);
  const count = expressions.length;
  reduced = true;
  for (const listener of listeners.get("master:visual") || []) listener({ detail: { mode: "speaking" } });
  assert.equal(expressions.length, count);
  assert.ok(Math.abs(state.eyeMaskBiasX) <= 0.035);
});

test("FaceWorld observes reduced motion across shader, camera and event layers", () => {
  assert.match(faceWorld, /function reducedMotionEnabled\(state = \{\}\)/);
  assert.match(faceWorld, /MASTER_FACE_STATE\?\.reducedMotion/);
  assert.match(faceWorld, /window\.MASTER_FACE\?\.State\?\.reducedMotion/);
  assert.match(faceWorld, /document\.documentElement\?\.dataset\?\.reducedMotion === "1"/);
  assert.match(faceWorld, /window\.matchMedia\?\.\("\(prefers-reduced-motion: reduce\)"\)/);
  assert.match(faceWorld, /const reducedMotion = reducedMotionEnabled\(state\)/);
  assert.match(faceWorld, /const stillMode = window\.MASTER_FACE_STATE\?\.isStillMode\?\.\(state\.mode\)/);
  assert.match(faceWorld, /shellMaterial\.uniforms\.uTime\.value = reducedMotion \|\| stillMode \? 0 : now/);
  assert.match(faceWorld, /audioPulse = reducedMotion \|\| stillMode \? 0 : Math\.max/);
  assert.match(faceWorld, /\(reducedMotion \? 0 : audioEnergy\) \* 0\.12/);
  assert.match(faceWorld, /function updateActivityNodes\(now, state, reducedMotion = false\)/);
  assert.match(faceWorld, /reducedMotion \|\| stillMode \? 0 : now \* orbitSpeed/);
  assert.match(faceWorld, /!reducedMotion && !stillMode && active/);
  assert.match(faceWorld, /terminalFade = !reducedMotion && record\.terminalAt/);
  assert.match(faceWorld, /if \(reducedMotion \|\| stillMode\) \{/);
  assert.match(faceWorld, /updatePulses\(now, reducedMotion\)/);
  assert.match(faceWorld, /const rotationEase = reducedMotion \? 1 : 0\.035/);
  assert.match(faceWorld, /const cameraEase = reducedMotion \? 1 : 0\.035/);
});

function loadFaceStateBudget({ coarsePointer = false, narrowViewport = false, cores = 8, reducedMotion = false, faceMotion = false, prefersReducedMotion = false, hidden = false } = {}) {
  const window = {
    MASTER_FACE_CONTRACT: {
      state: {
        modes: ["idle", "listening", "thinking", "working", "speaking", "warning", "error", "sleeping", "ready"],
        still_modes: ["idle"], still_after_activity_ms: 700,
        default_mode: "idle", default_topology: "face", entropy: 0.18, confidence: 0.86,
        attention: 1, arousal: 0.22, valence: 0.18, focus: 0.86, activity: 0.14, risk: 0
      },
      spatial: { budget: {
        point_allocation: { stipple_fraction: 0.75, world_fraction: 0.25 },
        desktop_points: 10800, mobile_points: 3200, desktop_particles: 200, mobile_particles: 120,
        reduced_motion_particles: 64, max_device_pixel_ratio: 2, active_fps: 24, idle_fps: 12,
        hidden_fps: 0, reduced_motion_fps: 8, battery_fps: 12, pulse_limit: 24, hud_labels: 5
      } }
    },
    MASTER_FACE: { State: { reducedMotion: faceMotion } },
    addEventListener() {},
  };
  const document = {
    documentElement: { dataset: { reducedMotion: reducedMotion ? "1" : "0", runtimeProfile: "" }, style: { setProperty() {} } },
    body: { dataset: {} }, hidden, addEventListener() {}, getElementById() { return null; }
  };
  const matchMedia = (query) => ({ matches:
    query === "(pointer: coarse)" ? coarsePointer :
    query === "(max-width: 767px)" ? narrowViewport :
    query === "(prefers-reduced-motion: reduce)" ? prefersReducedMotion : false
  });
  runInNewContext(faceStateSource, {
    window, document, matchMedia, navigator: { hardwareConcurrency: cores }, devicePixelRatio: 2,
    performance: { now: () => 100 },
    CustomEvent: class CustomEvent { constructor(type, options = {}) { this.type = type; this.detail = options.detail; } }
  });
  return window.MASTER_FACE_STATE;
}

test("shared render budget gives coarse-pointer devices the mobile ceiling", () => {
  const bridge = loadFaceStateBudget();
  assert.deepEqual(Array.from(bridge.STILL_MODES), ["idle"]);
  assert.equal(bridge.stillAfterActivityMs, 700);
  assert.equal(bridge.isStillMode("idle"), true);
  assert.equal(bridge.isStillMode("thinking"), false);
  const coarse = loadFaceStateBudget({ coarsePointer: true, narrowViewport: false, cores: 8 }).renderBudget();
  assert.equal(coarse.points, 3200);
  assert.equal(coarse.stipple_points, 2400);
  assert.equal(coarse.world_points, 800);
  assert.equal(coarse.stipple_points + coarse.world_points, coarse.points);
  assert.equal(coarse.constrained_device, true);
  const narrow = loadFaceStateBudget({ narrowViewport: true, cores: 8 }).renderBudget();
  assert.equal(narrow.stipple_points, 2400);
  assert.equal(narrow.world_points, 800);
  const lowCore = loadFaceStateBudget({ cores: 4 }).renderBudget();
  assert.equal(lowCore.stipple_points + lowCore.world_points, lowCore.points);
  assert.equal(loadFaceStateBudget({ coarsePointer: true, narrowViewport: false, cores: 8 }).renderBudget().particles, 120);
  assert.equal(loadFaceStateBudget({ narrowViewport: true, cores: 8 }).renderBudget().points, 3200);
  assert.equal(loadFaceStateBudget({ cores: 4 }).renderBudget().points, 3200);
  const desktop = loadFaceStateBudget({}).renderBudget();
  assert.equal(desktop.points, 10800);
  assert.equal(desktop.stipple_points, 8100);
  assert.equal(desktop.world_points, 2700);
  assert.equal(desktop.stipple_points + desktop.world_points, desktop.points);
  assert.equal(desktop.constrained_device, false);
});

test("primary rendering observes active, idle, battery and reduced-motion cadence", () => {
  const source = readFileSync(join(publicDir, "face.part3.txt"), "utf8");
  const start = source.indexOf("function faceFrameTarget(");
  const end = source.indexOf("\n}", start) + 2;
  assert.ok(start >= 0 && end > start);
  const policy = { active_fps: 24, idle_fps: 12, battery_fps: 12, reduced_motion_fps: 8 };
  for (const [quiet, reduced, profile, expected] of [
    [false, false, "calm", 24], [true, false, "calm", 12],
    [false, false, "battery", 12], [true, true, "battery", 8],
    [false, true, "calm", 8]
  ]) {
    const target = runInNewContext(source.slice(start, end) + "\nfaceFrameTarget;", {
      FACE_BUDGET: policy, faceReducedMotionActive: () => reduced,
      rootBody: { dataset: { runtimeProfile: profile } },
      window: { MASTER_VISUAL_LIMITS: { maxFps: 60 } }
    });
    assert.equal(target(quiet), expected);
  }
  assert.match(source, /!quietFace && !motionReduced && !faceLowBattery && rootBody\.dataset\.runtimeProfile !== 'battery' && fpsEma < target \* \.82/);
  assert.match(source, /quietFace = stillModeAtEntry && morphSettled/);
  assert.match(source, /rootBody\.dataset\.faceGpu = 'lost'/);
  assert.match(source, /rootBody\.dataset\.faceGpu = 'recovering'/);
  assert.match(source, /rootBody\.dataset\.faceGpu = 'ready'/);
});

test("shared render budget honors declared reduced motion and hidden-tab ceilings", () => {
  const reducedState = loadFaceStateBudget({ reducedMotion: true });
  assert.equal(reducedState.reducedMotion(), true);
  const reduced = reducedState.renderBudget();
  assert.equal(reduced.particles, 64);
  assert.equal(reduced.fps, 8);
  const liveFaceReduced = loadFaceStateBudget({ faceMotion: true }).renderBudget();
  assert.equal(liveFaceReduced.particles, 64);
  assert.equal(liveFaceReduced.fps, 8);
  const osReducedState = loadFaceStateBudget({ prefersReducedMotion: true });
  assert.equal(osReducedState.reducedMotion(), true);
  const osReduced = osReducedState.renderBudget();
  assert.equal(osReduced.particles, 64);
  assert.equal(osReduced.fps, 8);
  assert.equal(loadFaceStateBudget({ hidden: true }).renderBudget().fps, 0);
});

test("stipple assets are declared after existing face modules", () => {
  assert.match(manifest, /- master_namespace\s+- face_stipple_system\s+- face_playground/);
  assert.match(system, /window\.MASTER_FACE_STIPPLE/);
  assert.match(system, /renderWrapper = function/);
  assert.match(system, /active\.root\.add\(active\.points\)/);
});

test("sparse face particles remain visible in neutral grey while still", () => {
  assert.match(sparseField, /getPropertyValue\("--pub5-signal"\)/);
  assert.doesNotMatch(sparseField, /getPropertyValue\("--c-accent"\)/);
  assert.match(sparseField, /0\.48, 1\.0/);
  assert.match(sparseField, /opacity\[i\] = still \? targetOpacity/);
  assert.match(faceWorld, /getPropertyValue\("--pub5-signal"\)/);
  assert.doesNotMatch(faceWorld, /getPropertyValue\("--c-accent"\)/);
});

test("stipple shares face state and obeys point and motion budgets", () => {
  assert.match(system, /state\.pressureFields\?\.pct/);
  assert.match(system, /state\.pressureFields\?\.entropy/);
  assert.match(system, /state\??\.reducedMotion/);
  assert.match(system, /budget\[mobile \? "mobile_points" : "desktop_points"\]/);
  assert.match(system, /const shared = Number\(sharedBudget\.stipple_points\)/);
  assert.match(system, /max-width: 767px/);
  assert.match(system, /hardwareConcurrency/);
  assert.doesNotMatch(system, /budget\.desktop_particles/);
  assert.match(readFileSync(join(publicDir, "face_world.js"), "utf8"), /effectiveBudget\.world_points/);
  assert.match(faceStateSource, /stipple_points: stipplePoints/);
  assert.match(faceStateSource, /world_points: worldPoints/);
  assert.match(readFileSync(join(publicDir, "face_world.js"), "utf8"), /fallbackShare/);
  assert.match(sparseField, /sharedParticleBudget = Number\(sharedBudget\.particles\)/);
  assert.match(sparseField, /sharedBudget\.constrained_device/);
  assert.match(sparseField, /stillAfter = Number\(window\.MASTER_FACE_STATE\?\.stillAfterActivityMs \?\? 700\)/);
  assert.match(system, /buildFromSamples/);
  assert.match(system, /uDepthReferenceDistance: \{ value: clamp\(depth\.reference_distance/);
  assert.doesNotMatch(system, /float depthScale = clamp/);
  assert.doesNotMatch(tokens, /point_size:\s*$/m);
  // Geometry carries depth; ink and point size stay fixed.
  assert.match(system, /gl_PointSize = 3\.0;/);
  assert.match(system, /vAlpha = 1\.0/);
  assert.doesNotMatch(system, /uPointSize(?:Base|Bias|Reference|Distance|Output)/);
  assert.match(system, /vThreshold = aThreshold/);
  assert.match(system, /vThreshold > uDensity/);
  assert.match(tokens, /density_scale:\s*0\.45/);
  assert.match(tokens, /particle_spacing_scale:\s*1\.15/);
  assert.match(system, /uParticleSpacingScale: \{ value: particleSpacingScale\(\) \}/);
  assert.match(system, /p = spacingOrigin \+ \(p - spacingOrigin\) \* uParticleSpacingScale;/);
  assert.match(system, /const densityScale = clamp\(window\.MASTER_FACE_CONTRACT\?\.stipple\?\.density_scale, 0\.45, 0\.3, 1\.0\)/);
});

test("the swarm geometry, force constants, modes and glyph ramp live in face tokens", () => {
  assert.match(tokens, /^    swarm:\s*$/m);
  assert.match(tokens, /particle_budget:\s*240/);
  assert.match(tokens, /damping:\s*0\.86/);
  assert.match(tokens, /cohesion_radius:\s*0\.11/);
  assert.match(tokens, /cohesion_strength:\s*0\.045/);
  assert.match(tokens, /separation_radius:\s*0\.055/);
  assert.match(tokens, /fragment_strength:\s*0\.16/);
  assert.match(system, /const fragmentActive = force === "fragment"/);
  assert.match(system, /if \(fragmentActive && fragmentStrength > 0\)/);
  assert.match(tokens, /separation_strength:\s*0\.08/);
  assert.match(tokens, /noise_scale:\s*0\.014/);
  assert.match(tokens, /dial_modulation:\s*\n\s+activity:/);
  assert.match(system, /function dialAdjustments\(state = \{\}\)/);
  assert.match(system, /modulation\.turbulence/);
  assert.match(tokens, /residual:\s*\n\s+fraction:\s*0\.18\s*\n\s+strength:\s*0\.12/);
  assert.match(system, /const force = contract\.stipple_force\?\.\[mode\] \|\| contract\.stipple_force\?\.idle \|\| "none"/);
  assert.match(system, /homePositions\?\.length >= offset \+ 3/);
  assert.match(system, /rand\(i, 97\.3\) < residualFraction/);
  assert.match(tokens, /glyph_ramp:\s*\[".", "˙", "∘", "\*", "○", "●"\]/);
  assert.match(tokens, /left:\s*\{ pos: \[-0\.29, 0\.21, 0\.58\], radius: 0\.17, weight: 1\.40 \}/);
  assert.match(tokens, /right:\s*\{ pos: \[0\.29, 0\.21, 0\.58\], radius: 0\.17, weight: 1\.40 \}/);
  assert.match(system, /function swarmConfiguration\(\)/);
  assert.match(system, /Number\(config\.noise_scale\)/);
  assert.match(system, /Number\(config\.cohesion_strength\)/);
  assert.match(system, /Number\(config\.separation_strength\)/);
  assert.match(system, /uDepthFromRank: \{ value: swarmConfiguration\(\)\.size_from_depth === true \? 1\.0 : 0\.0 \}/);
  assert.match(system, /uDepthSteps: \{ value: Math\.max\(2, Array\.isArray\(swarmConfiguration\(\)\.glyph_ramp\)/);
  assert.doesNotMatch(system, /const SWARM_(?:DAMPING|RAMP|TARGET_FIELD)/);
});

test("stipple moods come from the face contract, not a second table", () => {
  assert.match(system, /MASTER_FACE_CONTRACT\?\.stipple\?\.profiles/);
  assert.doesNotMatch(system, /speaking:\s*\{ density/);
  assert.match(tokens, /depth_response:\s*\n\s+reference_distance: 5\.0/);
  assert.match(tokens, /point_allocation: \{ stipple_fraction: 0\.75, world_fraction: 0\.25 \}/);
  assert.match(tokens, /reference_distance: 5\.0/);
  assert.match(tokens, /scale_min: 0\.75/);
  assert.match(tokens, /scale_max: 1\.25/);
  const modes = tokens.match(/modes: \[([^\]]+)\]/)[1].split(",").map((name) => name.trim());
  for (const mode of modes) assert.match(tokens, new RegExp(`^        ${mode}:\\s+\\{ density:`, "m"));
});

test("playground is opt-in and exposes all canonical semantic states", () => {
  assert.match(playground, /get\("playground"\) !== "1"/);
  assert.match(playground, /MASTER_FACE_CONTRACT\?\.state\?\.modes/);
  assert.match(playground, /MASTER_FACE_STATE/);
  assert.match(playground, /bridge\.setMode\(value, \{ source: "face-playground" \}\)/);
  for (const mode of ["idle", "listening", "thinking", "working", "speaking", "warning", "error", "sleeping", "ready"]) assert.match(playground, new RegExp(mode));
  assert.match(playground, /FacePlayground/);
  assert.match(playground, /stipple_force\?\.\[name\]/);
  assert.match(playground, /Refresh diagnostics/);
  assert.match(playground, /MASTER_FACE_STIPPLE\?\.snapshot/);
  assert.match(css, /\.master-face-stipple-playground/);
  assert.match(css, /\.master-stipple-diagnostics/);
});

test("playground routes all canonical states through FaceState", () => {
  let applied = null;
  const modes = ["idle", "listening", "thinking", "working", "speaking", "warning", "error", "sleeping", "ready"];
  const window = {
    MASTER_FACE_CONTRACT: { state: { modes } },
    MASTER_FACE_STATE: { setMode: (mode, detail) => { applied = { mode, detail }; } },
    addEventListener() {},
    dispatchEvent() {}
  };
  const location = { search: "" };
  runInNewContext(playground, {
    window, location, URLSearchParams,
    CustomEvent: class CustomEvent { constructor(type, options = {}) { this.type = type; this.detail = options.detail; } }
  });
  assert.equal(window.FacePlayground.states.length, 9);
  assert.equal(window.FacePlayground.setState("sleeping"), true);
  assert.equal(applied.mode, "sleeping");
  assert.equal(applied.detail.source, "face-playground");
  assert.equal(window.FacePlayground.setState("not-a-state"), false);
});
test("stipple module boots and builds from the canonical idle profile", () => {
  let coarsePointer = false;
  let narrowViewport = false;
  let hardwareCores = 8;
  let prefersReducedMotion = false;
  let faceState = {};
  const window = {
    location: { search: "" },
    MASTER_FACE_CONTRACT: {
      state: { activity: 0.14, arousal: 0.22, focus: 0.86, confidence: 0.86, risk: 0, still_modes: ["idle"] },
      spatial: { budget: {
        desktop_points: 10800, mobile_points: 3200, desktop_particles: 200, mobile_particles: 120,
        reduced_motion_particles: 64, point_allocation: { stipple_fraction: 0.75, world_fraction: 0.25 }
      } },
      stipple_force: { idle: "residual", warning: "residual", error: "fragment", ready: "settle" },
      swarm: {
        enabled: true, particle_budget: 240, damping: 0.86, size_from_depth: true, cohesion_radius: 0.11, cohesion_strength: 0.045,
        residual: { fraction: 1, strength: 0.12 },
        separation_radius: 0.055, separation_strength: 0.08, noise_scale: 0.014, fragment_strength: 0.16,
        glyph_ramp: [".", "˙", "∘", "*", "○", "●"],
        target_field: {
          head: { center: [0, 0.05, 0], scale: [1.18, 1.02, 0.82], weight: 1 },
          eyes: {
            left: { pos: [-0.29, 0.21, 0.58], radius: 0.17, weight: 1.4 },
            right: { pos: [0.29, 0.21, 0.58], radius: 0.17, weight: 1.4 }
          },
          mouth: { pos: [0, -0.31, 0.5], radius: 0.34, weight: 1.12 }, softness: 0.72
        },
        mode_multipliers: {
          idle: { eyes: 1, core: 1, noise: 0.14 },
          attentive: { eyes: 1.35, core: 1.05, noise: 0.07 },
          thinking: { eyes: 1.15, core: 1.3, noise: 0.22 }
        }
      },
      stipple: {
        expressions: {
          enabled: true,
          order: ["waterform", "architect", "forest_geometry", "monument"],
          min_interval_ms: 9000, max_interval_ms: 16000,
          transition_ms: 1800, strength: 0.78
        },
        depth_response: { reference_distance: 5.0, scale_min: 0.75, scale_max: 1.25 },
        dial_modulation: {
          activity: { density: 0.05, ripple: 0.08, turbulence: 0.12, luminosity: 0.03, attract: 0.04 },
          arousal: { ripple: 0.10, turbulence: 0.06, luminosity: 0.04 },
          focus: { density: 0.02, attract: 0.12 },
          confidence: { density: 0.02, luminosity: 0.04 },
          risk: { ripple: 0.08, turbulence: 0.16, attract: -0.08 }
        },
        profiles: {
          idle: { density: 0.44, ripple: 0.03, turbulence: 0.04, luminosity: 0.76, attract: 0.14 },
          thinking: { density: 0.72, ripple: 0.16, turbulence: 0.28, luminosity: 0.91, attract: 0.74 }
        }
      }
    },
    navigator: { get hardwareConcurrency() { return hardwareCores; } },
    MASTER_FACE: {
      faceMat: { uniforms: {
        uExpressionFrom: { value: 0 }, uExpressionTo: { value: 0 },
        uExpressionBlend: { value: 1 }, uExpressionStrength: { value: 0 }
      } }
    },
    MASTER_FACE_STATE: {
      snapshot: () => faceState,
      isStillMode: (mode) => ["idle"].includes(String(mode).toLowerCase()),
      stillAfterActivityMs: 700,
      renderBudget: () => {
        const points = (coarsePointer || narrowViewport || hardwareCores <= 4) ? 420 : 1200;
        const stipple_points = Math.floor(points * 0.75);
        return { points, stipple_points, world_points: points - stipple_points };
      }
    },
    matchMedia: (query) => ({
      matches: (query === "(pointer: coarse)" && coarsePointer) ||
        (query === "(max-width: 767px)" && narrowViewport) ||
        (query === "(prefers-reduced-motion: reduce)" && prefersReducedMotion)
    }),
    addEventListener() {},
    dispatchEvent() {}
  };
  const document = {
    body: { classList: { contains: () => false } },
    documentElement: { dataset: {} },
    hidden: false,
    addEventListener() {},
    removeEventListener() {}
  };
  const faceMath = Object.create(Math);
  faceMath.random = () => 0;
  runInNewContext(system, {
    window,
    document,
    URLSearchParams,
    Math: faceMath,
    Number,
    Object,
    Array,
    String,
    CustomEvent: class CustomEvent { constructor(type, options = {}) { this.type = type; this.detail = options.detail; } },
    matchMedia: window.matchMedia,
    getComputedStyle: () => ({ getPropertyValue: () => "" }),
    performance: { now: () => 0 }
  });

  assert.equal(typeof window.MASTER_FACE_STIPPLE?.buildFromSamples, "function");
  assert.equal(typeof window.MASTER_FACE_STIPPLE?.snapshot, "function");
  assert.equal(typeof window.MASTER_FACE_STIPPLE?.uninstall, "function");
  assert.equal(window.MASTER_FACE_STIPPLE.profiles.idle.density, 0.44);
  assert.equal(window.MASTER_FACE_STIPPLE.snapshot().pointCeiling, 240);
  assert.equal(window.MASTER_FACE_STIPPLE.snapshot().context, "ready");
  assert.equal(window.MASTER_FACE_STIPPLE.snapshot().expression.currentName, null);
  assert.equal(window.MASTER_FACE_STIPPLE.snapshot().expression.primaryAvailable, true);
  const initialDiagnostics = window.MASTER_FACE_STIPPLE.snapshot();
  assert.equal(initialDiagnostics.semantic.force, "residual");
  assert.equal(initialDiagnostics.semantic.stillMode, true);
  assert.equal(initialDiagnostics.semantic.residual.active, false);
  assert.equal(initialDiagnostics.semantic.residual.retained, true);
  assert.equal(initialDiagnostics.semantic.residual.carrierCount, 0);
  assert.equal(initialDiagnostics.semantic.residual.selectedCarriers, 0);
  assert.equal(initialDiagnostics.semantic.dialInputs.activity, null);
  assert.equal(initialDiagnostics.semantic.dialAdjustments.density, 0);
  faceState = { mode: "idle", activity: null, arousal: "", focus: null, confidence: null, risk: null };
  const absentDialDiagnostics = window.MASTER_FACE_STIPPLE.snapshot().semantic;
  assert.equal(absentDialDiagnostics.dialInputs.activity, null);
  assert.equal(absentDialDiagnostics.dialInputs.arousal, null);
  assert.equal(absentDialDiagnostics.dialAdjustments.density, 0);
  assert.equal(absentDialDiagnostics.dialAdjustments.ripple, 0);
  faceState = { mode: "idle", activity: 1, arousal: 1, focus: 1, confidence: 1, risk: 1 };
  const dialDiagnostics = window.MASTER_FACE_STIPPLE.snapshot().semantic;
  assert.equal(dialDiagnostics.dialInputs.activity, 1);
  assert.ok(Math.abs(dialDiagnostics.dialAdjustments.density - 0.0486) < 0.000001);
  assert.ok(Math.abs(dialDiagnostics.dialAdjustments.turbulence - 0.31) < 0.000001);
  faceState = { mode: "warning" };
  const warningDiagnostics = window.MASTER_FACE_STIPPLE.snapshot().semantic;
  assert.equal(warningDiagnostics.stillMode, false);
  assert.equal(warningDiagnostics.residual.active, true);
  assert.equal(warningDiagnostics.residual.retained, true);
  faceState = {};

  class BufferAttribute {
    constructor(array, itemSize) { this.array = array; this.itemSize = itemSize; }
  }
  class BufferGeometry {
    constructor() { this.attributes = {}; }
    setAttribute(name, attribute) { this.attributes[name] = attribute; }
  }
  class Color {
    constructor(...rgb) { this.rgb = rgb.length ? rgb : null; this.hex = null; }
    setRGB(...rgb) { this.rgb = rgb; this.hex = null; return this; }
    set(color) { this.hex = color; return this; }
  }
  class ShaderMaterial {
    constructor(options) { Object.assign(this, options); }
  }
  class Points {
    constructor(geometry, material) { this.geometry = geometry; this.material = material; this.type = "Points"; }
  }

  const THREE = { BufferAttribute, BufferGeometry, Color, ShaderMaterial, Points };
  const api = window.MASTER_FACE_STIPPLE;
  assert.equal(api.isFaceScene({ children: [{ type: "Group", children: [{ type: "Points" }] }] }), true);
  assert.equal(api.isFaceScene({ children: [{ type: "Object3D", children: [{ type: "Points" }] }] }), true);
  assert.equal(api.isFaceScene({ children: [{ type: "Group", children: [] }] }), false);
  const stipple = api.buildFromSamples(THREE, [{ x: 0, y: 0, z: 0, zone: 0, bias: 1 }]);
  assert.equal(stipple.count, 1);
  const primaryExpressionUniforms = window.MASTER_FACE.faceMat.uniforms;
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 0);
  assert.equal(stipple.material.uniforms.uExpressionBlend.value, 1);
  assert.equal(primaryExpressionUniforms.uExpressionFrom.value, stipple.material.uniforms.uExpressionFrom.value);
  stipple.expressionCycle.nextAt = 1;
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 1);
  assert.equal(stipple.material.uniforms.uExpressionFrom.value, 0);
  assert.equal(stipple.material.uniforms.uExpressionTo.value, 1);
  assert.notEqual(stipple.material.uniforms.uExpressionFrom.value, stipple.material.uniforms.uExpressionTo.value);
  assert.equal(stipple.material.uniforms.uExpressionBlend.value, 0);
  assert.ok(stipple.expressionCycle.nextAt >= 10 && stipple.expressionCycle.nextAt <= 17);
  assert.equal(primaryExpressionUniforms.uExpressionTo.value, stipple.material.uniforms.uExpressionTo.value);
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 2.8);
  assert.equal(stipple.material.uniforms.uExpressionBlend.value, 1);
  stipple.expressionCycle.nextAt = 3.8;
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 4);
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 4.5);
  const frozenExpressionBlend = stipple.material.uniforms.uExpressionBlend.value;
  const frozenExpressionProgress = stipple.expressionCycle.progress;
  assert.ok(frozenExpressionProgress > 0 && frozenExpressionProgress < 1);
  api.tick(stipple, { mode: "thinking", reducedMotion: true }, 5);
  api.tick(stipple, { mode: "thinking", reducedMotion: true }, 10);
  assert.equal(stipple.material.uniforms.uExpressionBlend.value, frozenExpressionBlend);
  assert.equal(stipple.expressionCycle.pausedProgress, frozenExpressionProgress);
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 10.5);
  assert.equal(stipple.expressionCycle.pausedProgress, null);
  assert.equal(stipple.material.uniforms.uExpressionBlend.value, frozenExpressionBlend);
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 10.6);
  assert.ok(stipple.material.uniforms.uExpressionBlend.value > frozenExpressionBlend);
  assert.ok(stipple.material.uniforms.uExpressionBlend.value < 1);
  assert.equal(primaryExpressionUniforms.uExpressionBlend.value, stipple.material.uniforms.uExpressionBlend.value);
  document.documentElement.dataset.faceSubject = "architecture";
  const subjectPausedNextAt = stipple.expressionCycle.nextAt;
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 10.7);
  const subjectPausedBlend = stipple.material.uniforms.uExpressionBlend.value;
  assert.equal(stipple.material.uniforms.uExpressionStrength.value, 0);
  // The pause froze at the last unpaused tick's rendered progress — 10.6, the
  // frame the operator actually saw — not at this mid-gap wall-clock tick.
  assert.equal(stipple.expressionCycle.pausedAt, 10.6);
  assert.equal(stipple.expressionCycle.pausedProgress, stipple.expressionCycle.progress);
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 20);
  assert.equal(stipple.material.uniforms.uExpressionBlend.value, subjectPausedBlend);
  assert.equal(stipple.material.uniforms.uExpressionStrength.value, 0);
  assert.equal(stipple.expressionCycle.nextAt, subjectPausedNextAt);
  assert.equal(api.snapshot(stipple).expression.subjectSuppressed, true);
  document.documentElement.dataset.faceSubject = "face";
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 21);
  assert.equal(stipple.expressionCycle.pausedAt, null);
  assert.equal(stipple.material.uniforms.uExpressionStrength.value, 0.78);
  assert.ok(stipple.expressionCycle.nextAt > subjectPausedNextAt + 10);
  assert.equal(api.snapshot(stipple).expression.subjectSuppressed, false);
  const expressionDiagnostics = api.snapshot(stipple).expression;
  assert.equal(expressionDiagnostics.primaryAvailable, true);
  assert.equal(expressionDiagnostics.primarySynchronized, true);
  assert.deepEqual(Array.from(expressionDiagnostics.order), ["waterform", "architect", "forest_geometry", "monument"]);
  assert.notEqual(expressionDiagnostics.fromName, expressionDiagnostics.toName);
  assert.equal(expressionDiagnostics.currentName, expressionDiagnostics.toName);
  assert.equal(expressionDiagnostics.transitionMs, 1800);
  assert.equal(expressionDiagnostics.minIntervalMs, 9000);
  assert.equal(expressionDiagnostics.maxIntervalMs, 16000);
  assert.equal(expressionDiagnostics.primary.uExpressionStrength, expressionDiagnostics.strength);
  for (let current = 0; current < 4; current += 1) {
    const at = 30 + current;
    stipple.expressionCycle = {
      from: current, to: current, startedAt: at - 1.8, pausedAt: null, nextAt: at
    };
    api.tick(stipple, { mode: "thinking", reducedMotion: false }, at);
    assert.equal(stipple.material.uniforms.uExpressionFrom.value, current);
    assert.notEqual(stipple.material.uniforms.uExpressionTo.value, current);
  }
  assert.equal(stipple.material.uniforms.uExpressionFrom.value, 3);
  assert.equal(stipple.material.uniforms.uExpressionTo.value, 0);
  assert.equal(stipple.material.uniforms.uDepthFromRank.value, 1);
  assert.equal(stipple.material.uniforms.uDepthSteps.value, 6);
  // The boot contract closes back on the canonical idle profile: one idle
  // tick re-syncs the material from the thinking excursion above (rotation
  // pinned away so the settled expression pair is left alone).
  stipple.expressionCycle.nextAt = 100;
  api.tick(stipple, { mode: "idle", reducedMotion: false }, 34);
  // The idle density 0.44 under the contract density_scale 0.45.
  assert.equal(stipple.material.uniforms.uDensity.value, 0.198);
  window.MASTER_FACE_CONTRACT.swarm.size_from_depth = false;
  const flatDepth = api.buildFromSamples(THREE, [{ x: 0, y: 0, z: 0, zone: 0, bias: 1 }]);
  assert.equal(flatDepth.material.uniforms.uDepthFromRank.value, 0);
  window.MASTER_FACE_CONTRACT.swarm.size_from_depth = true;
  assert.equal(stipple.material.uniforms.uRipple.value, 0);
  assert.equal(stipple.material.uniforms.uTurbulence.value, 0);
  assert.equal(stipple.material.uniforms.uMotionScale.value, 0);
  assert.equal(stipple.material.uniforms.uLuminosity.value, 0.76);
  assert.equal(stipple.material.uniforms.uAttract.value, 0.14);
  assert.equal(stipple.material.uniforms.uParticleSpacingScale.value, 1.15);
  assert.equal(stipple.material.uniforms.uDepthReferenceDistance.value, 5.0);
  assert.equal(stipple.material.uniforms.uDepthScaleMin.value, 0.75);
  assert.equal(stipple.material.uniforms.uDepthScaleMax.value, 1.25);
  assert.equal("uPointSizeBase" in stipple.material.uniforms, false);
  assert.equal("uPointSizeOutputMax" in stipple.material.uniforms, false);

  // Shared token ramp and semantic modes are visible to the runtime, not redefined here.
  assert.equal(api.glyphForDepth(0), ".");
  assert.equal(api.glyphForDepth(1), "●");
  assert.equal(api.canonicalSwarmMode({ mode: "listening" }), "attentive");
  assert.equal(api.modeMultipliersFor({ mode: "thinking" }).noise, 0.22);
  assert.match(system, /gl_PointSize = 3\.0;/);

  const moving = api.buildFromSamples(THREE, [
    { x: 0.8, y: 0, z: 0, zone: 0, bias: 1 },
    { x: 0.7, y: 0.03, z: 0.1, zone: 0, bias: 1 }
  ]);
  const residualSystem = api.buildFromSamples(THREE, [
    { x: 0.8, y: 0, z: 0, zone: 0, bias: 1 },
    { x: 0.7, y: 0.03, z: 0.1, zone: 0, bias: 1 }
  ]);
  window.MASTER_FACE_CONTRACT.stipple_force.warning = "none";
  const collectiveSystem = api.buildFromSamples(THREE, [
    { x: 0.8, y: 0, z: 0, zone: 0, bias: 1 },
    { x: 0.7, y: 0.03, z: 0.1, zone: 0, bias: 1 }
  ]);
  // The tether is proportional to the distance from home, so the first step
  // (which starts at home) is identical for both; it acts from the second on.
  const stepBoth = (time) => {
    window.MASTER_FACE_CONTRACT.stipple_force.warning = "residual";
    api.updateSwarm(residualSystem, { mode: "warning", reducedMotion: false }, 0.05, time);
    window.MASTER_FACE_CONTRACT.stipple_force.warning = "none";
    api.updateSwarm(collectiveSystem, { mode: "warning", reducedMotion: false }, 0.05, time);
  };
  stepBoth(1);
  stepBoth(2);
  const homeDistance = (system) => {
    const attributes = system.geometry.attributes;
    const position = attributes.position.array;
    const home = system.swarm.homePositions;
    return Array.from(position).reduce((sum, value, index) => sum + (value - home[index]) ** 2, 0);
  };
  assert.notDeepEqual(
    Array.from(residualSystem.geometry.attributes.position.array),
    Array.from(collectiveSystem.geometry.attributes.position.array),
    "residual carriers retain a deterministic pull toward their original positions"
  );
  assert.ok(homeDistance(residualSystem) < homeDistance(collectiveSystem),
    "the residual tether keeps carriers nearer their original positions than the collective alone");
  window.MASTER_FACE_CONTRACT.stipple_force.warning = "residual";
  const beforeMove = Array.from(moving.geometry.attributes.position.array);
  assert.equal(api.updateSwarm(moving, { mode: "warning", reducedMotion: false }, 0.05, 1), true);
  assert.notDeepEqual(Array.from(moving.geometry.attributes.position.array), beforeMove);
  assert.equal(moving.geometry.attributes.aDepthRank.needsUpdate, true);
  const fragmentSystem = api.buildFromSamples(THREE, [
    { x: 0.8, y: 0.05, z: 0, zone: 0, bias: 1 }
  ]);
  const fragmentStart = fragmentSystem.geometry.attributes.position.array[0];
  assert.equal(api.updateSwarm(fragmentSystem, { mode: "error", reducedMotion: false }, 0.05, 23), true);
  const fragmentOpened = fragmentSystem.geometry.attributes.position.array[0];
  assert.ok(fragmentOpened > fragmentStart, "error pushes carriers outward from the face centre");
  assert.equal(api.updateSwarm(fragmentSystem, { mode: "ready", reducedMotion: false }, 0.05, 24), true);
  assert.ok(fragmentSystem.geometry.attributes.position.array[0] < fragmentOpened,
    "ready uses the existing attractor to begin rebuilding the face");

  const idleSystem = api.buildFromSamples(THREE, [
    { x: 0.8, y: 0, z: 0, zone: 0, bias: 1 },
    { x: 0.7, y: 0.03, z: 0.1, zone: 0, bias: 1 }
  ]);
  const stillIdle = Array.from(idleSystem.geometry.attributes.position.array);
  assert.equal(api.updateSwarm(idleSystem, { mode: "idle", reducedMotion: false }, 0.05, 1), false);
  assert.deepEqual(Array.from(idleSystem.geometry.attributes.position.array), stillIdle);
  const frozen = Array.from(moving.geometry.attributes.position.array);
  assert.equal(api.updateSwarm(moving, { mode: "idle", reducedMotion: true }, 0.05, 2), false);
  assert.deepEqual(Array.from(moving.geometry.attributes.position.array), frozen);

  // An absent pressure event must preserve the mode's canonical density.
  api.tick(stipple, { mode: "idle", reducedMotion: false }, 0);
  assert.equal(stipple.material.uniforms.uDensity.value, 0.198);
  assert.deepEqual(stipple.material.uniforms.uColor.value.rgb, [1, 1, 1]);

  // Continuous state dials make bounded changes without replacing the named mode profile.
  api.tick(stipple, {
    mode: "idle", activity: 1, arousal: 1, focus: 1, confidence: 1, risk: 1,
    reducedMotion: false
  }, 0.5);
  assert.ok(stipple.material.uniforms.uDensity.value > 0.198);
  assert.equal(stipple.material.uniforms.uRipple.value, 0, "idle cannot ripple autonomously");
  assert.equal(stipple.material.uniforms.uTurbulence.value, 0, "idle cannot tremble autonomously");
  assert.equal(stipple.material.uniforms.uMotionScale.value, 0);
  assert.ok(stipple.material.uniforms.uLuminosity.value > 0.76);
  assert.ok(stipple.material.uniforms.uAttract.value < 0.14);
  api.tick(stipple, {
    mode: "idle", activity: 0.14, arousal: 0.22, focus: 0.86, confidence: 0.86, risk: 0,
    reducedMotion: false
  }, 0.75);
  assert.equal(stipple.material.uniforms.uDensity.value, 0.198);
  assert.equal(stipple.material.uniforms.uRipple.value, 0);
  assert.equal(stipple.material.uniforms.uTurbulence.value, 0);
  assert.equal(api.applyPalette(stipple, { accent: "#C8F55F" }), false);
  assert.deepEqual(stipple.material.uniforms.uColor.value.rgb, [1, 1, 1]);

  // Active modes keep their semantic movement; reduced motion removes it.
  api.tick(stipple, {
    mode: "thinking",
    pressureFields: { pct: 50, entropy: 0.28 },
    reducedMotion: false
  }, 1);
  assert.equal(stipple.material.uniforms.uDensity.value, 0.324);
  assert.equal(stipple.material.uniforms.uRipple.value, 0.16);
  assert.ok(Math.abs(stipple.material.uniforms.uTurbulence.value - 0.3304) < 0.00001);
  assert.equal(stipple.material.uniforms.uLuminosity.value, 0.91);
  assert.equal(stipple.material.uniforms.uAttract.value, 0.74);
  assert.equal(stipple.material.uniforms.uMotionScale.value, 1);
  assert.equal(stipple.material.uniforms.uTime.value, 1);

  api.tick(stipple, {
    mode: "thinking",
    pressureFields: { pct: 50, entropy: 0.28 },
    reducedMotion: true
  }, 2);
  assert.equal(stipple.material.uniforms.uTime.value, 0);
  assert.equal(stipple.material.uniforms.uRipple.value, 0);
  assert.equal(stipple.material.uniforms.uTurbulence.value, 0);
  assert.equal(stipple.material.uniforms.uMotionScale.value, 0);

  // OS and document-level preferences work even when the face-state bit is stale.
  prefersReducedMotion = true;
  api.tick(stipple, { mode: "idle", reducedMotion: false }, 3);
  assert.equal(stipple.material.uniforms.uTime.value, 0);
  assert.equal(stipple.material.uniforms.uMotionScale.value, 0);
  assert.equal(api.snapshot().reducedMotion, true);
  prefersReducedMotion = false;
  document.documentElement.dataset.reducedMotion = "1";
  api.tick(stipple, { mode: "idle", reducedMotion: false }, 4);
  assert.equal(stipple.material.uniforms.uTime.value, 0);
  assert.equal(api.snapshot().reducedMotion, true);
  document.documentElement.dataset.reducedMotion = "0";
  window.MASTER_FACE = { State: { reducedMotion: true } };
  api.tick(stipple, { mode: "thinking", reducedMotion: false }, 5);
  assert.equal(stipple.material.uniforms.uTime.value, 0);
  assert.equal(stipple.material.uniforms.uRipple.value, 0);
  assert.equal(stipple.material.uniforms.uTurbulence.value, 0);
  assert.equal(api.snapshot().reducedMotion, true);
  window.MASTER_FACE.State.reducedMotion = false;

  // The layer never exceeds the canonical desktop/mobile point ceiling.
  assert.equal(api.createDefault(THREE, 5000).count, 240);
  coarsePointer = true;
  assert.equal(api.createDefault(THREE, 5000).count, 240);
  coarsePointer = false;
  narrowViewport = true;
  assert.equal(api.createDefault(THREE, 5000).count, 240);
  narrowViewport = false;
  hardwareCores = 4;
  assert.equal(api.createDefault(THREE, 5000).count, 240);
  faceState = { mode: "idle", reducedMotion: true };
  assert.equal(api.createDefault(THREE, 5000).count, 240);
  faceState = {};
});

test("stipple lifecycle is observable and reversible", () => {
  assert.match(system, /webglcontextlost/);
  assert.match(system, /webglcontextrestored/);
  assert.match(system, /event\?\.preventDefault\?\.\(\)/);
  assert.match(system, /if \(!enabled \|\| wrappedRenderer \|\| installing\) return/);
  assert.match(system, /finally \{\s+installing = false;/);
  assert.match(system, /visibilitychange/);
  assert.match(system, /function uninstall\(\)/);
  assert.match(system, /active\?\.geometry\?\.dispose\?\./);
  assert.match(system, /if \(active\?\.points\) active\.material\?\.dispose\?\./);
  assert.match(system, /lastRenderIntervalMs/);
  assert.match(system, /FRAME_SAMPLE_LIMIT = 60/);
  assert.match(system, /renderTiming: \{/);
  assert.match(system, /MASTER_FACE_STATE\?\.reducedMotion/);
  assert.match(system, /window\.MASTER_FACE\?\.State\?\.reducedMotion/);
  assert.match(system, /p50RenderIntervalMs: percentile\(0\.50\)/);
  assert.match(system, /p95RenderIntervalMs: percentile\(0\.95\)/);
  assert.match(system, /approximateRenderCallsPerSecond/);
  assert.match(system, /depthResponse\(\)/);
  assert.match(system, /pointCeiling: pointBudget\(\)/);
  assert.match(system, /currentFaceState\(\)/);
  assert.match(system, /installing,/);
});

test("sculpture surfaces are distinct, deterministic and bounded", async () => {
  const { readFileSync } = await import("node:fs");
  const { runInNewContext } = await import("node:vm");
  const storage = new Map();
  const listeners = new Map();
  const window = {
    MASTER_FACE_MASK_SESSION: "test-session",
    MASTER_FACE_MASK_PROFILE: "folded-seed",
    MASTER_FACE_WORLD: { setSubjectForm() {} },
    addEventListener(name, callback) { listeners.set(name, callback); },
    dispatchEvent() {}
  };
  const document = { readyState: "complete", documentElement: { dataset: {} },
    querySelector() { return null; }, getElementById() { return null; } };
  runInNewContext(readFileSync(new URL("../public/face_mask_profiles.js", import.meta.url), "utf8"), {
    window, document, sessionStorage: { getItem: (key) => storage.get(key) ?? null,
      setItem: (key, value) => storage.set(key, value) },
    CustomEvent: class { constructor(type, options) { this.type = type; this.detail = options.detail; } }
  });
  const masks = window.MASTER_FACE_MASKS;
  assert.equal(masks.profiles.length, 21);
  assert.equal(masks.rotationProfiles.length, 21);
  const fingerprints = new Set();
  for (const profile of masks.profiles) {
    const points = Array.from({ length: 512 }, (_, index) => masks.sample(profile.id, index));
    assert.equal(JSON.stringify(points[40]), JSON.stringify(masks.sample(profile.id, 40)));
    assert.ok(points.every(point => point.every(value => Number.isFinite(value) && Math.abs(value) < 0.8)));
    for (let i = 0; i < points.length; i++) {
      for (let j = i + 1; j < points.length; j++) {
        assert.ok(Math.hypot(...points[i].map((v, axis) => v - points[j][axis])) > .009, profile.id + ' crowded prefix');
      }
    }
    fingerprints.add(JSON.stringify(points));
  }
  assert.equal(fingerprints.size, 21);
  assert.equal(masks.sample("unknown", 0), null);
  listeners.get("master:conversation-created")({ detail: { conversationId: "next", faceProfile: "folded-seed" } });
  assert.equal(masks.current().id, "folded-seed");
  assert.equal(masks.descriptor().maskProfile, "folded-seed");
  masks.next();
  assert.equal(masks.current().id, "block-portal");
});

test("sculptural articulation uses bounded event-driven movement, not human anatomy", () => {
  assert.match(faceSource, /uniform float uSculpture;/);
  assert.match(faceSource, /uSculpture \* uSculptureMotion \* travel/);
  assert.match(faceSource, /float pulse = clamp\(uJaw \* 0\.4/);
  assert.match(faceWorld, /sculptureUniform\.value = semanticDescriptor\?\.maskProfile && nativeSubjectField/);
});

test("mask geometry has enough projected coverage to read at terminal size", () => {
  const storage = new Map();
  const window = { MASTER_FACE_MASK_SESSION: "coverage", MASTER_FACE_MASK_PROFILE: "folded-seed",
    MASTER_FACE_WORLD: { setSubjectForm() {} }, addEventListener() {}, dispatchEvent() {} };
  const document = { readyState: "complete", documentElement: { dataset: {} },
    querySelector() { return null; }, getElementById() { return null; } };
  runInNewContext(readFileSync(join(publicDir, "face_mask_profiles.js"), "utf8"), {
    window, document, sessionStorage: { getItem: key => storage.get(key) ?? null,
      setItem: (key, value) => storage.set(key, value) },
    CustomEvent: class { constructor(type, options) { this.type = type; this.detail = options.detail; } }
  });
  const api = window.MASTER_FACE_MASKS;
  for (const mask of api.profiles) {
    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    const projections = [new Set(), new Set(), new Set()];
    let interior = 0;
    for (let index = 0; index < 2048; index++) {
      const point = api.sample(mask.id, index);
      const normal = api.normalAt(mask.id, ...point);
      const field = api.fieldAt(mask.id, ...point);
      assert.ok(field < .012, mask.id + ' carrier escaped material');
      if (field < -.008) interior++;
      assert.ok([...point, ...normal].every(Number.isFinite), mask.id + " invalid surface");
      assert.ok(Math.abs(Math.hypot(...normal) - 1) < 1e-8, mask.id + " invalid normal");
      point.forEach((v, axis) => {
        min[axis] = Math.min(min[axis], v);
        max[axis] = Math.max(max[axis], v);
        const a = point[(axis + 1) % 3], b = point[(axis + 2) % 3];
        projections[axis].add(Math.floor(a * 32) + ":" + Math.floor(b * 32));
      });
    }
    assert.ok(interior >= 2048 * .09 && interior <= 2048 * .24, mask.id + ' interior stratum is missing or too dense');
    assert.ok(max.every((v, i) => v - min[i] > .4), mask.id + " lacks spatial extent");
    assert.ok(projections.every(cells => cells.size > 100), mask.id + " lacks multi-angle coverage");
    assert.equal(api.mouthGeometry(mask.id), null, "abstract forms have no invented anatomical mouth");
  }
});

test("mask correspondence uses bounded stable spatial ordering", () => {
  assert.match(faceWorld, /const MASK_PRIMARY_SCALE = \.92/);
  assert.match(faceWorld, /function orderMaskPoints/);
  assert.match(faceWorld, /new Uint32Array\(4096\)/);
  assert.match(faceWorld, /function spatialOrder\(positions, scale, axes\)/);
  assert.match(faceWorld, /function matchSubject\(from, positions, stages\)/);
});

test("adaptive correspondence preserves carriers and cannot increase travel", () => {
  const begin = faceWorld.indexOf("  function spatialOrder(");
  const end = faceWorld.indexOf("  function buildSemanticSubjectGeometry(");
  const match = runInNewContext(faceWorld.slice(begin, end) + "\nmatchSubject;");
  const from = Float32Array.of(-.4,0,.2, .1,.4,0, .4,-.2,-.2, 0,-.3,.4);
  const target = Float32Array.of(.4,-.2,-.2, 0,-.3,.4, -.4,0,.2, .1,.4,0);
  const stages = Float32Array.of(.1,.2,.3,.4);
  const result = match(from, target, stages);
  assert.ok(result);
  assert.deepEqual(Array.from(result.positions), Array.from(from));
  assert.deepEqual(Array.from(result.stages), [stages[2], stages[3], stages[0], stages[1]]);
  assert.equal(match(from, from, stages), null);
});

test("the peripheral response selects the same three percent of phase-seeded carriers on CPU and GPU", () => {
  const runtime = readFileSync(join(publicDir, "face.part5.txt"), "utf8");
  const phaseSource = readFileSync(join(publicDir, "face.part1.txt"), "utf8");
  // A multiplicative hash spreads each carrier's phase over [0, 2pi).
  assert.match(phaseSource, /const seed = \(Math\.imul\(i \+ 1, 2654435761\) >>> 0\) \/ 4294967296;/);
  assert.match(phaseSource, /seeds\[i\] = seed \* Math\.PI \* 2;/);
  assert.match(faceSource, /step\(0\.97 \* 6\.28318, seed\)/);
  assert.match(runtime, /faceSeeds\[index\]>=\.97\*6\.28318/);
});

// The volumetric sculpture (44b55d793) tones its grey ink by depth with a little
// per-carrier variation, still one opaque colour per point and no relief shading.
test("sculptures use depth-toned grey ink and fixed footprints", () => {
  assert.doesNotMatch(faceSource, /attribute vec3 subjectNormal/);
  assert.match(faceSource, /vColor = vec3\(clamp\(0\.44 \+ 0\.42 \* smoothstep\(-0\.42, 0\.42, p\.z\)/);
  assert.doesNotMatch(faceSource, /float reliefTone/);
  assert.match(faceSource, /transparent: false, depthWrite: true, depthTest: true/);
  assert.match(system, /active\.primary\.visible = !showPreview/);
  assert.match(system, /const showPreview = preview && subject === "face"/);
  assert.match(faceWorld, /world\.visible = !\(nativeSubjectField \|\| \(portrait && semanticForm === "face"\)\)/);
  assert.match(sparseField, /if \(primaryOwnsPortrait\(\)\) \{\s+if \(layer\) layer\.visible = false/);
  assert.doesNotMatch(faceWorld, /MASTER_FACE_MASKS\.normalAt/);
  assert.match(faceSource, /gl_FragColor=vec4\(vColor,1\.0\)/);
});

test("default stipple installation does not allocate or dispose a second portrait", async () => {
  const uniforms = Object.fromEntries(["uExpressionFrom", "uExpressionTo", "uExpressionBlend", "uExpressionStrength"]
    .map(name => [name, { value: 0 }]));
  let calls = 0, disposed = false, additions = 0;
  const material = { uniforms, dispose() { disposed = true; } };
  const primary = { type: "Points", material, visible: true };
  const root = { children: [primary], add() { additions++; } };
  const scene = { children: [root] };
  root.parent = scene;
  const render = () => { calls++; };
  const renderer = { render, domElement: { addEventListener() {}, removeEventListener() {} } };
  const window = {
    location: { search: "" }, MASTER_FACE_CONTRACT: {}, MASTER_ASSET_PATHS: { threeModule: "three.js" },
    MASTER_FACE: { renderer, faceMat: material, State: {} }, addEventListener() {}, dispatchEvent() {}
  };
  const document = {
    documentElement: { dataset: { faceSubject: "object" } }, hidden: false,
    body: { classList: { contains: () => true } }, addEventListener() {}, removeEventListener() {}
  };
  runInNewContext(system, { window, document, URLSearchParams, performance: { now: () => 100 },
    CustomEvent: class {}, Math, Object, Array, Number, String });
  await window.MASTER_FACE_STIPPLE.install();
  renderer.render(scene, {});
  assert.equal(calls, 1);
  assert.equal(additions, 0);
  assert.equal(primary.visible, true);
  assert.equal(window.MASTER_FACE_STIPPLE.snapshot().pointCount, 0);
  assert.equal(window.MASTER_FACE_STIPPLE.uninstall(), true);
  assert.equal(renderer.render, render);
  assert.equal(disposed, false);
});
