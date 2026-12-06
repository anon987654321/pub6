/* Additive, bounded stipple layer for the existing MASTER face.
 * It reuses the live face state and face geometry where possible. ParticleKernel,
 * the original point cloud and its render loop remain untouched.
 */
(() => {
  "use strict";

  const params = new URLSearchParams(window.location.search || "");
  const enabled = params.get("stipple") !== "0";
  const preview = params.get("stipple") === "1" || params.get("playground") === "1";
  const MAX_POINTS = 14_000;
  const FRAME_SAMPLE_LIMIT = 60;
  const MOBILE_FALLBACK = 420;
  const DESKTOP_FALLBACK = 1_200;
  // The nine moods live in MASTER/data/tokens.yml (face_interface.stipple.profiles) and arrive
  // as MASTER_FACE_CONTRACT; only idle is kept here so a page without the contract still draws.
  const IDLE_PROFILE = Object.freeze({ density: 0.44, ripple: 0.03, turbulence: 0.04, luminosity: 0.76, attract: 0.14 });
  const DEFAULT_DEPTH_RESPONSE = Object.freeze({
    reference_distance: 5.0, scale_min: 0.75, scale_max: 1.25
  });
  const profiles = () => window.MASTER_FACE_CONTRACT?.stipple?.profiles || {};
  const depthResponse = () => ({
    ...DEFAULT_DEPTH_RESPONSE,
    ...(window.MASTER_FACE_CONTRACT?.stipple?.depth_response || {})
  });

  const overrides = {};
  let installing = false;
  let wrappedRenderer = null;
  let originalRender = null;
  let renderWrapper = null;
  let rendererCanvas = null;
  let active = null;
  let renderedFrames = 0;
  let lastFrameAt = 0;
  let lastRenderIntervalMs = null;
  const frameIntervals = [];
  let contextState = "ready";
  // Audio telemetry is a bounded visual signal, never an animation clock.
  let audioEnergy = 0;
  let audioUpdatedAt = 0;
  window.addEventListener("audio:update", (event) => {
    const detail = event?.detail || {};
    const bass = clamp(detail.bass, 0, 0, 1);
    const onset = clamp(detail.onset, 0, 0, 1);
    const rms = clamp(detail.rms, 0, 0, 1);
    audioEnergy = Math.max(bass * 0.58 + onset * 0.30 + rms * 0.12, audioEnergy * 0.72);
    audioUpdatedAt = performance.now();
  }, { passive: true });

  function reducedMotionEnabled(state = {}) {
    const canonical = window.MASTER_FACE_STATE?.reducedMotion;
    if (typeof canonical === "function") return canonical(state);
    // Compatibility fallback for an older shell without the canonical state bridge.
    const mediaReduced = Boolean(window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches);
    const declaredReduced = document.documentElement?.dataset?.reducedMotion === "1";
    const runtimeReduced = Boolean(window.MASTER_FACE?.State?.reducedMotion);
    return Boolean(state?.reducedMotion) || runtimeReduced || declaredReduced || mediaReduced;
  }

  function currentFaceState() {
    return window.MASTER_FACE_STATE?.snapshot?.() || window.MASTER_FACE?.State || {};
  }

  const clamp = (value, fallback, min = 0, max = 1) => {
    const number = Number(value);
    return Number.isFinite(number) ? Math.max(min, Math.min(max, number)) : fallback;
  };
  const rand = (index, salt = 0) => {
    const value = Math.sin(index * 12.9898 + salt * 78.233) * 43758.5453;
    return value - Math.floor(value);
  };

  function constrainedDevice() {
    const matches = (query) => Boolean(window.matchMedia?.(query)?.matches);
    const cores = Number(window.navigator?.hardwareConcurrency || 8);
    return matches("(pointer: coarse)") || matches("(max-width: 767px)") || cores <= 4;
  }

  function pointBudget(requested) {
    const contract = window.MASTER_FACE_CONTRACT || {};
    const budget = contract.spatial?.budget || {};
    const swarm = contract.swarm || {};
    // FaceState owns the additive point split; the swarm's token ceiling is
    // subordinate to that allocation. sparse_field has a separate budget.
    const sharedBudget = window.MASTER_FACE_STATE?.renderBudget?.() || {};
    const mobile = constrainedDevice();
    const fallback = mobile ? MOBILE_FALLBACK : DESKTOP_FALLBACK;
    const totalValue = Number(sharedBudget.points ?? budget[mobile ? "mobile_points" : "desktop_points"]);
    const total = Number.isFinite(totalValue) && totalValue > 0 ? totalValue : fallback;
    const allocation = budget.point_allocation || {};
    const stippleWeight = Math.max(0.1, Number(allocation.stipple_fraction) || 0.75);
    const worldWeight = Math.max(0.1, Number(allocation.world_fraction) || 0.25);
    const fallbackShare = Math.max(1, Math.floor(total * stippleWeight / (stippleWeight + worldWeight)));
    const shared = Number(sharedBudget.stipple_points);
    const configured = Number.isFinite(shared) && shared > 0 ? shared : fallbackShare;
    let ceiling = Number.isFinite(configured) && configured > 0
      ? Math.min(MAX_POINTS, Math.floor(configured))
      : fallback;
    if (swarm.enabled === true) {
      const tokenLimit = Number(swarm.particle_budget);
      if (Number.isFinite(tokenLimit) && tokenLimit > 0) ceiling = Math.min(ceiling, Math.floor(tokenLimit));
    }
    const desired = Number.isFinite(Number(requested)) && Number(requested) > 0
      ? Math.floor(Number(requested)) : ceiling;
    return Math.max(1, Math.min(desired, ceiling, MAX_POINTS));
  }

  function defaultSamples(count) {
    const samples = [];
    const voids = voidConfiguration();
    for (let i = 0; i < count; i += 1) {
      const q = rand(i, 1);
      const r = rand(i, 2);
      const side = rand(i, 3) < 0.5 ? -1 : 1;
      let x, y, z, zone;
      if (q < 0.17) {
        const a = r * Math.PI * 2;
        const radius = (0.18 + rand(i, 4) * 0.105) * voids.eyeApertureScale;
        x = side * 0.31 + Math.cos(a) * radius;
        y = 0.17 + Math.sin(a) * radius * 0.56;
        z = 0.20 + rand(i, 5) * 0.012;
        zone = 1;
      } else if (q < 0.29) {
        const a = Math.PI * (0.14 + r * 0.72);
        x = side * (0.30 + r * 0.11);
        y = 0.38 + Math.cos(a) * 0.13;
        z = 0.16;
        zone = 2;
      } else if (q < 0.40) {
        const a = r * Math.PI * 2;
        x = Math.cos(a) * (voids.mouthWidth + voids.mouthCurve * Math.sin(a * 2));
        y = -0.32 + Math.sin(a) * voids.mouthHeight;
        z = 0.21 + Math.abs(Math.cos(a)) * 0.012;
        zone = 3;
      } else if (q < 0.50) {
        x = (rand(i, 6) - 0.5) * 0.045;
        y = 0.15 - r * 0.48;
        z = 0.23 + r * 0.03;
        zone = 4;
      } else {
        const xx = r * 2 - 1;
        const yy = rand(i, 7) * 2 - 1;
        const taper = 0.73 - Math.max(0, -yy) * 0.18;
        const edge = Math.sqrt(Math.max(0.04, 1 - xx * xx * 0.82 - yy * yy * 0.56));
        x = xx * taper;
        y = yy * 0.91;
        z = 0.16 * edge + rand(i, 8) * 0.012;
        zone = yy > 0.48 ? 0 : yy < -0.42 ? 5 : 6;
      }
      samples.push({ x, y, z, zone, bias: 0.72 + rand(i, 9) * 0.56 });
    }
    return samples;
  }

  // The single identity mark is selected once from the source geometry, never
  // re-rolled by the frame clock. Prefer a carrier in the left-eye band nearest
  // the shared face-zone target; fall back to the nearest left-side carrier.
  function selectSoloMark(input) {
    const samples = Array.from(input || []).map((sample) => ({ ...sample, solo: false }));
    let eyeIndex = -1;
    let eyeDistance = Infinity;
    let leftIndex = -1;
    let leftDistance = Infinity;

    samples.forEach((sample, index) => {
      const x = Number(sample.x);
      const y = Number(sample.y);
      if (!Number.isFinite(x) || !Number.isFinite(y) || x >= 0) return;
      const dx = x + 0.31;
      const dy = y - 0.17;
      const distance = dx * dx + dy * dy;
      if (distance < leftDistance) {
        leftDistance = distance;
        leftIndex = index;
      }
      if (y >= -0.05 && y <= 0.48 && distance < eyeDistance) {
        eyeDistance = distance;
        eyeIndex = index;
      }
    });

    const selected = eyeIndex >= 0 ? eyeIndex : leftIndex;
    if (selected >= 0) samples[selected].solo = true;
    return samples;
  }

  function particleSpacingScale() {
    return clamp(
      window.MASTER_FACE_CONTRACT?.stipple?.particle_spacing_scale,
      1.15, 1.0, 1.15
    );
  }

  function voidConfiguration() {
    const config = window.MASTER_FACE_CONTRACT?.stipple?.voids || {};
    const faultline = config.faultline || {};
    return {
      eyeApertureScale: clamp(config.eye_aperture_scale, 1.14, 1.0, 1.25),
      mouthWidth: clamp(config.mouth_width, 0.225, 0.18, 0.28),
      mouthHeight: clamp(config.mouth_height, 0.072, 0.05, 0.12),
      mouthCurve: clamp(config.mouth_curve, 0.05, 0.02, 0.09),
      faultline: {
        enabled: faultline.enabled !== false,
        states: Array.isArray(faultline.states) ? faultline.states.map((value) => String(value)) : ["error"],
        halfWidth: clamp(faultline.half_width, 0.011, 0.004, 0.025),
        strength: clamp(faultline.strength, 0.82, 0.0, 1.0)
      }
    };
  }

  function faultlineStrengthForState(state, faultline = voidConfiguration().faultline) {
    return faultline.enabled && faultline.states.includes(String(state)) ? faultline.strength : 0;
  }

  function fingerprintConfiguration() {
    const config = window.MASTER_FACE_CONTRACT?.stipple?.fingerprint || {};
    const center = Array.isArray(config.center) ? config.center : [0.08, 0.06];
    return {
      enabled: config.enabled === true,
      spacing: clamp(config.spacing, 22, 6, 48),
      strength: clamp(config.strength, 0.28, 0, 0.6),
      centerX: clamp(center[0], 0.08, -0.8, 0.8),
      centerY: clamp(center[1], 0.06, -0.8, 0.8),
      introWaveStrength: clamp(config.intro_wave_strength, 0.16, 0, 0.35)
    };
  }

  function aliasingConfiguration() {
    const config = window.MASTER_FACE_CONTRACT?.stipple?.aliasing || {};
    return {
      enabled: config.enabled !== false,
      grid: clamp(config.grid, 0.012, 0.004, 0.04),
      strength: clamp(config.strength, 0.30, 0, 0.65)
    };
  }

  function expressionConfiguration() {
    const config = window.MASTER_FACE_CONTRACT?.stipple?.expressions || {};
    const allowed = ["waterform", "architect", "forest_geometry", "monument"];
    const requestedOrder = Array.isArray(config.order) ? config.order : allowed;
    const validOrder = requestedOrder.length === allowed.length &&
      allowed.every((name, index) => requestedOrder[index] === name);
    const order = validOrder ? requestedOrder : allowed;
    return {
      enabled: config.enabled !== false && validOrder,
      order,
      minInterval: clamp(config.min_interval_ms, 9000, 3000, 60000),
      maxInterval: clamp(config.max_interval_ms, 16000, 3000, 90000),
      transition: clamp(config.transition_ms, 1800, 250, 8000),
      strength: clamp(config.strength, 0.78, 0, 1)
    };
  }

  function nextExpression(current, count) {
    if (count < 2) return 0;
    const candidate = Math.floor(Math.random() * (count - 1));
    return candidate >= current ? candidate + 1 : candidate;
  }

  function syncPrimaryExpressionUniforms(source) {
    const target = window.MASTER_FACE?.faceMat?.uniforms;
    if (!target) return;
    for (const name of ["uExpressionFrom", "uExpressionTo", "uExpressionBlend", "uExpressionStrength"]) {
      if (target[name] && source[name]) target[name].value = source[name].value;
    }
  }

  function updateExpressions(system, time, reducedMotion) {
    const config = expressionConfiguration();
    const uniforms = system?.material?.uniforms;
    if (!uniforms?.uExpressionFrom) return;
    if (!config.enabled) {
      uniforms.uExpressionBlend.value = 0;
      uniforms.uExpressionStrength.value = 0;
      syncPrimaryExpressionUniforms(uniforms);
      return;
    }
    if (!system.expressionCycle) {
      const initial = Math.floor(Math.random() * config.order.length);
      system.expressionCycle = {
        from: initial, to: initial, startedAt: time - config.transition / 1000,
        pausedAt: null, pausedProgress: null, pausedByMotion: false,
        progress: 1, updatedAt: time,
        nextAt: time + config.minInterval / 1000 +
          Math.random() * Math.max(0, config.maxInterval - config.minInterval) / 1000
      };
    }
    const cycle = system.expressionCycle;
    const subjectForm = String(document.documentElement?.dataset?.faceSubject || "face").toLowerCase();
    const subjectSuppressed = subjectForm !== "face";
    const rotationPaused = reducedMotion || subjectSuppressed;
    if (rotationPaused) {
      if (cycle.pausedAt == null) {
        // Freeze at the last unpaused tick's rendered state. The pause is a
        // hold, not a re-sample: recomputing from the wall clock here would
        // count time nobody rendered (a suppression landing between ticks),
        // and the freeze commit's contract is "its last rendered progress".
        // Replaying that raw progress back through smoothstep is bit-exact
        // (same pure function, same float), so the held frames and the
        // resumed frame all render the exact eased value the operator last
        // saw — no eased-blend snapshot is needed beside the raw progress.
        cycle.pausedProgress = Number.isFinite(cycle.progress)
          ? cycle.progress
          : clamp((time - cycle.startedAt) / (config.transition / 1000), 1, 0, 1);
        cycle.pausedAt = Number.isFinite(cycle.updatedAt) ? cycle.updatedAt : time;
        // Why the pause happened decides how the resume behaves: a reduced-
        // motion hold freezes a frame the operator can see, while a subject
        // suppression hides the expression behind strength 0.
        cycle.pausedByMotion = reducedMotion;
      }
      // Once any paused tick was a visible reduced-motion hold, the resume
      // owes that exact frame back — even if every later paused tick is a
      // suppression, the strictest cause wins.
      cycle.pausedByMotion = cycle.pausedByMotion || reducedMotion;
    } else if (cycle.pausedAt != null) {
      // Either way the rotation cadence loses exactly the pause: nothing
      // rotates behind the operator's back.
      const pausedFor = Math.max(0, time - cycle.pausedAt);
      cycle.nextAt += pausedFor;
      if (cycle.pausedByMotion) {
        // Visible hold. No timestamp arithmetic puts the resumed frame back
        // on the exact frozen blend — startedAt += pausedFor noisy-zeros
        // time - startedAt (~1e-15, a visible nudge after a long hold) — so
        // the frozen raw progress is the resumed frame's truth
        // (holdProgressThisFrame) and the clock shifts with the pause, which
        // keeps the transition's remaining time exactly what it was.
        cycle.progress = cycle.pausedProgress;
        cycle.startedAt += pausedFor;
        cycle.holdProgressThisFrame = true;
      }
      // Hidden hold (strength was 0 while the subject was away): startedAt
      // is deliberately left alone, so the interrupted transition ran on the
      // wall clock while nobody could see it and the face returns to the
      // arrived expression instead of resuming a stale half-blend.
      cycle.pausedAt = null;
      cycle.pausedProgress = null;
      cycle.pausedByMotion = false;
    }
    // The owed rotation yields to the replayed frame: when both are due this
    // tick, the held progress renders first and the rotation starts from the
    // next tick, so a resume never blends toward an expression the operator
    // never saw arrive.
    if (!rotationPaused && !cycle.holdProgressThisFrame && time >= cycle.nextAt) {
      cycle.from = cycle.to;
      cycle.to = nextExpression(cycle.from, config.order.length);
      cycle.startedAt = time;
      cycle.progress = 0;
      cycle.nextAt = time + config.minInterval / 1000 +
        Math.random() * Math.max(0, config.maxInterval - config.minInterval) / 1000;
    }
    // The resume branch just set cycle.progress to the frozen value; hold it
    // for this one frame instead of recomputing from the un-shifted clock.
    const progress = cycle.pausedAt != null
      ? clamp(cycle.pausedProgress, 1, 0, 1)
      : cycle.holdProgressThisFrame
        ? clamp(cycle.progress, 1, 0, 1)
        : clamp((time - cycle.startedAt) / (config.transition / 1000), 1, 0, 1);
    cycle.holdProgressThisFrame = false;
    if (cycle.pausedAt == null) {
      cycle.progress = progress;
      cycle.updatedAt = time;
    }
    uniforms.uExpressionFrom.value = cycle.from;
    uniforms.uExpressionTo.value = cycle.to;
    uniforms.uExpressionBlend.value = progress * progress * (3 - 2 * progress);
    uniforms.uExpressionStrength.value = subjectSuppressed ? 0 : config.strength;
    system.expressionName = config.order[cycle.to];
    syncPrimaryExpressionUniforms(uniforms);
  }

  function samplesFromFaceGeometry(facePoints, count) {
    const positions = facePoints?.geometry?.attributes?.position?.array;
    if (!positions || positions.length < 3) return null;
    const total = Math.floor(positions.length / 3);
    const limit = Math.min(total, count);
    const stride = total / limit;
    const samples = [];
    for (let i = 0; i < limit; i += 1) {
      const index = Math.min(total - 1, Math.floor(i * stride)) * 3;
      const x = Number(positions[index]);
      const y = Number(positions[index + 1]);
      const z = Number(positions[index + 2]);
      if (![x, y, z].every(Number.isFinite)) continue;
      samples.push({
        x, y, z: z + 0.002,
        zone: y > 0.48 ? 0 : y > 0.20 ? 1 : y < -0.42 ? 5 : Math.abs(x) < 0.13 ? 4 : 6,
        bias: 0.72 + rand(i, 9) * 0.56
      });
    }
    return samples.length ? samples : null;
  }

  function buildFromSamples(THREE, input) {
    if (!THREE?.BufferGeometry || !THREE?.ShaderMaterial) throw new Error("THREE is required");
    const samples = selectSoloMark(Array.from(input || []).slice(0, MAX_POINTS));
    if (!samples.length) throw new Error("at least one valid stipple sample is required");
    const positions = new Float32Array(samples.length * 3);
    const introScatter = new Float32Array(samples.length * 3);
    const phases = new Float32Array(samples.length);
    const thresholds = new Float32Array(samples.length);
    const zones = new Float32Array(samples.length);
    const biases = new Float32Array(samples.length);
    const depthRanks = new Float32Array(samples.length);
    const soloMarks = new Float32Array(samples.length);
    const homeDepths = new Float32Array(samples.length);
    const velocities = new Float32Array(samples.length * 3);

    samples.forEach((sample, index) => {
      const x = Number(sample.x), y = Number(sample.y), z = Number(sample.z);
      if (![x, y, z].every(Number.isFinite)) throw new Error("sample coordinates must be finite");
      const j = index * 3;
      positions[j] = x; positions[j + 1] = y; positions[j + 2] = z;
      introScatter[j] = (rand(index, 41) - 0.5) * 2.8;
      introScatter[j + 1] = (rand(index, 42) - 0.5) * 2.2;
      introScatter[j + 2] = (rand(index, 43) - 0.5) * 1.2;
      depthRanks[index] = clamp(0.5 + z * 0.5, 0.5, 0, 1);
      homeDepths[index] = z;
      phases[index] = rand(index, 17) * Math.PI * 2;
      thresholds[index] = rand(index, 19);
      zones[index] = clamp(sample.zone, 0, 0, 8);
      biases[index] = clamp(sample.bias, 1, 0.25, 1.5);
      soloMarks[index] = sample.solo === true ? 1.0 : 0.0;
    });

    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    geometry.setAttribute("aIntroScatter", new THREE.BufferAttribute(introScatter, 3));
    geometry.setAttribute("aPhase", new THREE.BufferAttribute(phases, 1));
    geometry.setAttribute("aThreshold", new THREE.BufferAttribute(thresholds, 1));
    geometry.setAttribute("aZone", new THREE.BufferAttribute(zones, 1));
    geometry.setAttribute("aSolo", new THREE.BufferAttribute(soloMarks, 1));
    geometry.setAttribute("aBias", new THREE.BufferAttribute(biases, 1));
    geometry.setAttribute("aDepthRank", new THREE.BufferAttribute(depthRanks, 1));
    const idle = profiles().idle || IDLE_PROFILE;
    const depth = depthResponse();
    const fingerprint = fingerprintConfiguration();
    const aliasing = aliasingConfiguration();
    const material = new THREE.ShaderMaterial({
      uniforms: {
        uDepthReferenceDistance: { value: clamp(depth.reference_distance, DEFAULT_DEPTH_RESPONSE.reference_distance, 1.0, 20.0) },
        uDepthScaleMin: { value: clamp(depth.scale_min, DEFAULT_DEPTH_RESPONSE.scale_min, 0.1, 2.0) },
        uDepthScaleMax: { value: clamp(depth.scale_max, DEFAULT_DEPTH_RESPONSE.scale_max, 0.1, 2.0) },
        uTime: { value: 0 }, uIntroProgress: { value: 0 },
        uParticleSpacingScale: { value: particleSpacingScale() },
        uFaultlineStrength: { value: 0 },
        uFaultlineHalfWidth: { value: voidConfiguration().faultline.halfWidth },
        uFingerprintEnabled: { value: fingerprint.enabled ? 1.0 : 0.0 },
        uFingerprintSpacing: { value: fingerprint.spacing },
        uFingerprintStrength: { value: fingerprint.strength },
        uFingerprintCenterX: { value: fingerprint.centerX },
        uFingerprintCenterY: { value: fingerprint.centerY },
        uIntroWaveStrength: { value: fingerprint.introWaveStrength },
        uAliasEnabled: { value: aliasing.enabled ? 1.0 : 0.0 },
        uAliasGrid: { value: aliasing.grid },
        uAliasStrength: { value: aliasing.strength },
        uExpressionFrom: { value: 0 },
        uExpressionTo: { value: 0 },
        uExpressionBlend: { value: 1 },
        uExpressionStrength: { value: 0 },
        uDepthFromRank: { value: swarmConfiguration().size_from_depth === true ? 1.0 : 0.0 },
        uDepthSteps: { value: Math.max(2, Array.isArray(swarmConfiguration().glyph_ramp) ? swarmConfiguration().glyph_ramp.length : 2) },
        uDensity: { value: idle.density },
        uRipple: { value: 0 }, uTurbulence: { value: 0 },
        uLuminosity: { value: idle.luminosity }, uAttract: { value: idle.attract },
        uOpacity: { value: 0.74 }, uEntropy: { value: 0.18 },
        uMotionScale: { value: 0 }, uAudioWarp: { value: 0 },
        uColor: { value: new THREE.Color(0.90, 0.89, 0.86) }
      },
      vertexShader: `
        attribute float aPhase;
        attribute float aThreshold;
        attribute float aZone;
        attribute float aSolo;
        attribute float aBias;
        attribute float aDepthRank;
        attribute vec3 aIntroScatter;
        uniform float uTime;
        uniform float uIntroProgress;
        uniform float uParticleSpacingScale;
        uniform float uFaultlineHalfWidth;
        uniform float uFingerprintEnabled;
        uniform float uFingerprintSpacing;
        uniform float uFingerprintStrength;
        uniform float uFingerprintCenterX;
        uniform float uFingerprintCenterY;
        uniform float uIntroWaveStrength;
        uniform float uAliasEnabled;
        uniform float uAliasGrid;
        uniform float uAliasStrength;
        uniform float uExpressionFrom;
        uniform float uExpressionTo;
        uniform float uExpressionBlend;
        uniform float uExpressionStrength;
        uniform float uDensity;
        uniform float uRipple;
        uniform float uTurbulence;
        uniform float uAttract;
        uniform float uEntropy;
        uniform float uMotionScale;
        uniform float uAudioWarp;
        uniform float uDepthReferenceDistance;
        uniform float uDepthScaleMin;
        uniform float uDepthScaleMax;
        uniform float uLuminosity;
        varying float vAlpha;
        varying float vZone;
        varying float vSolo;
        varying float vThreshold;
        varying float vDepthRank;
        varying float vFaultline;
        vec3 expressionPoint(vec3 point, float expression) {
          float side = point.x < 0.0 ? -1.0 : 1.0;
          if (expression < 0.5) {
            // C / Waterform: soft, flowing lateral contours.
            point.x += side * sin((point.y + 0.12) * 5.2) * 0.032;
            point.y += sin(point.x * 4.1) * 0.014;
            point.z += cos(point.y * 3.4) * 0.012;
          } else if (expression < 1.5) {
            // A / Architect: stepped planes and a restrained cheek/bridge ridge.
            float cheek = smoothstep(0.06, 0.52, abs(point.x)) *
              (1.0 - smoothstep(-0.48, 0.02, point.y));
            point.x += side * cheek * 0.052;
            float steppedY = floor(point.y * 34.0 + 0.5) / 34.0;
          point.y = mix(point.y, steppedY, 0.82);
          } else if (expression < 2.5) {
            // E / Forest Geometry: branching side contours, kept inside the silhouette.
            float temple = exp(-pow((point.y - 0.12) * 5.0, 2.0));
            float cheek = exp(-pow((point.y + 0.18) * 4.0, 2.0));
            point.x += side * (temple * 0.045 + cheek * 0.026);
            point.y += sin(point.x * 10.0) * 0.012 * smoothstep(0.02, 0.5, abs(point.x));
          } else {
            // F / Monument: broad upper plane and a quiet, squared lower contour.
            float jaw = 1.0 - smoothstep(-0.52, 0.12, point.y);
            point.x *= 1.0 - jaw * 0.13;
            point.x += side * jaw * 0.018;
            point.y += smoothstep(0.12, 0.62, point.y) * 0.018;
          }
          return point;
        }
        void main() {
          // A quiet radial signal crosses the dispersed field. Per-carrier thresholds
          // resolve the points in cohorts, so the face gathers rather than fades in.
          float localProgress = smoothstep(aThreshold * 0.62,
            min(1.0, aThreshold * 0.62 + 0.38), uIntroProgress);
          vec3 p = mix(aIntroScatter, position, localProgress);
          float scatterRadius = length(aIntroScatter.xy);
          float waveRadius = uIntroProgress * 2.0;
          float waveFront = exp(-abs(scatterRadius - waveRadius) * 7.0);
          float waveEnvelope = (1.0 - smoothstep(0.72, 1.0, uIntroProgress)) * (1.0 - localProgress);
          vec2 scatterDirection = normalize(aIntroScatter.xy + vec2(0.0001));
          p.xy += scatterDirection * waveFront * uIntroWaveStrength * waveEnvelope;
          p.z += waveFront * uIntroWaveStrength * 0.12 * waveEnvelope;
          vec3 currentForm = expressionPoint(p, uExpressionFrom);
          vec3 nextForm = expressionPoint(p, uExpressionTo);
          p = mix(p, mix(currentForm, nextForm, uExpressionBlend), uExpressionStrength);
          // Quantise a controlled share of the face's position field. This creates
          // deliberate stepped contours without changing the fixed-size point budget.
          if (uAliasEnabled > 0.5 && uAliasStrength > 0.0) {
            vec2 stepped = floor(p.xy / uAliasGrid + 0.5) * uAliasGrid;
            p.xy = mix(p.xy, stepped, uAliasStrength);
          }
          // A tiny spatial expansion creates actual breathing room between carriers.
          // It moves their centres; the fixed-size sprite itself is never enlarged.
          vec3 spacingOrigin = vec3(0.0, 0.05, 0.0);
          p = spacingOrigin + (p - spacingOrigin) * uParticleSpacingScale;

          // A controlled right-contour faultline appears only for a semantic error.
          // It is a temporary void in the existing field, not a second particle layer.
          float faultLineX = 0.48 + 0.018 * sin((p.y + 0.50) * 7.0);
          float faultSpan = smoothstep(-0.64, -0.52, p.y) *
            (1.0 - smoothstep(0.44, 0.58, p.y));
          float faultDistance = abs(p.x - faultLineX);
          vFaultline = (1.0 - smoothstep(uFaultlineHalfWidth,
            uFaultlineHalfWidth * 2.2, faultDistance)) * faultSpan;

          float zoneWeight = 0.72 + aZone * 0.035;
          float drift = sin(uTime * 0.72 + aPhase) * 0.008 * uTurbulence * uMotionScale;
          p.x += drift * (aZone < 2.0 ? 0.6 : 1.0);
          p.y += cos(uTime * 0.61 + aPhase * 1.17) * drift * 0.78;
          p.z += sin(length(position.xy) * 17.0 - uTime * 2.2 + aPhase) * uRipple * 0.013 * uMotionScale;
          p.xy *= 1.0 - uAttract * 0.007;
          // A beat draws the existing field inward; still/reduced-motion modes zero the warp.
          float audioInward = clamp(uAudioWarp * 0.035 * uMotionScale, 0.0, 0.035);
          p.xy *= 1.0 - audioInward;
          // Fingerprint-like curved contours modulate luminance only. They do not
          // change the canonical fixed-size point size or add another render pass.
          float ridgeTone = 1.0;
          if (uFingerprintEnabled > 0.5 && uFingerprintStrength > 0.0) {
            vec2 ridgePoint = vec2(p.x * 0.92, p.y - 0.05) -
              vec2(uFingerprintCenterX, uFingerprintCenterY);
            float ridgeAngle = atan(ridgePoint.y, ridgePoint.x);
            float ridgeRadius = length(ridgePoint);
            float ridgeCoordinate = ridgeRadius +
              0.045 * sin(ridgeAngle * 2.0) +
              0.018 * sin(ridgeAngle * 5.0);
            float ridgePattern = 0.5 + 0.5 * cos(ridgeCoordinate * uFingerprintSpacing * 6.2831853);
            ridgeTone = mix(1.0 - uFingerprintStrength * 0.42, 1.0, ridgePattern);
          }
          vec4 mv = modelViewMatrix * vec4(p, 1.0);
          gl_Position = projectionMatrix * mv;
          // Flat bitmap ink: geometry determines position, never ink weight.
          gl_PointSize = 3.0;
          vThreshold = aThreshold;
          vDepthRank = aDepthRank;
          vAlpha = 1.0;
          vZone = aZone;
          vSolo = aSolo;
        }
      `,
      fragmentShader: `
        uniform vec3 uColor;
        uniform float uOpacity;
        uniform float uDensity;
        uniform float uDepthFromRank;
        uniform float uDepthSteps;
        uniform float uFaultlineStrength;
        varying float vAlpha;
        varying float vZone;
        varying float vSolo;
        varying float vThreshold;
        varying float vDepthRank;
        varying float vFaultline;
        void main() {
          vec2 cell = floor(gl_PointCoord * 3.0);
            // The same seven-cell, solid asymmetric bitmap for every carrier.
            if ((cell.x == 0.0 && cell.y == 0.0) || (cell.x == 2.0 && cell.y == 2.0)) discard;
          if (vSolo < 0.5 && vThreshold > uDensity) discard;
          float fault = clamp(vFaultline * uFaultlineStrength, 0.0, 1.0);
          if (vSolo < 0.5 && fault > 0.62) discard;
          gl_FragColor = vec4(vec3(0.9333333), 1.0);
        }
      `,
      transparent: false, depthWrite: true, depthTest: true
    });
    const points = new THREE.Points(geometry, material);
    points.name = "MASTER_FACE_STIPPLE";
    points.renderOrder = 8;
    points.frustumCulled = false;
    return {
      points, geometry, material, count: samples.length, root: null,
      introStartedAt: null,
      swarm: { velocities, homePositions: positions.slice(), homeDepths, lastTime: null }
    };
  }

  function createDefault(THREE, count) {
    return buildFromSamples(THREE, defaultSamples(pointBudget(count)));
  }

  function profileFor(state) {
    const mode = String(state?.mode || state?.mood || "idle").toLowerCase();
    const table = profiles();
    return table[mode] || table.idle || IDLE_PROFILE;
  }

  function configure(values = {}) {
    for (const key of ["density", "ripple", "turbulence", "luminosity", "attract", "opacity"]) {
      if (values[key] !== undefined) overrides[key] = clamp(values[key], overrides[key] ?? 0.5, 0, key === "luminosity" ? 1.2 : 1);
    }
    window.dispatchEvent(new CustomEvent("master:stipple-configured", { detail: { ...overrides } }));
    return { ...overrides };
  }

  function dialAdjustments(state = {}) {
    const dials = window.MASTER_FACE_CONTRACT?.stipple?.dial_modulation || {};
    const defaults = window.MASTER_FACE_CONTRACT?.state || {};
    const adjustments = {};
    for (const [dial, weights] of Object.entries(dials)) {
      const fallback = Number(defaults[dial] ?? 0);
      const raw = state[dial];
      const value = raw == null || raw === "" ? fallback : clamp(raw, fallback, 0, 1);
      const delta = value - fallback;
      for (const [target, weight] of Object.entries(weights || {})) {
        const coefficient = Number(weight);
        if (Number.isFinite(coefficient)) adjustments[target] = (adjustments[target] || 0) + delta * coefficient;
      }
    }
    return adjustments;
  }

  function syncFromFaceState(system, state) {
    if (!system?.material || !state) return;
    const profile = { ...profileFor(state), ...overrides };
    const modulation = dialAdjustments(state);
    // Missing telemetry is not zero pressure. Keep the canonical profile unchanged
    // until a pressure reading exists; face events report pct on a 0..100 scale,
    // while normalized 0..1 values remain accepted for compatibility.
    const pressureValue = state.pressureFields?.pct;
    const pressureRaw = pressureValue == null ? null : Number(pressureValue);
    const pressure = pressureRaw == null || !Number.isFinite(pressureRaw)
      ? 0.5
      : pressureRaw > 1
        ? clamp(pressureRaw / 100, 0, 0, 1)
        : clamp(pressureRaw, 0, 0, 1);
    const entropy = clamp(state.pressureFields?.entropy ?? state.entropy ?? 0.18, 0.18, 0, 1);
    const mode = String(state.mode || state.mood || "idle").toLowerCase();
    const densityScale = clamp(window.MASTER_FACE_CONTRACT?.stipple?.density_scale, 0.45, 0.3, 1.0);
    const stillMode = window.MASTER_FACE_STATE?.isStillMode?.(mode) ?? mode === "idle";
    const motion = reducedMotionEnabled(state) || stillMode ? 0 : 1;
    const u = system.material.uniforms;
    const voids = voidConfiguration();
    u.uFaultlineHalfWidth.value = voids.faultline.halfWidth;
    u.uFaultlineStrength.value = faultlineStrengthForState(mode, voids.faultline);
    u.uDensity.value = clamp(
      (profile.density + (pressure - 0.5) * 0.24 + (modulation.density || 0)) * densityScale,
      profile.density * densityScale,
      0.08,
      0.98
    );
    u.uRipple.value = clamp(profile.ripple + (modulation.ripple || 0), 0, 0, 1) * motion;
    u.uTurbulence.value = clamp(profile.turbulence + entropy * 0.18 + (modulation.turbulence || 0), 0, 0, 1) * motion;
    u.uLuminosity.value = clamp(profile.luminosity + (modulation.luminosity || 0), 0.76, 0.2, 1.2);
    u.uAttract.value = clamp(profile.attract + (modulation.attract || 0), 0, 0, 1);
    u.uEntropy.value = entropy;
    u.uMotionScale.value = motion;
    const audioFreshness = clamp(1 - (performance.now() - audioUpdatedAt) / 180, 0, 0, 1);
    u.uAudioWarp.value = reducedMotionEnabled(state) || stillMode ? 0 : audioEnergy * audioFreshness;
    u.uOpacity.value = clamp(overrides.opacity, 0.74, 0.1, 1);
    if (swarmConfiguration().enabled === true) {
      // The particle material is pure white; visual identity does not inherit mood palettes.
      u.uColor.value.setRGB(1, 1, 1);
    } else {
      const cs = getComputedStyle(document.body);
      const rgb = ["--mood-r", "--mood-g", "--mood-b"].map((key) => Number.parseFloat(cs.getPropertyValue(key)));
      if (rgb.every(Number.isFinite)) u.uColor.value.setRGB(rgb[0] / 255, rgb[1] / 255, rgb[2] / 255);
    }
  }

  function swarmConfiguration() {
    return window.MASTER_FACE_CONTRACT?.swarm || {};
  }

  function canonicalSwarmMode(state = {}) {
    const mode = String(state.mode || state.mood || "idle").toLowerCase();
    if (mode === "thinking") return "thinking";
    if (["attentive", "listening", "working", "speaking", "ready"].includes(mode)) return "attentive";
    return "idle";
  }

  function modeMultipliersFor(state = {}) {
    const modes = swarmConfiguration().mode_multipliers || {};
    return modes[canonicalSwarmMode(state)] || modes.idle || { eyes: 1, core: 1, noise: 0 };
  }

  function glyphForDepth(rank) {
    const ramp = swarmConfiguration().glyph_ramp;
    if (!Array.isArray(ramp) || !ramp.length) return "-";
    const value = clamp(rank, 0.5, 0, 1);
    return ramp[Math.floor(value * (ramp.length - 1) + 0.5)];
  }

  // CPU integration mirrors Master::Face::Swarm. Snapshot positions before
  // neighbor forces so a particle's result never depends on iteration order.
  function updateSwarm(system, state = {}, dt = 1 / 60, timeSeconds = 0) {
    const config = swarmConfiguration();
    const mode = String(state.mode || state.mood || "idle").toLowerCase();
    const stillMode = window.MASTER_FACE_STATE?.isStillMode?.(mode) ?? mode === "idle";
    if (config.enabled !== true || reducedMotionEnabled(state) || stillMode || !system?.swarm) return false;
    const field = config.target_field;
    const attribute = system.geometry?.attributes?.position;
    const depthAttribute = system.geometry?.attributes?.aDepthRank;
    if (!field?.head || !field?.eyes || !field?.mouth || !attribute?.array || !depthAttribute?.array) return false;
    const delta = clamp(dt, 0, 0, 0.05);
    if (!(delta > 0)) return false;

    const positions = attribute.array;
    const source = positions.slice();
    const velocities = system.swarm.velocities;
    const forces = new Float32Array(source.length);
    const head = field.head;
    const center = head.center.map(Number);
    const scale = head.scale.map((value) => Math.max(0.001, Math.abs(Number(value))));
    const softness = Math.max(0.001, Number(field.softness) || 0.72);
    const multipliers = modeMultipliersFor(state);
    const contract = window.MASTER_FACE_CONTRACT || {};

    const force = contract.stipple_force?.[mode] || contract.stipple_force?.idle || "none";
    const residualActive = force === "residual";
    const fragmentActive = force === "fragment";
    const fragmentStrength = Math.max(0, Number(config.fragment_strength) || 0);
    const targetAttraction = fragmentActive ? 0.24 : 1.0;
    const residual = config.residual || {};
    const residualFraction = clamp(residual.fraction, 0.18, 0, 1);
    const residualStrength = Math.max(0, Number(residual.strength) || 0);
    const homePositions = system.swarm.homePositions;
    const noise = Math.max(0, Number(config.noise_scale) || 0) * (Number(multipliers.noise) || 0);
    const cohesionRadius = Math.max(0, Number(config.cohesion_radius) || 0);
    const separationRadius = Math.max(0, Number(config.separation_radius) || 0);
    const cohesionSquared = cohesionRadius * cohesionRadius;
    const separationSquared = separationRadius * separationRadius;
    const eyes = Object.values(field.eyes);
    const count = Math.floor(source.length / 3);
    const push = (offset, x, y, z) => {
      forces[offset] += x;
      forces[offset + 1] += y;
      forces[offset + 2] += z;
    };

    for (let i = 0; i < count; i += 1) {
      const offset = i * 3;
      const x = source[offset], y = source[offset + 1], z = source[offset + 2];
      const dx = (center[0] - x) / scale[0];
      const dy = (center[1] - y) / scale[1];
      const dz = (center[2] - z) / scale[2];
      const dist = Math.sqrt(dx * dx + dy * dy + dz * dz) + 1e-5;
      const falloff = Math.exp(-(dist * dist) / softness);
      const coreWeight = Number(head.weight ?? 1) * Number(multipliers.core ?? 1) * targetAttraction;
      push(offset, coreWeight * falloff * (center[0] - x), coreWeight * falloff * (center[1] - y), coreWeight * falloff * (center[2] - z));

      for (const eye of eyes) {
        const point = eye.pos;
        const ex = Number(point[0]) - x, ey = Number(point[1]) - y, ez = Number(point[2]) - z;
        const d = Math.sqrt(ex * ex + ey * ey + ez * ez) + 1e-5;
        const radius = Math.max(0.001, Number(eye.radius) || 0.17);
        const factor = Number(eye.weight ?? 1) * Number(multipliers.eyes ?? 1) *
          Math.exp(-Math.pow(d / radius, 2)) * targetAttraction;
        push(offset, factor * ex, factor * ey, factor * ez);
      }

      const mouth = field.mouth;
      const mx = Number(mouth.pos[0]) - x, my = Number(mouth.pos[1]) - y, mz = Number(mouth.pos[2]) - z;
      const mouthDistance = Math.sqrt(mx * mx + my * my + mz * mz) + 1e-5;
      const mouthRadius = Math.max(0.001, Number(mouth.radius) || 0.34);
      const mouthFactor = Number(mouth.weight ?? 1) * Math.exp(-Math.pow(mouthDistance / mouthRadius, 2)) * targetAttraction;
      push(offset, mouthFactor * mx, mouthFactor * my, mouthFactor * mz);

      if (fragmentActive && fragmentStrength > 0) {
        const rx = x - center[0], ry = y - center[1], rz = z - center[2];
        const radialDistance = Math.sqrt(rx * rx + ry * ry + rz * rz) + 1e-5;
        const envelope = 0.65 + (1.0 - falloff) * 0.35;
        const strength = fragmentStrength * envelope;
        push(offset, (rx / radialDistance) * strength,
          (ry / radialDistance) * strength, (rz / radialDistance) * strength);
      }

      let cohesionX = 0, cohesionY = 0, cohesionZ = 0, neighbors = 0;
      for (let j = 0; j < count; j += 1) {
        if (i === j) continue;
        const jOffset = j * 3;
        const ox = source[jOffset] - x, oy = source[jOffset + 1] - y, oz = source[jOffset + 2] - z;
        const distanceSquared = ox * ox + oy * oy + oz * oz;
        if (cohesionSquared > 0 && distanceSquared < cohesionSquared) {
          cohesionX += ox; cohesionY += oy; cohesionZ += oz; neighbors += 1;
        }
        if (separationSquared > 0 && distanceSquared > 1e-8 && distanceSquared < separationSquared) {
          const distance = Math.sqrt(distanceSquared);
          const factor = (Number(config.separation_strength) || 0) * (1 - distance / separationRadius) / distance;
          push(offset, -ox * factor, -oy * factor, -oz * factor);
        }
      }
      if (neighbors > 0) {
        const factor = (Number(config.cohesion_strength) || 0) / neighbors;
        push(offset, cohesionX * factor, cohesionY * factor, cohesionZ * factor);
      }
      // Residual is a stable identity tether, not another particle pool: a
      // deterministic subset resists complete absorption into the collective.
      if (residualActive && homePositions?.length >= offset + 3 && rand(i, 97.3) < residualFraction) {
        push(
          offset,
          (homePositions[offset] - x) * residualStrength,
          (homePositions[offset + 1] - y) * residualStrength,
          (homePositions[offset + 2] - z) * residualStrength
        );
      }
      const phase = (i + 1) * 12.9898 + (Number(timeSeconds) || 0) * 1.71;
      push(offset, Math.sin(phase) * noise * 0.5, Math.sin(phase * 1.31) * noise * 0.5, Math.cos(phase * 0.73) * noise * 0.5);
    }

    const damping = clamp(config.damping, 0.86, 0, 1);
    const low = center.map((value, index) => value - scale[index] * 1.25);
    const high = center.map((value, index) => value + scale[index] * 1.25);
    for (let i = 0; i < count; i += 1) {
      const offset = i * 3;
      for (let axis = 0; axis < 3; axis += 1) {
        velocities[offset + axis] = (velocities[offset + axis] + forces[offset + axis] * delta) * damping;
        positions[offset + axis] = Math.max(low[axis], Math.min(high[axis], source[offset + axis] + velocities[offset + axis]));
      }
      depthAttribute.array[i] = clamp(0.5 + positions[offset + 2] * 0.5, 0.5, 0, 1);
    }
    attribute.needsUpdate = true;
    depthAttribute.needsUpdate = true;
    return true;
  }

  function tick(system, state, timeSeconds) {
    if (!system?.material) return;
    const time = Number(timeSeconds) || 0;
    if (system.introStartedAt == null) system.introStartedAt = time;
    const reducedMotion = reducedMotionEnabled(state);
    const durationMs = clamp(window.MASTER_FACE_CONTRACT?.stipple?.intro_duration_ms, 5200, 400, 8000);
    const elapsed = Math.max(0, time - system.introStartedAt);
    const rawProgress = reducedMotion ? 1 : clamp(elapsed / (durationMs / 1000), 1, 0, 1);
    const introProgress = rawProgress * rawProgress * (3 - 2 * rawProgress);
    system.material.uniforms.uIntroProgress.value = introProgress;
    const previous = system.swarm?.lastTime;
    const delta = previous == null ? 1 / 60 : clamp(time - previous, 0, 0, 0.05);
    if (system.swarm) system.swarm.lastTime = time;
    system.material.uniforms.uTime.value = reducedMotion ? 0 : time;
    updateExpressions(system, time, reducedMotion);
    updateSwarm(system, state, delta, time);
    syncFromFaceState(system, state);
  }

  // Three.js scene roots may be Group, Object3D, or another container. Detect
  // the face by its point child, not an exact parent type label.
  function hasFacePoints(node) {
    return Array.isArray(node?.children) && node.children.some((child) =>
      child?.isPoints === true || child?.type === "Points"
    );
  }

  function isFaceScene(scene) {
    return Array.isArray(scene?.children) && scene.children.some(hasFacePoints);
  }

  async function install() {
    if (!enabled || wrappedRenderer || installing) return;
    const face = window.MASTER_FACE;
    const renderer = face?.renderer;
    const modulePath = window.MASTER_ASSET_PATHS?.threeModule;
    if (!renderer || typeof renderer.render !== "function" || !modulePath) return;
    let THREE;
    installing = true;
    try {
      if (preview) THREE = await import(new URL(modulePath, document.baseURI).href);
    } catch (error) {
      window.MASTER_LOG?.warn?.("face_stipple:three_import_failed", error);
      return;
    } finally {
      installing = false;
    }
    if (wrappedRenderer || window.MASTER_FACE?.renderer !== renderer) return;

    const previousRender = renderer.render;
    originalRender = previousRender;
    wrappedRenderer = renderer;
    rendererCanvas = renderer.domElement || null;
    rendererCanvas?.addEventListener?.("webglcontextlost", onContextLost, false);
    rendererCanvas?.addEventListener?.("webglcontextrestored", onContextRestored, false);
    document.addEventListener?.("visibilitychange", onVisibilityChange, false);
    renderWrapper = function(scene, camera, ...rest) {
      const now = performance.now();
      if (lastFrameAt > 0) {
        lastRenderIntervalMs = Math.max(0, now - lastFrameAt);
        if (lastRenderIntervalMs > 0) {
          frameIntervals.push(lastRenderIntervalMs);
          if (frameIntervals.length > FRAME_SAMPLE_LIMIT) frameIntervals.shift();
        }
      }
      lastFrameAt = now;
      renderedFrames += 1;
      if (!active && isFaceScene(scene)) {
        const root = scene.children.find(hasFacePoints);
        const facePoints = root?.children?.find((child) => child?.type === "Points");
        if (preview) {
          const sampled = samplesFromFaceGeometry(facePoints, pointBudget());
          active = buildFromSamples(THREE, sampled || defaultSamples(pointBudget()));
          active.root = root || scene;
          active.root.add(active.points);
        } else {
          // Expression state uses the primary uniforms; no second geometry.
          active = { root: root || scene, material: facePoints?.material, count: 0 };
        }
        active.primary = facePoints;
        window.__MASTER_STIPPLE__ = active;
      }
      if (active && (active.root === scene || active.root?.parent === scene)) {
        const state = currentFaceState();
        const time = performance.now() * 0.001;
        syncVisibility();
        if (active.points?.visible) tick(active, state, time);
        else updateExpressions(active, time, reducedMotionEnabled(state));
      }
      return previousRender.call(this, scene, camera, ...rest);
    };
    renderer.render = renderWrapper;
  }

  function syncVisibility() {
    if (!active?.points) return;
    const subject = document.documentElement?.dataset?.faceSubject || "face";
    const showPreview = preview && subject === "face" && !document.hidden && contextState !== "lost";
    active.points.visible = showPreview;
    if (active.primary) active.primary.visible = !showPreview;
  }

  function onContextLost(event) {
    // Context restoration is browser-controlled; cancellation asks the browser
    // to attempt restoration instead of treating this layer as permanently lost.
    event?.preventDefault?.();
    contextState = "lost";
    if (active?.points) active.points.visible = false;
    window.dispatchEvent?.(new CustomEvent("master:stipple-context", { detail: { state: "lost" } }));
  }

  function onContextRestored() {
    contextState = "ready";
    syncVisibility();
    window.dispatchEvent?.(new CustomEvent("master:stipple-context", { detail: { state: "restored" } }));
  }

  function onVisibilityChange() {
    syncVisibility();
  }

  function uninstall() {
    const wasInstalled = Boolean(wrappedRenderer);
    if (wrappedRenderer && renderWrapper && wrappedRenderer.render === renderWrapper && originalRender) {
      wrappedRenderer.render = originalRender;
    }
    rendererCanvas?.removeEventListener?.("webglcontextlost", onContextLost, false);
    rendererCanvas?.removeEventListener?.("webglcontextrestored", onContextRestored, false);
    document.removeEventListener?.("visibilitychange", onVisibilityChange, false);
    if (active?.primary) active.primary.visible = true;
    if (active?.root && active.points) active.root.remove?.(active.points);
    active?.geometry?.dispose?.();
    if (active?.points) active.material?.dispose?.();
    if (window.__MASTER_STIPPLE__ === active) delete window.__MASTER_STIPPLE__;
    active = null;
    wrappedRenderer = null;
    originalRender = null;
    renderWrapper = null;
    rendererCanvas = null;
    renderedFrames = 0;
    lastFrameAt = 0;
    lastRenderIntervalMs = null;
    frameIntervals.length = 0;
    contextState = "ready";
    return wasInstalled;
  }

  function snapshot(targetSystem = active) {
    const state = currentFaceState();
    const system = targetSystem && typeof targetSystem === "object" ? targetSystem : null;
    const uniforms = system?.material?.uniforms || {};
    const primaryUniforms = window.MASTER_FACE?.faceMat?.uniforms || null;
    const expressionNames = ["uExpressionFrom", "uExpressionTo", "uExpressionBlend", "uExpressionStrength"];
    const intervals = frameIntervals.filter((value) => Number.isFinite(value) && value > 0).sort((a, b) => a - b);
    const percentile = (fraction) => {
      if (!intervals.length) return null;
      const index = Math.min(intervals.length - 1, Math.max(0, Math.ceil(fraction * intervals.length) - 1));
      return Number(intervals[index].toFixed(2));
    };
    const meanInterval = intervals.length
      ? Number((intervals.reduce((sum, value) => sum + value, 0) / intervals.length).toFixed(2))
      : null;
    const uniformValue = (table, name) => {
      const raw = table?.[name]?.value;
      return Number.isFinite(Number(raw)) ? Number(raw) : null;
    };
    const value = (name) => uniformValue(uniforms, name);
    const primaryValues = Object.fromEntries(expressionNames.map((name) => [name, uniformValue(primaryUniforms, name)]));
    const primaryAvailable = expressionNames.every((name) => primaryValues[name] !== null);
    const expressionConfig = expressionConfiguration();
    const subjectForm = String(document.documentElement?.dataset?.faceSubject || "face").toLowerCase();
    const subjectSuppressed = subjectForm !== "face";
    const expressionIndexName = (raw) => {
      if (raw == null) return null;
      const index = Number(raw);
      return Number.isInteger(index) ? expressionConfig.order[index] || null : null;
    };
    const expressionFrom = value("uExpressionFrom");
    const expressionTo = value("uExpressionTo");
    const expressionBlend = value("uExpressionBlend");
    const expressionFromName = expressionIndexName(expressionFrom);
    const expressionToName = expressionIndexName(expressionTo);
    const primarySynchronized = primaryAvailable && expressionNames.every((name) => {
      const current = value(name);
      return current !== null && Math.abs(current - primaryValues[name]) <= 0.000001;
    });
    const mode = String(state.mode || state.mood || "idle").toLowerCase();
    const faceContract = window.MASTER_FACE_CONTRACT || {};
    const force = faceContract.stipple_force?.[mode] || faceContract.stipple_force?.idle || "none";
    const stillMode = window.MASTER_FACE_STATE?.isStillMode?.(mode) ?? mode === "idle";
    const motionSuppressed = reducedMotionEnabled(state) || stillMode;
    const residual = swarmConfiguration().residual || {};
    const residualFraction = clamp(residual.fraction, 0.18, 0, 1);
    const residualStrength = Math.max(0, Number(residual.strength) || 0);
    const residualRetained = force === "residual" && residualStrength > 0;
    const residualActive = residualRetained && !motionSuppressed;
    const carrierCount = Math.max(0, Math.floor(Number(system?.count) || 0));
    let residualCarrierCount = 0;
    if (residualRetained) {
      for (let index = 0; index < carrierCount; index += 1) {
        if (rand(index, 97.3) < residualFraction) residualCarrierCount += 1;
      }
    }
    const dialNames = Object.keys(faceContract.stipple?.dial_modulation || {});
    const dialInputs = Object.fromEntries(dialNames.map((name) => {
      const raw = state[name];
      const value = raw == null || raw === "" ? null : Number(raw);
      return [name, Number.isFinite(value) ? value : null];
    }));
    return {
      enabled,
      swarmEnabled: swarmConfiguration().enabled === true,
      swarmMode: canonicalSwarmMode(state),
      installing,
      installed: Boolean(wrappedRenderer && renderWrapper && wrappedRenderer.render === renderWrapper),
      visible: Boolean(system?.points?.visible && !document.hidden && contextState !== "lost"),
      hidden: Boolean(document.hidden),
      context: contextState,
      reducedMotion: reducedMotionEnabled(state),
      mode,
      semantic: {
        force,
        stillMode,
        dialInputs,
        dialAdjustments: dialAdjustments(state),
        residual: {
          active: residualActive,
          retained: residualRetained,
          configuredFraction: residualFraction,
          strength: residualStrength,
          carrierCount,
          selectedCarriers: residualCarrierCount,
          selectedFraction: carrierCount > 0 ? Number((residualCarrierCount / carrierCount).toFixed(4)) : null
        }
      },
      pointCount: carrierCount,
      pointCeiling: pointBudget(),
      rendererCalls: renderedFrames,
      lastRenderIntervalMs,
      renderTiming: {
        sampleCount: intervals.length,
        meanRenderIntervalMs: meanInterval,
        p50RenderIntervalMs: percentile(0.50),
        p95RenderIntervalMs: percentile(0.95),
        approximateRenderCallsPerSecond: lastRenderIntervalMs > 0
          ? Number((1000 / lastRenderIntervalMs).toFixed(1)) : null
      },
      expression: {
        name: system?.expressionName || null,
        currentName: expressionBlend >= 0.5 ? expressionToName : expressionFromName,
        fromName: expressionFromName,
        toName: expressionToName,
        from: expressionFrom,
        to: expressionTo,
        blend: expressionBlend,
        transitioning: expressionBlend > 0 && expressionBlend < 1,
        subjectForm,
        subjectSuppressed,
        order: expressionConfig.order,
        minIntervalMs: expressionConfig.minInterval,
        maxIntervalMs: expressionConfig.maxInterval,
        transitionMs: expressionConfig.transition,
        strength: value("uExpressionStrength"),
        primaryAvailable,
        primarySynchronized,
        primary: primaryValues
      },
      uniforms: {
        density: value("uDensity"), ripple: value("uRipple"), turbulence: value("uTurbulence"),
        luminosity: value("uLuminosity"), attract: value("uAttract"), opacity: value("uOpacity"),
        time: value("uTime"), audioWarp: value("uAudioWarp"),
        depthReferenceDistance: value("uDepthReferenceDistance"),
        depthScaleMin: value("uDepthScaleMin"),
        depthScaleMax: value("uDepthScaleMax")
      }
    };
  }

  function mount(scene, THREE, state, count) {
    if (!scene || !THREE) return null;
    const system = createDefault(THREE, count);
    scene.add(system.points);
    tick(system, state || {}, performance.now() * 0.001);
    return system;
  }

  function applyPalette(system, palette = {}) {
    const target = system?.material?.uniforms?.uColor?.value;
    if (!target) return false;
    if (swarmConfiguration().enabled === true) {
      // The locked swarm identity stays pure white even when app chrome changes palette.
      target.setRGB(1, 1, 1);
      return false;
    }
    const color = String(palette.accent || palette.color || "").trim();
    if (!color) return false;
    target.set(color);
    return true;
  }

  window.MASTER_FACE_STIPPLE = Object.freeze({
    createDefault, defaultSamples, buildFromSamples, selectSoloMark, mount, configure, syncFromFaceState, tick, updateExpressions, updateSwarm,
    particleSpacingScale, voidConfiguration, faultlineStrengthForState,
    glyphForDepth, pointBudget, canonicalSwarmMode, modeMultipliersFor, applyPalette,
    get profiles() { return profiles(); },
    get system() { return active; },
    get enabled() { return enabled; },
    install, uninstall, snapshot, isFaceScene
  });

  window.addEventListener("master:face-ready", install);
  if (document.body?.classList.contains("face-ready") || window.MASTER_FACE?.renderer) install();
})();
