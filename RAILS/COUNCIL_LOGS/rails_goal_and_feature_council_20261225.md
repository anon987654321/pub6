# RAILS goal-and-feature council critique — 2026-12-25

- Kind: single-model advisory critique by the attended session (one model, distinct_models 1); no independent deliberation. Standard set by the operator: aggressive and brutal, semantic and perceptual, judged by goals and features rather than by file chunks, against an ultra-minimal, ultra-perfectionist bar for UI, UX, layout, graphic design and typography.
- Why this shape: a chunk-by-chunk `/fix RAILS/__shared` run read twelve and sixteen files at a time. It found one real defect in two chunks (below) and would have needed about 58 chunks for one tree. Goals find more, faster, because they ask what the product is for.
- Goals judged are the ones `RAILS/OPERATOR.md` states: "fast first render, reliable core journeys, mobile interaction, accessibility and real commerce attribution", measured before adding infrastructure.
- Evidence: live measurements on 2026-12-25 at a 390 px phone width (curl timings and sizes; headless Chrome computed styles), renders from the three ledgers of the same day, and the code behind each claim.

## 1. Fast first render — verdict: sound shape, three real leaks (two fixed)

Measured, gzip on the wire: brgen 24.7 KB HTML, 59.6 KB CSS, 467 ms to first byte; bsdports 13.5 KB HTML, 17.8 KB CSS, 254 ms; amber 26.7 KB HTML, 32.7 KB CSS, 330 ms typical but 1.0 s and 1.6 s on two of five requests; master 16 KB HTML, `no-store`. One stylesheet and a small Turbo and Stimulus set per app is the right shape. Leaks:
- **Fingerprinted assets were cached for one hour.** The baseline comment claimed Propshaft sets immutable caching itself; the live header said `public, max-age=3600` on `application-82bef39a.css`. Propshaft's digest is eight characters and Rails' static handler only recognises a long digest. Fixed: `Shared::ImmutableAssets` gives names that carry a digest a year, in front of the static handler; four tests; verified before the static handler in a production boot.
- **Amber's front page shipped 53 image tags, 16 distinct files, 912 KB, none deferred,** including a hidden mannequin stage and off-screen look slides. Fixed: shipped garment pictures load lazily, with an eager option for a caller above the fold.
- **Open: amber's time to first byte varies 0.33 to 1.6 s.** Not diagnosed; needs a server timing trace, and vm23 runs at 8 to 11% free memory.

## 2. Reliable core journeys — verdict: the code is better than the platform under it

Defects found by this review and the sessions before it, all fixed: the feed showed a post's stored HTML as text (`<p>Yo</p>` live); a link prefetch or crawler counted a view, a click or a read; a post could name unlimited people and notify them all in one save (now twenty); the master release health check rejected healthy releases. The platform is the risk: the resource guard shed bsdports at least six times in one day at 8 to 18% free memory, and a flood of TLS handshakes from many addresses adds load. No code change makes bsdports reliable on a box this small; more memory or swap does.

## 3. Mobile interaction — verdict: good bones, loose edges

The camera now sits on the closed composer in amber and brgen. Tap targets under 44 px: amber 13 of 102 (a 17 by 24 px timestamp link is below the 24 px minimum), brgen 3 of 136, bsdports 3 of 22 (the RSS link is 20 px tall). Most are inline text links; the timestamp and the footer contact link are not.

## 4. Accessibility — verdict: structure sound, contrast unmeasured

Present and correct: `lang`, the viewport meta, a skip link on every app, no horizontal overflow at 390 px on any app, one h1 per page, form labels. Not measured: contrast of body and placeholder text, focus order, reduced-motion behaviour on the particle face. Those are evidence gaps, not passes.

## 5. Real commerce attribution — verdict: careful money handling, narrow proof

`S2sPostbackJob` converts minor units with integer arithmetic, sends each provider once, retries only on timeouts and 429 or 5xx, refuses a currency mismatch instead of inventing an exchange rate, and keeps the row queued when no provider is configured. `EndSubscriptionsJob` ends paid plans on account deletion. Gap: the ledger journal covers credits and entitlements only, by its own comment; payment providers and checkout remain on separate paths, so no single record proves a whole sale. Not exercised: a real postback against a provider.

## 6. The design bar — ultra-minimal, ultra-perfectionist typography

Measured type, rendered: master 2 sizes in Geist Mono; bsdports 5 sizes (12, 14, 16, 18, 32); brgen 7 (13.5 to 36, scaled by about 1.17); amber 7 (12, 14, 16, 18, 24, 32, 35.2). Line length 50 to 67 characters on every measured paragraph, line height 1.4 to 1.6. Brutal findings:
- Amber sets 106 elements at 14 px. Body text at 14 px is small for reading; 16 px is the floor the inputs already use.
- Amber carries two near-identical display sizes, 32 and 35.2 px, a 10% gap that reads as an error, not a scale step.
- bsdports sets its text in Arial and names a "JetBrainsMono Nerd Font" that is a local install, not a shipped font; its sister apps set Helvetica Neue Pro. One family of three products reads as two.
- brgen and amber keep seven sizes each; bsdports shows five are enough for a product of its size.
Not judged: weights and optical sizing beyond counting, rag, hyphenation, true contrast.

## Dispositions

Fixed and live or pending release: cache lifetime, amber image deferral, mention cap. Open for the operator or a next pass: amber body size and the 32 and 35.2 px pair; the bsdports typeface; the timestamp tap target; amber's first-byte variance; contrast measurement; the platform's memory.
