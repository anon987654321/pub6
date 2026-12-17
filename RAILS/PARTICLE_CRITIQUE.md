# MASTER /fix council — RAILS particle design system

Date: 2026-12-17
Scope: RAILS/** particle / stipple surfaces against REINISCH, PARTICLE_IDENTITY, MOTION, TRUTHFUL_INTERFACE
Constitution: main at v1.6.10; particle expansion ready as v1.6.11 (operator apply)

## Surfaces reviewed

### RAILS/master face — PASS
- Files: `RAILS/master/particles.js`, `index.html`
- Fixed count 3800; hard-edged pixel-aligned stipple (Canvas2D fillRect + WebGL POINTS)
- Ground `#080808`; monochrome carriers; deterministic seeds; no blur/glow/noise
- One persistent field; shared geometry for WebGL and Canvas2D
- Motion: `prefers-reduced-motion` holds head (breath/speech only); Motion control stops all; 32 ms active / 83 ms rest; stops when hidden
- Signal/aperture from real pending work; breathing from mic/speech; no fabricated boot loop
- Lineage documented (December 6 geometry `e4f278d`, Joey Reinisch / Pluribus)

### RAILS/amber mannequin — PASS
- File: `RAILS/amber/app/javascript/controllers/mannequin_controller.js`
- Continuous full-body field: 1600 body + 2×(420 arm + 680 leg) = **3800** points
- Hard-edged fillRect stipple; deterministic seed; coherent compression wave (no frame-random)
- Reduced-motion: phase held at 0, toggle hidden, swiper speed 0
- 83 ms tick; IntersectionObserver + visibility; pause on carousel focus
- Dialect: fill colour from CSS (product ground); no glow/ornament
- PR #103 continuous-field claim confirmed in source

### Brgen radio / dating visualizers — N/A
- No particle/stipple implementation under `RAILS/brgen`
- When particle visualizers are introduced, PARTICLE_IDENTITY applies

### RAILS/__shared
- No shared particle renderer (product-local geometry under ONE_OWNER)
- Reduced-motion patterns present

## Constitution patch (not yet on remote)

Connector cannot create branches (`Reference update failed`) and full-file
writes of `MASTER/constitution.yml` (~63 KB) are unreliable through this path.

Operator apply from the session artifacts:
- `constitution_v1.6.11.yml`
- `constitution_v1.6.11.patch` (72-line unified diff)

```
git checkout main && git pull
git apply constitution_v1.6.11.patch
git add MASTER/constitution.yml
git commit -m "constitution: codify shared particle design system (v1.6.11)"
git push origin main
```

## Code changes this pass

None required. MASTER face and Amber mannequin already satisfy the plateaued grammar.

## Residual

- Land constitution v1.6.11
- Brgen: adopt particle grammar only when visualizers are built
- Live rendered acceptance remains operator/browser evidence
- Full non-particle RAILS /fix is separate scope

## Verdict

Particle design direction is implemented and consistent on the two living surfaces.
Constitution codification is the remaining gate; source is ready.
