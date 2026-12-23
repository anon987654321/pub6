# Particle visual identity acceptance (proposal 5.1)

Source contracts: `RAILS/test/particle_identity_contract_test.rb`,
`RAILS/test/dating_splash_motion_contract_test.rb`.
This checklist is **rendered** evidence only.

## MASTER face (`RAILS/master`)

- [ ] Default: hard-edged stipple, white ground `#FFFFFF`, legible head with eyes and mouth
- [ ] No blur, glow, or soft bloom on particles
- [ ] Motion on: gentle breath / bounded turn only when interaction or pending work
- [ ] `prefers-reduced-motion`: head holds; only subtle breath/speech if any
- [ ] Settings → Motion off: field still
- [ ] Hidden tab: drawing stops (no continuous work)

## Amber mannequin

- [ ] Continuous full-body stipple (no segmented visor/panels)
- [ ] Dressed: limbs under garments not double-drawn as ornament
- [ ] `prefers-reduced-motion`: no yaw/breath animation; still readable figure
- [ ] Pause control works when motion is allowed

## Brgen dating splash (non-particle, MOTION only)

- [ ] Default: heart mark readable on dark stage
- [ ] `prefers-reduced-motion`: trail frozen (`--heart-trail-duration: 0s`)
- [ ] No soft blur on the heart contour

## Cross-surface acceptance (2026-12-23 council)

- [ ] Compare all four surfaces at identical viewport and device pixel ratio; preserve crisp monochrome stipple and deterministic identity.
- [ ] Verify reduced motion freezes every particle field and hidden surfaces stop scheduling frames.
- [ ] Compare frame time and CPU before and after any shared primitive extraction; reject regressions.
- [ ] MASTER: distinguish real listening, pending work and speech; preserve approved geometry.
- [ ] Amber: verify hands, feet, short sleeves, dresses and accessories against garment landmarks at mobile and desktop widths.
- [ ] Amber: selection remains stable during idle, speech and recommendation dismissal.
- [ ] Playlist: verify silence, pause, track change, transient response and unavailable audio analysis; never fabricate signal.
- [ ] Dating: retain profile access and consent; any new particle form must not imply attraction or another person's presence.
- [ ] Compare candidate screenshots and motion recordings against baseline; reject inferior variants.
- [ ] Keep application-specific geometry; extract only demonstrated duplicate primitives.

## Sign-off

| Surface | Date | Result | Notes |
|---------|------|--------|-------|
| MASTER face | | | |
| Amber mannequin | | | |
| Dating splash | | | |
| Playlist visualizer | | | |
| Cross-surface comparison | | | |
