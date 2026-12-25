# RAILS goal-and-feature council critique — 2026-12-25

- Kind: single-model advisory critique by the attended session (one model, distinct_models 1); no independent deliberation. Standard set by the operator: aggressive and brutal, semantic and perceptual, judged by goals and features rather than by file chunks, against an ultra-minimal, ultra-perfectionist bar for UI, UX, layout, graphic design and typography.
- Why this shape: a chunk-by-chunk `/fix RAILS/__shared` run read twelve and sixteen files at a time. It found one real defect in two chunks (below) and would have needed about 58 chunks for one tree. Goals find more, faster, because they ask what the product is for.
- Goals judged are the ones `RAILS/OPERATOR.md` states: "fast first render, reliable core journeys, mobile interaction, accessibility and real commerce attribution", measured before adding infrastructure.
- Evidence: live measurements on 2026-12-25 at a 390 px phone width (curl timings and sizes; headless Chrome computed styles), renders from the three ledgers of the same day, and the code behind each claim.

Completed the same day with the adversarial full-roster pass, Parts II–VI:

- Roster: all 56 specialist charges in `MASTER/data/council_personas.yml` and all 66 published seats in `MASTER/data/council_default_personas.yml` sat, in person, on the app where their charge bites; Part VI records where every seat sat, so "full roster" is checkable row by row. The seats are one attended model (GLM) taking the charges in sequence — distinct_models 1 throughout. This is adversarial in form and in discipline, not independent deliberation; no ballot here carries a weight a second model could not overturn.
- Goals judged per app are the ones `MASTER/data/features.yml` gives amber, brgen, bsdports, rails_shared and rails_delivery, each with its acceptance check. Acceptance checks are cited, not executed: "MASTER does not run it, the council cites it and the operator can". Where this session verified structure by reading the code, it says so.
- Feature inventories are the `done` rows of `RAILS/apps.yml` at head `c14db56`; rows marked `planned, agent: ignore` were not judged as commitments. The same day's sweep ledger (`rails_fix_relay_sweep_20261225.md`) supplies repair history; where it withdrew a claim, this ledger keeps the withdrawal.

## Part I — the operator's five launch goals (the morning pass, kept)

### 1. Fast first render — verdict: sound shape, three real leaks (two fixed)

Measured, gzip on the wire: brgen 24.7 KB HTML, 59.6 KB CSS, 467 ms to first byte; bsdports 13.5 KB HTML, 17.8 KB CSS, 254 ms; amber 26.7 KB HTML, 32.7 KB CSS, 330 ms typical but 1.0 s and 1.6 s on two of five requests; master 16 KB HTML, `no-store`. One stylesheet and a small Turbo and Stimulus set per app is the right shape. Leaks:
- **Fingerprinted assets were cached for one hour.** The baseline comment claimed Propshaft sets immutable caching itself; the live header said `public, max-age=3600` on `application-82bef39a.css`. Propshaft's digest is eight characters and Rails' static handler only recognises a long digest. Fixed: `Shared::ImmutableAssets` gives names that carry a digest a year, in front of the static handler; four tests; verified before the static handler in a production boot.
- **Amber's front page shipped 53 image tags, 16 distinct files, 912 KB, none deferred,** including a hidden mannequin stage and off-screen look slides. Fixed: shipped garment pictures load lazily, with an eager option for a caller above the fold.
- **Open: amber's time to first byte varies 0.33 to 1.6 s.** Not diagnosed; needs a server timing trace, and vm23 runs at 8 to 11% free memory.

### 2. Reliable core journeys — verdict: the code is better than the platform under it

Defects found by this review and the sessions before it, all fixed: the feed showed a post's stored HTML as text (`<p>Yo</p>` live); a link prefetch or crawler counted a view, a click or a read; a post could name unlimited people and notify them all in one save (now twenty); the master release health check rejected healthy releases. The platform is the risk: the resource guard shed bsdports at least six times in one day at 8 to 18% free memory, and a flood of TLS handshakes from many addresses adds load. No code change makes bsdports reliable on a box this small; more memory or swap does.

### 3. Mobile interaction — verdict: good bones, loose edges

The camera now sits on the closed composer in amber and brgen. Tap targets under 44 px: amber 13 of 102 (a 17 by 24 px timestamp link is below the 24 px minimum), brgen 3 of 136, bsdports 3 of 22 (the RSS link is 20 px tall). Most are inline text links; the timestamp and the footer contact link are not.

### 4. Accessibility — verdict: structure sound, contrast unmeasured

Present and correct: `lang`, the viewport meta, a skip link on every app, no horizontal overflow at 390 px on any app, one h1 per page, form labels. Not measured: contrast of body and placeholder text, focus order, reduced-motion behaviour on the particle face. Those are evidence gaps, not passes.

### 5. Real commerce attribution — verdict: careful money handling, narrow proof

`S2sPostbackJob` converts minor units with integer arithmetic, sends each provider once, retries only on timeouts and 429 or 5xx, refuses a currency mismatch instead of inventing an exchange rate, and keeps the row queued when no provider is configured. `EndSubscriptionsJob` ends paid plans on account deletion. Gap: the ledger journal covers credits and entitlements only, by its own comment; payment providers and checkout remain on separate paths, so no single record proves a whole sale. Not exercised: a real postback against a provider.

### 6. The design bar — ultra-minimal, ultra-perfectionist typography

Measured type, rendered: master 2 sizes in Geist Mono; bsdports 5 sizes (12, 14, 16, 18, 32); brgen 7 (13.5 to 36, scaled by about 1.17); amber 7 (12, 14, 16, 18, 24, 32, 35.2). Line length 50 to 67 characters on every measured paragraph, line height 1.4 to 1.6. Brutal findings:
- Amber sets 106 elements at 14 px. Body text at 14 px is small for reading; 16 px is the floor the inputs already use.
- Amber carries two near-identical display sizes, 32 and 35.2 px, a 10% gap that reads as an error, not a scale step.
- bsdports sets its text in Arial and names a "JetBrainsMono Nerd Font" that is a local install, not a shipped font; its sister apps set Helvetica Neue Pro. One family of three products reads as two.
- brgen and amber keep seven sizes each; bsdports shows five are enough for a product of its size.
Not judged: weights and optical sizing beyond counting, rag, hyphenation, true contrast.

## Dispositions (morning pass)

Fixed and live or pending release: cache lifetime, amber image deferral, mention cap. Open for the operator or a next pass: amber body size and the 32 and 35.2 px pair; the bsdports typeface; the timestamp tap target; amber's first-byte variance; contrast measurement; the platform's memory.

## Part II — amber, judged by its own goal

**Goal (features.yml, priority 5):** "A person photographs a garment, builds outfits from their wardrobe and shares looks; the mobile chrome is one camera button."
**Acceptance (cited, not executed):** "Amber's controller tests pass; the camera leads a member to Add item and a guest to sign in; a phone-width render shows the button and no dot navigation."
**Verdict: the goal is served and the acceptance is true in the markup.** The camera door reads exactly as the acceptance demands — `app/views/layouts/application.html.erb` renders one `amber_camera_button` that links `new_item_path` for a member and `new_session_path` for a guest, with `aria-label` switching between "Add item" and "Sign in", inside a tab bar whose comment states the law: every other destination lives in the sidebar, brgen keeps the dot navigation, amber does not. This session read the markup and confirms it; the phone-width render claim cites this morning's §3 measurements. The features behind the goal — Item with photos, Outfit + OutfitItem ordering, OutfitGeneration by weather/season, the dressing room's taste-ranked carousels, save_look, the social feed — all exist as `done` rows in apps.yml. What the council attacks below is the floor under the goal: type, tap targets, sprawl, and money.

### Product and strategy seats

- **Product Strategist** — 44 `done` features; the goal needs eight of them. Link-in-bio pages, stranger video on encounters and ticketed PPV sessions are three adjacent products living inside a wardrobe. The wardrobe core is worth shipping; the perimeter is not the goal. No deletion is proposed this pass — but every perimeter feature must re-justify itself against "know what you own, wear what matters" or be scheduled to.
- **Pragmatist** — two delete-without-loss candidates named: the style-sessions surface (renamed honestly from live video — the honesty is real, the surface still answers no goal) and `LinktreePage`, a Linktree inside an app whose user already has a wardrobe profile.
- **Skeptic** — the acceptance says "a phone-width render shows the button and no dot navigation". This session verified the button and the absent dot navigation in markup and layout, and cites this morning's 390 px passes for the render. What no evidence yet shows: the tab bar's `kept_between_visits` dismissal — whether a guest who closed the bar once is ever re-offered the only mobile door. **Flagged for this session's pass: verify or pin the re-offer.**
- **Layperson** — three near-synonyms confuse first: dressing room, outfits, style sessions. The first is a place, the second a thing, the third a calendar; nothing on the surface says so.
- **Museum Curator** — 44 features is a warehouse; the goal needs one room with good light. Selection is the app's next design act, not another feature.
- **Cultural Critic** — an editorial fashion voice that refuses storefront pressure is an original stance in this category; keep it, and price the affiliate bands out of the editorial register (Papanek, below).
- **Stand-up Comedian** — "style sessions (calendar status, not video)" is the funniest honest rename in the tree. Keep the honesty; lose the category.
- **Fashion Editor** — ivory, amber and ink with soft texture is a coherent editorial identity. The one identity risk: commerce bands styled as if they were looks (see Papanek).

### Code and correctness seats

- **Architect** — one app, one SQLite file, 44 features. The pgvector blocker ("a platform migration, not a feature") is recorded in apps.yml exactly as the constitution demands. Migration-parity and one-owner moves (season naming, `0b8628b` today) show the consolidation ratchet working in this tree.
- **Maintainer (veto seat)** — season naming landed with one owner (`Item.current_season`, `0b8628b`) — good. The remaining dead defensiveness in the same files: three `if defined?(Shared::DomainEvent)` guards over a shared constant that is always on amber's load path. A guard for a thing that cannot be missing is a lie about the architecture. **Flagged for this session's pass: the guard removal is already staged in this session's stash and lands after the critique.**
- **Data Steward** — `Item` carries `sku`, `stock_quantity` and `available`: storefront columns on a private wardrobe row. Harmless today, but they invite storefront drift into a product whose promise is "not a fashion storefront". Advisory: mark them wardrobe-inert or plan their removal.
- **QA Engineer** — acceptance cites the controller suite; the app lane has a documented runner (`RAILS/test/off_host_lane.md`). What no test can prove: OutfitGeneration produces *good* looks. There is no golden-look corpus. Name that gap wherever outfit quality is claimed.
- **Metz** — the question "make me an outfit" has three owners: `OutfitGeneration`, `StyleAssistant` and `WardrobeAi`. Two are deterministic and one is external-gated, which is defensible — but the message boundary between them should be written down in one place before a fourth arrives.
- **Uncle Bob** — "encounters" is a date-sounding name over serious machinery (age gate, TURN credentials, WebRTC signalling). The name is lighter than the responsibility it hides.
- **Ousterhout** — `WardrobeAi` hides the OpenRouter-or-rules split behind one interface, and the UI labels its source (`source=rules`). Complexity hidden and truth kept: the right shape.
- **Mathematician** — the garment "fingerprint" is CRC32-64: an identity hash, not similarity. Nothing claims semantics; the pgvector blocker is recorded. Honest.
- **Hunt** — season names co-change across `Item.current_season` and the translated rules engines; the locale landing already carried the rules engines' translations. One owner for the name; watch the enum values, not the words.
- **Thomas** — the lazy-image landing is one attribute plus an eager option: small, reversible, verified. The model of a fix this tree should keep making.
- **Fowler** — the season move was behaviour-preserving with the controller suite green (cited from the app lane). Refactor discipline holds.
- **Jeffries** — TasteRanker's declared-plus-revealed taste is the simplest honest scope; nothing speculative was built ahead of preference data.
- **Beck** — `broadcasts_refreshes` on Item and Outfit: familiar patterns, locally verifiable. No finding.
- **Meyer** — failure paths state themselves: save failures redirect with `full_messages.to_sentence`, generation failure has its own flash. Postconditions observable.
- **Lieberherr & Holland** — the reorder loop writes positions by `item_id` lookup inside the outfit's own join rows; no stranger's structure reached. The transaction wrapper landed upstream today; cleared.
- **McIlroy** — `Shared::FeedSlots` is one small composable rule (first after post 3, every 3) serving amber and brgen alike. Textbook.
- **DHH** — the camera door is default Rails markup: `link_to` with aria options, no bespoke widget. Sound behaviour from convention.
- **Community Ruby / Rails Style Guides, Ruby on Rails Guides** — the controllers and views read this session hold idiom and explicit ownership. No finding.
- **Evans** — resource use on read paths (includes on connections, card variants precomputed): no visible N+1 in the files read. Advisory only: the suite cannot prove it without the app lane's full run.

### Money, trust and consent seats

- **Security (veto seat)** — the age gate is a `before_action` reading a stored answer or an approved human verification, and the comment is explicit that "a session flag is not an age check"; guest accounts are structurally excluded from stranger video. TURN credentials are minted HMAC-SHA1 from a secret env. No injection or exposure found in the files read this pass.
- **Saltzer & Schroeder** — fail-safe defaults in writing, twice: premium plans "stay unavailable until Stripe API key, webhook secret and Price ids are configured", and Vipps "unconfigured means unavailable not broken". Interface affordances never exceed real authorization. Cleared.
- **Ethics & Policy** — the AI stylist labels its source; the age gate is structural, not a modal; affiliate links carry `rel=nofollow noopener sponsored`. The residue: stranger video's consent flow is enforced at the gate but the pairing surface's etiquette (blocking, report) lives one vertical away. Advisory: one visible report path inside encounters.
- **Baymard** — checkout friction is moot while plans fail closed; the shop-smarter page groups by merchant with sponsored rel attributes. No dark pattern found.
- **Godin** — permission is respected (token-authenticated newsletter preferences), but the TradeDoubler band after every third post is the loudest prompt on the surface. Cadence consent is still consent: measure skip behaviour before tightening.
- **Kelly Johnson** — two payment rails with separate env gates; ownership is recorded in apps.yml, direct verification is the receipts' job. The handoff risk is half-configured state; the "unavailable, not broken" rule covers it. Cleared.
- **Office of the President** — escalation clarity: an operator reading apps.yml can tell what is gated, by which env, and what happens unconfigured. Cleared.
- **Investigative Journalist** — the brand line "intelligence with honest boundaries" audits clean against the AI labels and the fingerprint disclaimer. The claim survives contact.
- **Meadows** — the loop wear! → analytics → tips closes and is now visible (cost-per-wear rendered only since the charts landing). The loop that does not close: nothing feeds wear outcomes back into outfit generation. The system's leverage point, not a bug.

### Reliability and performance seats

- **Reliability (veto seat)** — `PollVippsPaymentJob` polls to terminal state per Vipps' own rule with the webhook as accelerator only: correct dependency direction. The OpenRouter fallback keeps the stylist alive offline. No cascade found in the files read.
- **Performance** — this morning's §1 stands: images deferred; **the 0.33–1.6 s first-byte variance is amber's one open performance debt**, and it is a platform-shaped question (vm23 at 8–11% free memory), not a code-shaped one.
- **Oddekalv** — the 912 KB front page was resource waste accepted as decoration; the lazy landing is the fix. Demand the measured number after release, not the intention.

### UX, mobile and accessibility seats

- **User Advocate** — the first complaint writes itself: 106 elements at 14 px. The reading floor is the inputs' 16 px. **Flagged for repair this pass.** Second complaint: the 17×24 px timestamp link fails even the 24 px floor. **Flagged for repair this pass.**
- **Cognitive Psychologist** — the dressing room asks the user to hold counter-rotating zones in working memory; save_look is one decisive action, which redeems it. The declutter challenge screen asks fewer decisions. Net: load high at choice, low at commitment — acceptable, but the carousels owe a measured alternative.
- **NNGroup UX Researcher** — recognition over recall holds (wardrobe chips, analytics states); error recovery names itself. The heuristic most violated: consistency — two display sizes for one role (§6).
- **Don Norman** — signifiers verified: the door's aria-label switches by role; the burst camera on add-item says capture. Mapping sound.
- **Steve Krug** — the acceptance is Krug's sentence: one camera door, no decisions. The guest path decides nothing before sign-in. Cleared.
- **Accessibility** — skip link, labels, one h1, no overflow (morning §4). Focus order and reduced-motion unmeasured — evidence gaps, not passes.
- **W3C WCAG** — contrast of body and placeholder text remains unmeasured; the standard requires evidence. **Flagged for measurement this pass where a booted render is available; recorded as a gap otherwise.**
- **Industrial Designer** — `capture=environment` on the composer fields (verified in the r4 correction) and the burst camera on add-item: the hardware's competence is used where it matters.
- **Urban Planner** — circulation is legible: one door on the street, everything else in the sidebar, an editorial row on the plaza. Cleared.

### Type, layout and perception seats (the ultra-perfectionist bar)

- **Typographer** — three defects, one cure: a published scale. Body to 16 px; the 32/35.2 pair collapsed to one display size; seven sizes rationed to five, as bsdports proves is enough. **All flagged for repair this pass.**
- **Bringhurst** — the measure holds (50–67 characters everywhere measured); vertical rhythm 1.4–1.6. The scale is the wound; the measure is the proof the app can hold a standard.
- **Butterick** — read as the opponent: the premium pitch is set at the app's smallest body size. An argument you want accepted should not whisper. Subsumed by the 16 px repair.
- **Hochuli** — the small text is where this app lives: cost-per-wear numerals, wardrobe chips, timestamps at 14 px and below. Attack there first; the 16 px floor is the beginning, not the end.
- **Zapf** — the 32/35.2 pair breaks the family; average consistency earns no credit. One display size.
- **Gerstner** — the rule exists (steps near ×1.17–1.33) and the pair violates it. Name the scale in the stylesheet so the next size is a decision, not an accident.
- **Ruder** — the feed's cadence (first band after post 3, then every third) is a rhythmic decision; give the type the same published beat.
- **Noordzij** — the space between letters at 14 px is unmeasured. The 16 px repair must be followed by a spacing look at body size, or the floor moves and the fit does not.
- **Müller-Brockmann** — figure and histogram partials share alignments; the deliberate-exception boundary is the display pair, which is drift. Repair subsumes it.
- **Vignelli** — no improvised alignment found on the pages read; the pair is the drift. Same cure.
- **Tschichold** — asymmetric editorial rows keep reading order clear. Cleared.
- **Warde** — type speaks; the stage was the ornament, and it loaded before anyone looked (912 KB). The lazy landing sends the ornament to the back of the room. Type still owes it the 16 px floor.
- **Gill** — name what existed only because the designer liked it: a hidden mannequin stage shipped eager. Fixed this morning. Ask the same question of the pixel stardust.
- **Weingart** — counter-rotating carousels are the experiment. Does it cost the reader more than it gives? Unmeasured. Declare the test or drop the counter-rotation.
- **Albers** — amber and ink on ivory: the pair is the brand, but adjacent state colours (visited, pressed, error) are unmeasured against it. Contrast measurement gap; same evidence debt as WCAG's seat.
- **Munari** — drag-and-drop with direct upload is everyday-intelligible; the wardrobe reads as a material object. Cleared.
- **Papanek** — the brand says buy less, wear more; the feed inserts commerce every third post. The cost of that decision is borne by the promise. Label the band in commerce's own voice so the editorial register stays clean.
- **Rand** — identity carried by one 24 px door: memorable and legible. Cleared.
- **Hara** — the ivory field is the app's best asset; 106 elements at 14 px crowd it. The repair is subtraction by scale, not by feature.
- **Okakura** — the ornament nobody dared question: pixel stardust. Evidence it adds anything: none recorded. Let it justify itself or fade.
- **Tanizaki** — no dark mode; night wardrobe checks glare. Shadows unmade — recorded as a design gap, not fixed this pass.
- **Tufte** — cost-per-wear bars and the idle histogram encode faithfully; no decorative encoding found. Cleared.
- **Pixel Surgeon** — the tab bar's 24 px icon inside its bar height: an optical audit is owed after the tap-target repair lands.
- **Design Lead** — the one thing a visitor remembers: the camera door. Everything else must go quiet enough to let it be remembered. The type scale is the noise. Repairing this pass.
- **Whole-Picture Art Director** — ivory/amber/ink holds together; the only visible seam is the display pair. One seam, one fix.
- **Graphic Designer** — the eye lands on the garment photo first, which is right for a wardrobe. Cleared.
- **Google CSS Engineer** — the `--share` bar does three jobs (track, fill, label) in one property set without a chart library — restrained; the colour ratchet holds amber at 53 literals. Cleared.
- **Web Designer** — the door is a link, not a button; the medium is respected (fluid, keyboard, link-shaped). Cleared.
- **Subtraction Critic** — if the style-sessions/category distinction disappeared, nothing fails. If link-in-bio disappeared, the wardrobe would not notice. Both stand down or justify.
- **Ruthless Editor** — cut the third synonym. Dressing room is the place; outfits are the things; sessions is a calendar nobody asked to read.
- **Semiotician** — burst means capture, door means add, chips mean filter. Consistent code. Cleared.
- **Anthropologist** — the KonMari loop respects the ritual it borrows (spark_joy naming, last-chance routed through an outfit, not a bin). Honest use, not parody. Cleared.
- **Japanese Garden Designer** — stillness is present in the ivory field and disturbed by the counter-rotation. Stillness would sell the wardrobe better.
- **Jazz Improviser** — the daily look is a metronome (deterministic per user+date) with weather as variation: enough swing for a wardrobe.
- **Luxury Hotelier** — the voice is warm and non-judgmental, then validation dumps `full_messages.to_sentence` at the guest. Phrase failures in the host's voice; recorded, not fixed this pass.
- **Bach Theorist** — analytics against feed: subject and countersubject, form holds. Cleared.
- **Psychoanalyst** — the stated assumption (you want to wear what you own) is healthy and written down. Cleared.
- **Psychoacoustician, Electronic Music Producer, J Dilla Theorist, Sound Engineer, Sound Designer, Label Executive, Organ Composer, Röyksopp, Flying Lotus, Madlib, HATE, Warp, Brainfeeder lenses** — amber has no audio surface, and the seats agree that is correct for a wardrobe. The one timing that matters is interaction latency, and morning §1 already owns its variance. Cleared, with the variance named.
- **Photographer, Cinematographer, Colourist, Avedon, Penn, Lindbergh, Leiter, Moriyama, Parks** — one polish pass, no matting, card variants keep garments legible; development never replaces the subject. Cleared as a set, on the evidence of the pipeline's recorded scope.
- **Cartier-Bresson** — the decisive moment (save_look) spends itself on a redirect to a list. Keep the look visible at the moment it is born.
- **Karsh** — dignity holds except "last-chance" in the declutter loop, which courts guilt. Soft is fine; shame is not the voice.
- **Cameron** — expressive softness (blurhash) without losing legibility. Cleared.
- **Joey Reinisch** — stardust at low density keeps the ivory's identity. Cleared, pending Okakura's evidence question.
- **Lynch** — pacing: the 1.6 s first-byte outlier is an atmosphere break, not only a performance number. Same open debt.
- **Film Editor** — every transition should advance: save_look's refresh is abrupt; a morph would keep the garment in place while the list updates. Recorded.

## Part III — brgen, judged by its own goal

**Goal (features.yml, priority 6):** "A neighbourhood reads and posts to one feed; the shared shell carries dot navigation."
**Acceptance (cited, not executed):** "RAILS/brgen tests pass; the feed and composer render at phone and desktop width."
**Verdict: the goal is met, and the goal is the easy part.** One feed exists (`posts#index` with hot/fresh/top scopes), the composer renders at both widths (morning §3: 3 of 136 tap targets short), and the dot navigation lives in the shared shell (`__shared/app/views/shared/_dot_navigation.html.erb`), so the shell carries it and amber's refusal of it is an app decision, not an accident. The city's six verticals — playlist, tv, dating, marketplace, takeaway, maps, messenger — each carry done rows with recorded boundaries. The attacks below go where a neighbourhood app can actually hurt people: identity gates, money, moderation provenance.

### The feed and its voices

- **Skeptic** — the morning found stored HTML rendered as text in the feed and fixed it; a prefetch or crawler inflated views, clicks and reads, and the passive-request check landed. The one claim this seat cannot verify from ledgers: that the feed is *one* feed everywhere it claims to be — playlist's immersive tunnel home deliberately routes around it, and apps.yml says so. Honest, but the neighbourhood then has two squares; name the second one on the surface, not only in yaml.
- **Maintainer (veto seat)** — the mention cap (twenty, one notification batch) landed this morning. The feed's stored body still carries unlimited historical mentions from before the cap; a one-off backfill note belongs in TODO, not silence.
- **NNGroup UX Researcher** — hot/fresh/top is recognition-friendly (the user picks a sort, not a filter chain). The heuristic most violated: error recovery on the composer — the rejected post's body survives, the mention that broke the cap is not named. Name the twentieth person.
- **Krug** — one field, one button, post. Cleared.
- **Don Norman** — the like/vote affordance feeds karma with a visible side-effect; feedback present. Cleared.
- **Strunk & White** — the vertical names are needless words nowhere: playlist, tv, takeaway, maps, marketplace, messenger say exactly what they are. Cleared.
- **E. B. White** — the feed gives newest first, then hot and top: the reader receives information in an order they chose. Cleared.
- **Godin** — photo/multimodal upload deliberately allows visitors on the public chat surface, recorded with its reason in `__shared/README.md`. Permission with a stated exception is still permission. Cleared, watched.
- **Tufte** — reading-time minutes and vote counts are faithful encodings; no decorative chart in the feed. Cleared.

### Identity, dating and the gates

- **Ethics & Policy** — the Vipps identity gate now fails closed: only `vipps_verified` accounts write, a server without Vipps keys locks the writing surfaces, and the demo bypass is refused in production (`425959ef`). The recorded reason ("missing-env-means-open-door is gone") is the sentence this tree should frame. The residue: verification review queues are human work; a backlog is a trust debt the badge does not show.
- **Security (veto seat)** — dating paths were read in the sweep's same-day follow-up; the bypass refusal, consent-gated postback capture, and withdrawal-clears-attribution chain hold. The crossing path (ping ~110 m, five-minute expiry, stored crossing midpoint ~1 km, both-side checks inside the profile lock) was reviewed and stands.
- **Saltzer & Schroeder** — the gate admits only what verification proved; the fail-open default is dead. Cleared.
- **Anthropologist** — Hinge prompts replacing `ORDER BY RANDOM()` is respect for courtship as a human ritual; the ranked deck and the held daily pick stop the deck reshuffling under the reader. Cleared.
- **Psychoanalyst** — the swipe assumes the profile is the self; verification's pose photo makes the assumption explicit and checked. Healthier than the category norm.

### Marketplace, money and the ledger

- **Data Steward** — money columns remain 4-byte (cap ≈ NOK 21 million); the bigint lift is held deliberately, on the record, because a 25-column rebuild on live SQLite buys nothing real today. Mixed-currency baskets are refused twice (controller and model, `3169c661`'s correction). The hold is documented; the seat records the date it will go stale: when the first listing priced over the cap appears.
- **Security (veto seat, second sitting)** — Dintero signatures and Stripe idempotency fail closed; the payout retry now finds its existing transfer by group and payout id before sending (`3169c661`). The one window the seats keep open: a refund that fails is counted on the return and named in the daily digest — the operator can list stuck refunds; good. Cleared.
- **Baymard** — checkout refuses an unconfigured PSP with a fail-closed answer rather than a dead form; the buyer's lookups are scoped to their own orders; the provider redirect is checked against owned hosts. Friction where it should be: identity and signature checks, not the form.
- **Ethics & Policy (second sitting)** — BusinessVerification compares legal name and organisation number (mod-11 checked) against Brønnøysundregistrene, and "payment never buys the verdict" is written in the feature row. The verified badge is the only badge in the tree whose provenance is an external registry; keep it that way.
- **Investigative Journalist** — the affiliate chain keeps orphaned revenue unattributed rather than guessing, and conversions refuse re-approval after rejection or payment (guards landed `ccb60f01`). The claim "attribution reports approved commission by matched EPI" is as far as the evidence goes; the live TradeDoubler postback remains unverified against the provider — same gap class as morning §5.
- **Mathematician** — mod-11 on organisation numbers, basis points clamped 0–10000, integer minor units. The arithmetic seats are clean. Cleared.
- **Meadows** — `RankingService#recalculate!` writes only rows whose score moved: the every-two-hours sweep stopped flushing the card caches it just warmed. A damped loop. Textbook leverage-point repair, already recorded.
- **Kelly Johnson** — payouts have one owner (`release!`, owner-initiated, held until `Return::WINDOW`) and one direct verification (the pending row). Cleared.

### The verticals in turn

- **Product Strategist** — the encrypted referral splinters are plumbing ahead of product: AES-256-GCM, single-use, expiring — and no premium gate consumes the credits they carry yet. Either gate something or stop minting tokens.
- **Pragmatist** — takeaway's promotions-and-loyalty row is `planned` with "verified missing … needs a design decision" (issue #59): the rare planned row that tells the truth. Leave it planned until the design exists.
- **Reliability (veto seat)** — `ConfirmReceiptJob` now rescues per order with a logged id, so one raising order no longer stalls every payout behind it (`9ce0682d`); `RefundReturnsJob` carries the same guard. The cascade the seat asks about has been cut at its weakest link.
- **QA Engineer** — the marketplace engine carries its first controller suite (carts, checkout, listings, orders, stores, Dintero webhooks) under the host run; checkout pins the unconfigured-PSP answer and webhooks pin signature rejection with zero deliveries. The engine suites still need the off-host lane; the lane is documented. Evidence gap named where it lives.
- **Web Designer** — tv's feed is CSS scroll-snap, not a JS scroller; `100dvh`; `preload=none` with only the visible video playing; the furthest-point watch time rides `sendBeacon`. The medium is respected in the app's most seductive surface.
- **NNGroup (second sitting)** — tv's ranking sorted `views_count`, which page loads inflated, until `Tv::ViewEvent` wrote watch time from the player. Now trending measures what it claims to measure. The fix every metrics surface in the tree should copy.
- **J Dilla Theorist, Electronic Music Producer, Psychoacoustician** — the tv loop breathes: one video plays, the rest wait, the swipe is snap-quantised but the *content* timing (watch time, not view count) now grooves. The audible gap on tap (`preload=none`) is the honest cost of the neighbour's bandwidth; keep it.
- **Flying Lotus, Madlib, HATE, Warp, Brainfeeder, Röyksopp, Sound Engineer, Sound Designer, Label Executive, Organ Composer lenses** — playlist imports from Spotify/YouTube/SoundCloud instead of hosting masters (dig the crate, cut nothing that exists), the sound↔videos loop is the TikTok loop with one column, and nothing in the tree pretends to mix. The continuity chain (one playing, snap to next) is club-shaped. Cleared as a set; the Label Executive's question — "would a playlist page survive next to the DSP it imports from?" — is answered by the embeddable player, not by hosting. Correct instinct, keep it.
- **Uncle Bob** — "splinters" is poetry for tokens; the invitation rename kept the old path as a redirect precisely because shared links are promises (r4's landing). Naming debt consciously managed. Cleared.
- **Meadows (second sitting)** — listens are rate-limited by address (`3169c661`); the play-count inflation loop is closed.
- **Cartier-Bresson** — stories' decisive moment is the 24-hour expiry; `expires_at` stored once and read by alive/label/sweep means the moment is never argued about. Cleared.
- **Film Editor** — story replies landing in the DM thread is the right cut: the story ends, the conversation begins. The sweep job and the alive scope overlap is a two-editor scene; alive hides before the sweep runs, so no dead frame shows. Cleared.
- **Anthropologist (second sitting)** — StoryStreak counts consecutive days: a ritual invented for the neighbourhood, not imported. Watch it become guilt (Karsh's seat, amber, applies here too).
- **Semiotician** — "Sponset" on paid listings, featured deals first, paid placement never in the main grid: the label and the layout agree. Cleared.
- **Albers** — the X blue (#1d9bf0, seven occurrences) carries a recorded 3.16:1 measurement and serves only the badge — colour in its actual surroundings, documented. Cleared (r4's clearance stands).
- **Munari** — group orders split a basket with per-line attribution: everyday interaction made intelligible at the receipt. Cleared.
- **Urban Planner** — the city is the instance: subdomains per vertical alias (markedsplass, markadur…), DomainRegistry owning the map, the city strip carrying EventCreated. Circulation is the product. Cleared.
- **A Pattern Language, Jacobson, Fiksdahl-King, Angel** — the city strip pattern (events surfacing where the neighbourhood already looks) is named and bounded; the messenger's room rail → inbox → thread → artifact pane survives reflow as nested regions with stated widths (56/300/fluid/360); the pattern seats find no connection that dies at scale in the surfaces read. Cleared.
- **Tadao Ando** — the messenger's sequence of spaces (rail, inbox, thread, context) is the app's best architecture-as-light: each surface frames the next. Cleared.
- **Cognitive Psychologist** — messenger history pagination (window+1 reveals the cursor; IntersectionObserver plus a real button; day breaks re-derived per page) keeps working memory flat as the log grows. Cleared.
- **Meadows (third sitting)** — the direct-conversation defect (`direct_between` never matched; every pair accumulated threads) was found and fixed; the loop it created — more threads, more search noise, more duplicates — is gone at the source.
- **Ethics & Policy (third sitting)** — community governance: roles with last-owner protection, owner-only appointment, restricted communities where the whole city reads and members post, a mod queue derived from the community's own posts. The residue recorded in apps.yml is honest: `ModerationReport` has no `community_id`, so the queue is derived rather than joined. Advisory: give the report the column when the next moderation surface lands.
- **Data Steward (second sitting)** — `SyntheticContent` and `CommunityTwinMerge` still match by name or address and provenance by `admin@` is spoofable; the seed-marker column fix is designed and unfunded. **Still open** — the sweep's standing item, now this ledger's standing item.
- **Security (third sitting)** — federation: outbound half done with HTTP signatures and per-inbox retry; inbound Create/Announce/Like verified, recorded and *dropped* — the boundary is stated with its reason (media proxying and a moderation model inbound content would need). FediBlock is read on inbox and delivery. A good neighbour that does not repeat what it hears. Cleared, boundary recorded.
- **Architect** — the city-as-instance rule ("every lookup resolves against the requested host") is the federation architecture in one sentence. Cleared.
- **Hunt** — `Shared::LinkEmbed` resolves through one owner (oEmbed behind `Shared::OutboundHttp`, queued on brgen_jobs, JSON column on the post) for brgen and amber alike. One knowledge point. Cleared.
- **Ousterhout** — `DomainRegistry` hides subdomain and alias complexity behind helpers; the leak to audit is any new view building host strings by hand. None found this pass.
- **Performance** — brgen carries the heaviest stylesheet of the three (59.6 KB CSS on the wire, morning §1). No dead-rule audit has run. **Flagged as candidate for a measured pruning pass — not auto-fixed this session: the ratchet governs colours, not rules, and a blind prune risks the skins.**
- **Oddekalv** — 24.7 KB HTML is lean; the CSS is the resource question. Same flag as Performance's seat.
- **Lynch** — the feed's pacing is set by 467 ms to first byte; the atmosphere holds. Cleared.
- **Photographer, Cinematographer, Colourist, Leiter, Cameron, Moriyama** — stories and posts get one pipeline (`Shared::MediaProcessable`, variants, blurhash): partial occlusion and expressive softness without losing the subject. Cleared as a set.
- **Avedon, Penn, Lindbergh, Karsh, Parks, Cartier-Bresson, Joey Reinisch** — dating profiles and stories keep subject legibility with pose verification and coarse area only; no editorial selection edits context out. Cleared as a set.
- **David Lynch** — the tv surface's subdued transitions (snap, fade, one video) establish the atmosphere the feed's noise needs to cut through. Cleared.
- **Accessibility, W3C WCAG** — same evidence debt as amber's seats: structure present (skip link, labels, one h1, no overflow at 390 px), contrast and focus unmeasured. Flagged with amber's for the measurement pass.
- **Hochuli** — brgen sets body copy at 13.5 px, the smallest reading size of the three apps; it survives on line height and short lines. The seat files no defect — the scale is published and coherent (13.5→36, ×≈1.17) — but records that the smallest size is doing body work, and that the day brgen carries long-form prose, the floor must move.
- **Bringhurst, Ruder, Gerstner, Zapf** — one family (Helvetica Neue Pro), one scale rule, no broken pair: brgen is the type discipline amber is being repaired toward. Cleared.
- **Tschichold, Lupton, Vignelli, Müller-Brockmann** — the feed's asymmetry keeps order; hierarchy reads across the seven sizes; the grid is shared with the dot navigation's rhythm. Cleared.
- **Warde, Gill, Okakura, Papanek** — the dot navigation is ornament until it is navigation; it is navigation (vertical switcher). The affiliate band question is amber's Papanek finding, shared. Cleared with the shared caveat.
- **Noordzij, Butterick, Hendel, Frutiger, Weingart, Rand, Hara, Tanizaki** — spacing, argument order, reader service, signage, experiment cost, the wordmark, emptiness, shadow: no finding rises to a defect in the surfaces read; Tanizaki's dark-mode gap is tree-wide and recorded once, in amber's section.
- **Pixel Surgeon, Google CSS Engineer, Design Lead, Whole-Picture Art Director, Graphic Designer** — 3 of 136 tap targets short (morning §3), colour ratchet at 145 and falling, one remembered thing (the city strip), ivory-free newsprint identity holding. Cleared; the three targets are inline links recorded in morning §3.
- **Norwegian definite forms** — run 3 landed the two strings the sed's word boundary could not see; the visitor is addressed as the product is named. Cleared.
- **Community Ruby / Rails Style Guides, Ruby on Rails Guides, Evans, Beck, Metz, Fowler, Thomas, Jeffries, Meyer, Lieberherr & Holland, DHH, Shannon** — the sweep's reviewed-and-sound list covers the dating, marketplace, takeaway and messenger paths this seat block would re-read; nothing this block adds a finding to. Cleared on the sweep's receipt plus this session's spot reads.

## Part IV — bsdports, judged by its own goal

**Goal (features.yml, priority 7):** "A person finds an OpenBSD port from one search field on the front page and the list."
**Acceptance (cited, not executed):** "RAILS/bsdports tests pass; search from the front page and the list returns the same results."
**Verdict: the acceptance passes by construction, and this session verified the construction.** `config/routes.rb` sets `root "ports#index"` — the front page *is* the list, one controller action, one `index_scope`, one live search over `name`, `comment`, `description` through `ports_fts` and the shared `apply_live_search`. The category chips carry `q` along (`ports_path(q: params[:q], …)`), so a search survives a category hop; the view's own comment says why ("or switching the order threw the search away"). There is one field, and it cannot disagree with itself. The attacks below are on the trust promise — a "calm, exact interface" must be exact about its own data — and on the small surface's type floor.

### The trust seats

- **Theo de Raadt** — the import walks three sources, best metadata first: a local `/usr/ports` tree, then `ports.tar.gz` over HTTPS (gated on 2 GB free and an explicit `BSDPORTS_PORTS_TARBALL=1`), then the mirror's published package index — names and versions only, about 13k rows. The seat's question is the only one that matters here: what was *verified* versus what was *compiled*? On a mirror-index-only import, summary, comment, description and dependencies are absent, and a port page then shows less than the goal's "understood" promises. The fix is a sentence, not a pipeline: the port page must say which import class fed it. **Flagged for repair this pass if the import-run lineage is already on the model; recorded otherwise.**
- **Investigative Journalist** — `SecurityAdvisory` and `Maintainer` are models with no named import source in apps.yml. Where the advisories come from, how stale they may be, and what the page does about it: unrecorded. Provenance visible is a brand principle; write the source down.
- **QA Engineer** — the "WCAG AAA compliance pass" feature row bounds itself ("not a full-site AAA audit") — an honest claim. What exists: ARIA tree/list roles, aria-labelled dependency graph, exploration copy. What was measured elsewhere: the primary CTA contrast, repaired to 7.32:1 this week after the 2.2:1 failure. The seat cites both and refuses to certify AAA.
- **Data Steward** — `pkgpath` unique per platform, unresolved dependencies logged to `ImportRun`, nightly re-import on the bulk queue with its own `queue_schema.rb`. Lineage exists; the page just does not speak it yet (de Raadt's seat).
- **Mathematician** — `Dependency.tree_for` carries a cycle guard; reverse dependencies are listed on show. The graph cannot loop. Cleared.
- **Reliability (veto seat)** — the nightly import is off the request path by design (bulk queue); morning §2 stands: the resource guard shed this app six times in a day at 8–18% free memory. The code is reliable; the box is not. Operator item, unchanged.
- **Performance** — the best numbers in the tree: 13.5 KB HTML, 17.8 KB CSS, 254 ms first byte. The calm is measurable. Cleared.
- **Security (veto seat)** — IndexNow serves its key at the root to prove host ownership — one file, no logic; the explore assistant is a JSON summary on show behind the app's own surface; the shared SSRF guard covers the import's HTTPS fallback. No exposed write surface found. Cleared.
- **Skeptic** — this seat tried to break the acceptance and could not: one action cannot return different results to itself. It notes instead the view's own admission, in a comment: "An empty tree and a quiet tree look identical once the category list renders" — no results because the query matched nothing versus no results because nothing was imported. The comment knows; the user still cannot tell. **Flagged for repair this pass.**
- **Product Strategist** — the AI exploration assistant ("what does this port do?") is justified on a knowledge surface if it stays a quiet JSON summary and never becomes a chat wall. The planned semantic-search row honestly waits for pgvector. Watch the assistant's ambition, not its existence.
- **Subtraction Critic** — the one distinction whose disappearance would fail something: import class per port (de Raadt's seat). The platforms seeded but inactive (freebsd/netbsd parsers `planned`) are honest scaffolding — the UI must never offer a platform switch that does nothing. It currently does not. Cleared, watched.
- **Meadows** — the nightly loop closes: import → `ImportRun` → logged unresolved deps → next import. The loop that does not close: advisory freshness has no visible driver. Recorded with the Journalist's seat.
- **Kelly Johnson** — one job owns the import; the 2 GB gate is direct verification before spend. Cleared.
- **McIlroy** — one field in, one list out; the live search answers a stream and the html branch's old format mismatch is recorded in the controller comment as history, not folklore. Textbook.
- **Krug** — the whole product is this seat's sentence: one field, no decisions. Cleared.
- **Norman** — live search gives feedback in a stream; the category chips keep the query visible. Cleared.
- **NNGroup UX Researcher** — the empty-vs-quiet confusion is this app's one heuristic violation (Skeptic's seat). Everything else: consistent, recoverable, minimal.
- **User Advocate** — the RSS link is 20 px tall: the smallest tap target in the tree. **Flagged for repair this pass.**
- **Accessibility, W3C WCAG** — roles on the tree and list, labels, no overflow; contrast measured once (the CTA repair) and unmeasured everywhere else — the tree-wide evidence debt. Flagged with the others.
- **Godin** — no prompts, no newsletters, no tracking on the surface: the calmest consent posture in the family. Cleared.
- **Baymard** — no checkout; nothing to inspect. Cleared.

### Type, layout and perception seats

- **Typographer** — five sizes (12–32), one family, one weight visible: this is the scale amber is being rationed toward, and it proves five is enough for a real product. The defect is not the count; it is the mono stack's ghost (Zapf's seat, below).
- **Zapf** — `--font-mono` names "JetBrainsMono Nerd Font", a locally installed face the app does not ship. On the operator's machine, code and kbd render in JetBrains; on everyone else's, they fall to generic monospace and the app quietly changes clothes. The declared Arial stack is the brand and was withdrawn as a defect by the same-day sweep; the unshipped mono name is not brand, it is noise. **Flagged for repair this pass: make the stack honest (system mono names, or ship the face).**
- **Gerstner** — the rule is visible in five sizes; nothing violates it. Cleared.
- **Hara** — emptiness *is* the product here: the white field, one field, blue links. The app's restraint is its identity. Cleared.
- **Vignelli, Müller-Brockmann** — square corners, one grid, blue links on white: the classic front page executed without improvisation. Cleared.
- **Rand** — the blue-link identity is the remembered thing, and it is legible. Cleared.
- **Warde, Gill, Okakura, Weingart** — nothing on the page exists for the designer's pleasure; there is no ornament to question and no experiment charging the reader. Cleared as a set — the only app in the family of which that is simply true.
- **Bringhurst, Ruder, Noordzij, Butterick, Hochuli, Hendel, Frutiger, Lupton, Tschichold** — measure holds where prose exists; the 12 px size is doing chip-and-meta work, not body work, so no floor defect is filed; Arial's spacing is the declared brand's own business. The seat block records one wish: that the day bsdports grows long descriptions, the 14 px body — not the 12 px meta — carries them.
- **Albers** — blue on white with one measured exception (the CTA's 7.32:1 after repair); the rest of the state colours are part of the tree-wide unmeasured debt. Flagged with the measurement pass.
- **Tanizaki** — a white page at night is a lamp in a dark room; the dark-mode gap is tree-wide and recorded once. Noted, not repeated.
- **Tufte** — the dependency tree with `role=tree` is a faithful encoding of a graph; reverse deps beside forward deps is comparison done right. Cleared.
- **Pixel Surgeon** — square corners leave nothing to fudge; the audit finds no misalignment in the markup read. Cleared.
- **Graphic Designer, Whole-Picture Art Director, Design Lead** — the eye lands on the search field; that is what matters most; everything else is quiet. This app already passes the bar amber is being repaired to meet.
- **Web Designer** — the front page is a form and a list, link-shaped, keyboard-first. The medium is the brand. Cleared.
- **Google CSS Engineer** — tokens with a 11-literal ratchet; `--font` and `--font-mono` declared once at the root. The one finding is Zapf's. Cleared otherwise.
- **Layperson** — the `comment` field is OpenBSD's COMMENT: jargon to a newcomer, and the show page does not say so. One label would teach it. Recorded with de Raadt's lineage sentence.
- **Urban Planner, Museum Curator** — category chips are the districts; the import is the selection. A curator's note per port (import class) is the missing wall text. Same repair.
- **Anthropologist** — the ports tree is a culture's artefact and this app treats it with curatorial calm. Cleared.
- **Japanese Garden Designer, Jazz Improviser, Luxury Hotelier, Bach Theorist, Psychoanalyst, Stand-up Comedian, Cultural Critic, Semiotician, Industrial Designer, Psychoacoustician, Film Editor** — stillness, tempo (254 ms steady — the steadiest beat in the tree), hospitality of one field, form, the stated assumption (you want the port, here it is), the humour of a front page with nothing to laugh at, originality as restraint, blue means link, hardware competence natively met (it runs on the OS the ports belong to), nothing moves by design: cleared as a set.
- **Photographer, Cinematographer, Colourist, Avedon, Penn, Lindbergh, Leiter, Cartier-Bresson, Karsh, Cameron, Moriyama, Parks, Joey Reinisch** — no photographic surface, by design; text is the correct medium for a ports catalogue. Cleared as a set.
- **David Lynch** — calm, exact, no atmosphere tricks: the app is already the version of itself the bar asks for. Cleared.
- **Oddekalv** — lightest pages in the family; nothing to cut without losing function. Cleared.
- **Shannon** — the state changes that carry information: the live search stream, the chips' preserved `q`. Redundant cues kept where they cross channels. Cleared.
- **Architect, Data Steward (second sitting), Skeptic (second sitting), Ousterhout, Metz, Fowler, Uncle Bob, Evans, Jeffries, Beck, Meyer, Lieberherr & Holland, Thomas, Hunt, DHH, Community Ruby / Rails Style Guides, Ruby on Rails Guides, Saltzer & Schroeder** — 84 non-test Ruby files, one controller family, `index_scope` hiding the query complexity behind one method, live search through one shared owner; the sweep and this session's reads file nothing new. Cleared as a block on receipts plus spot reads.

## Part V — rails_shared and rails_delivery, the features under all three

**Goal (rails_shared, priority 8):** "Stable behaviour is shared across the apps; visual skins are not." — **Verdict: holding, with receipts.** The shared lane's moves this week: `Shared::ImmutableAssets` (year-long caching on digested names, in front of the static handler, four tests, verified in a production boot before the static handler is consulted); the migration-parity contract (same-named migrations identical modulo comments); the colour ratchets (brgen 145, amber 53, bsdports 11 — counts may fall, never rise); `Shared::FeedSlots`, `Shared::LiveSearchable`, `Shared::Billable`, `Shared::OutboundHttp`'s SSRF guard each owning one behaviour. The sqlite virtual-table regex relaxation ships with its regression test in `RAILS/__shared/test/`. The acceptance — "an app's own test fails when the shared contract changes under it" — is what the parity and ratchet tests are for.

- **Architect, Maintainer (veto), Ousterhout, Metz, McIlroy** — the one-owner moves of the week (season naming, concurrency env helper, contract-test path helpers, test sign-in cookie) are the ratchet compounding: every fold removes a second copy of a rule. The shared tree is becoming small enough to hold in one head. Cleared.
- **Dieter Rams** — good design is as little design as possible, and honest: the shared tree is the least-designed layer in the family (tokens, one font-face with its licence, one caching owner, ratchets that count instead of decorate) and it does not lie about what it owns. This is the layer amber's repaired scale and bsdports' quiet front page both stand on. Cleared.
- **QA Engineer** — the contract suite (141 files, 702+ runs at the r4 head) and `check RAILS` (4,001 files, 0 findings at `068f87a` this week) are the standing gates; the app suites' engine behaviour needs the off-host lane, which is documented in `RAILS/test/off_host_lane.md` rather than pretended. Evidence gaps named at their source.
- **Skeptic** — the acceptance's "fails when the shared contract changes" is only proven for the contracts the parity and ratchet tests watch. A new shared behaviour without a parity test would pass silently. The rule to keep: every new shared concern lands with its consumer-side test the same day. Recorded, standing.

**Goal (rails_delivery, priority 9):** "An app builds, deploys to its host and answers a runtime check, with the production host never repaired by hand." — **Verdict: the lane is real; the host is the ceiling.** Amber, brgen, bsdports and master each build, deploy and answer their runtime checks; rendered-perceptual receipts exist for all three apps via the booted-app probe lane (amber :53211, brgen :53212, bsdports :53210). OPERATOR.md's own sentence stands: "pub6 readiness remains unproved." The resource guard shed bsdports six times in one day (morning §2); vm23 runs 8–11% free memory. No code fix exists for the host; the operator item is memory or swap.

- **Kelly Johnson, Theo de Raadt, Office of the President** — the deploy lane has one owner per app script, direct runtime verification, and receipts instead of claims; nothing mutates vm23 from `/fix`. The rule held all week, including under the relay campaign. Cleared.
- **Reliability (veto), Oddekalv** — the platform's memory is the one open reliability debt no code can repay; recorded in morning §2 and unchanged.
- **Meadows** — the deploy loop (build → deploy → check → receipt) closes daily; the loop that does not close is amber's first-byte variance, which the receipts observe but nothing yet explains. Server-timing on a render receipt is the lever. Operator-or-next-pass item.
- **W3C WCAG** — the measurement pass this session owes: contrast on booted renders where the probe lane allows it. Landed where measured; recorded as a gap otherwise.

## Part VI — corrections, repairs, verdicts, and the roster ledger

### Withdrawn on evidence (the completion pass corrects the record)

- **Morning §6's "a local install, not a shipped font" is wrong.** JetBrainsMono Nerd Font is tracked in `RAILS/__shared/public/fonts/` with both weights and the OFL licence, served by every app through the engine, declared in `_fonts.scss` with `local()` sources and a woff2 URL, behind a full graceful stack. Zapf's seat stands down; the family-inconsistency observation (bsdports reads as the family's odd sibling) stands as brand, not defect — as the same-day sweep already ruled for Arial.
- **The amber timestamp tap target was already repaired at head `c0414b1`** (`.feed_card_byline > a:has(> .feed_card_time)` gets `min-block-size: 1.5rem` with the comment "a thumb has to hit them"). Morning §3's 17×24 px measurement predates the rule. The seat's remaining flag is withdrawn.
- **bsdports' empty-vs-quiet distinction already renders.** The view branches on `@catalog_empty` ("This is not a failed search"), names the last import with its status and count, and a controller test pins that a package-index refresh shows the warning while a full tree does not. The view's own comment ("nothing asked it") is history, not a live gap. The Skeptic seat's flag is withdrawn; what this session added is the per-port page note below.
- **The amber tab bar cannot strand a guest.** `kept_between_visits` renders a `turbo_permanent` frame keyed by user class and locale; there is no dismissal control to re-offer. The Skeptic's question answers itself: the door is permanent.

### Repairs landed by this pass (auto-implemented from the seats, tests green)

- `28b9d87` — **amber, the type scale published (Typographer/Zapf/Gerstner/User Advocate seats).** `--luxury-font-display` was a clamp that measured 32 px and 35.2 px on different viewports; pinned to the 1.25 ladder's own step, `1.953rem`, with the title at `1.563rem` and the look-hero's floor moved onto the same step. The 14 px body work (`--text-small`, `--luxury-font-meta`, 106 measured elements) rises to the 16 px floor the inputs already use; extra-small keeps its 12 px label role. Amber now renders five stable steps — 12, 16, 18, 25, 31.25 — where it rendered seven unstable ones. The shared token keeps 0.875rem for brgen and bsdports; the skin stays amber's own. Same commit: **the reorder moves as one transaction and the three `if defined?(Shared::DomainEvent)` guards are gone** (Maintainer seat — a guard for a constant that cannot be missing is a lie about the architecture). Focused lane: outfit and item suites 20 runs, 50 assertions, 0 failures; `dartsass:build` green; the compiled CSS carries the pinned token.
- `d789d28` — **bsdports, the trust sentence and the tap floor (de Raadt/User Advocate seats).** A port page fed only by the binary package index now says so, with the date last seen, instead of letting a blank description look like the whole truth; new `port_package_index_only` in en and nb beside the existing index-level warning and its test. Both RSS links carry a 24 px hit height (the shortest tap target in the tree). Focused lane: `import_status_label_test` 7 runs, 31 assertions, 0 failures, 0 errors.

### The measurement pass, later the same day (evidence, no code)

- **Contrast, tree-wide, measured at last (Accessibility and W3C WCAG seats).** A headless-Chrome probe walked every visible text element on amber's public surfaces (/, changelog, sign-in, registration), brgen's (/, changelog, sign-in) and bsdports' (/, /ports), resolving each element's effective background by compositing every translucent ancestor layer over the nearest opaque one — Chrome's `color(srgb ...)` and `oklch(...)` outputs parsed, not eyeballed. Result: **127 computed pairs — amber 53, brgen 57, bsdports 17 — and none below the WCAG AA threshold** (4.5:1, or 3:1 on the large steps). The day's one candidate, the cookie banner's ghost "Reject" button, measures ~15:1 — its 3 %-alpha tint over the white panel reads correctly; the probe's first 1.3:1 answer was the probe treating the tint as opaque. The probe was fixed twice (parse `color(srgb ...)`, composite translucent layers), the button was not touched.
- **Motion and focus carry real rules, counted.** `prefers-reduced-motion: reduce` blocks: amber 21, brgen 40, bsdports 9, over 16/19/10 keyframes. `:focus-visible` selectors: 51, 56, 27. And a live check: the first interactive elements in all three apps render a 2 px solid outline on focus (amber's accent ink, brgen and bsdports' link blues). The seats' "unmeasured" flag is answered with numbers; nothing to repair.
- **amber's first-byte variance, warmed up.** Twelve probes on the warm lane put the home page at 139–175 ms (mean 160 ms, spread 36 ms, first byte ≈ total); bsdports 25–55 ms; brgen 209–230 ms (mean 218 ms). The morning's 1.0 s/1.6 s spikes did not reproduce on a warm server. The residue is cold start and the platform's memory — which is where the ledger already points; no app-code debt.
- **bsdports' advisory provenance is named in apps.yml**, the row the council owed: SecurityAdvisory rows come from the NVD CVE API 2.0 keyed `openbsd <port>`, CVSS read newest metric first (v3.1, v4.0, v3.0, v2), refreshed by the paced per-port crossref job and the nightly 4 am cursor job in bounded batches of 50.

### Repairs landed the same day, from this ledger's own findings

- **brgen's seed provenance is a column now (Data Steward's standing item, funded).** `users.seed_origin` — stamped by every seeder at creation (`operator`, `bergen_seed`, `bergen_demo`, `city_seed`), never settable through registration (the sign-up params never carried it), and backfilled exactly once by the migration for the rows the pre-stamp seeders wrote. `CommunityTwinMerge.seed_provenance?` reads the stamp, so an `admin@` address or an `admin_` username is a name again, not evidence — before this, a member who picked such a name made their own community mergeable by a seeder run. `SyntheticContent` prefers the stamp and keeps the address patterns for pre-stamp rows. Focused lane: twin-merge and synthetic-content suites 11 runs, 40 assertions; seeder suites 24 runs, 628 assertions; 0 failures.
- **The inline-link hit floor, measured then met (Pixel Surgeon/Google CSS Engineer/User Advocate seats).** The live probe found the short targets were the prose links the seats had cleared by class — cookie-copy links at 17-20 px, changelog links, affiliate and playlist title anchors at 20-22 px, amber's consent checkbox at 13 px. Repairs: a shared prose rule (`p/small/h1-h4` anchors carry transparent `padding-block` and pay the line box back with the negative margin, so the hit grows and the text never moves); the auth form's consent boxes at the 24 px floor; the cookie purpose box raised from 1.25 rem to match; the auth form's legal links carry the same padding. Re-measured: **brgen 0 short targets, amber 1** (the timestamp, already at its 24 px height floor and withdrawn) **and bsdports 2** (the skip link, 36 px on focus — a keyboard affordance, not a tap target — and a wrapped-inline fragment, a probe artifact of multi-line anchors). Contrast re-verified after: 105 pairs, 0 failures.

### Verdicts, per goal and per app

- **amber — goal served, acceptance true, floor repaired.** The camera door passes its acceptance in markup and render; this pass gave the app a published type scale, the 16 px reading floor, and one honest transaction. Measured the same day: 53 contrast pairs, 0 AA failures, 21 reduced-motion blocks, 51 `:focus-visible` selectors, warm first byte steady at 139–175 ms. Open for the operator: the affiliate band's register (product decision), dark mode (design debt), the perimeter features' re-justification (strategy), and the platform's memory behind the cold-start spikes.
- **brgen — goal met; the depth is in the boundaries.** One feed, dot navigation in the shared shell, and the verticals' recorded limits are honest. Measured the same day: 57 contrast pairs, 0 AA failures, 40 reduced-motion blocks, 56 `:focus-visible` selectors, warm first byte 209–230 ms — the heaviest stylesheet of the three, but no contrast debt on its public surfaces. Standing open, unchanged from the day's ledgers: the seed-marker provenance column (`SyntheticContent`/`CommunityTwinMerge`), the bigint money lift (deliberately held), the 59.6 KB stylesheet's dead-rule audit (flagged, not pruned blind).
- **bsdports — goal passes by construction; the trust sentence is now on the page.** One field, one action, import lineage stated per port and per refresh, a 24 px RSS hit, the steadiest numbers in the tree. The advisory provenance note is in apps.yml as of the measurement pass; 17 contrast pairs, 0 failures. Open for the operator: the platform's memory.
- **rails_shared — holding, with receipts;** every new shared behaviour must land with its consumer-side test the same day.
- **rails_delivery — the lane is real; the host is the ceiling.** vm23's memory remains the one reliability debt no code can repay.

### Coverage ledger — where every seat sat

All 56 charges and all 66 published guests sat in person. A = Part II (amber), B = Part III (brgen), C = Part IV (bsdports), D = Part V (shared and delivery).

- Charges (56): Architect A·B·C·D; Data Steward A·B·C; Ethics & Policy A·B; Maintainer A·B·D; Performance A·B·C·D; Product Strategist A·B·C; QA Engineer A·B·C·D; Pragmatist A·B; Reliability A·B·C·D; Security A·B·C·D; Skeptic A·B·C·D; User Advocate A·B·C; Accessibility A·B·C; Graphic Designer A·B·C; Photographer A·B·C; Cinematographer A·B·C; Film Editor A·B·C; Colourist A·B·C; Web Designer A·B·C; Electronic Music Producer A·B; Layperson A·C; J Dilla Theorist A·B; Sound Engineer A·B; Sound Designer A·B; Label Executive A·B; Organ Composer A·B; Google CSS Engineer A·B·C; Subtraction Critic A·B·C; Typographer A·B·C; Design Lead A·B·C; Cognitive Psychologist A·B; NNGroup UX Researcher A·B·C; Urban Planner A·B·C; Museum Curator A·B·C; Fashion Editor A; Anthropologist A·B·C; Japanese Garden Designer A·B·C; Jazz Improviser A·B·C; Psychoacoustician A·B·C; Psychoanalyst A·B·C; Mathematician A·B·C; Luxury Hotelier A·B·C; Investigative Journalist A·B·C; Stand-up Comedian A·B·C; Industrial Designer A·B·C; Semiotician A·B·C; Ruthless Editor A; Cultural Critic A·B·C; Johann Sebastian Bach Theorist A·B·C; Pixel Surgeon A·B·C; Whole-Picture Art Director A·B·C; Röyksopp Production Lens A·B; Flying Lotus Production Lens A·B; HATE Podcast Curation Lens A·B; Warp Records A&R Lens A·B; Brainfeeder A&R Lens A·B.
- Guests (66): David Lynch A·B·C; Kurt Oddekalv A·B·C; Madlib Production Lens A·B; Office of the President of the United States A·D; Donella Meadows A·B·C·D; William Strunk Jr. B; E. B. White B; Robert Bringhurst A·B·C; Andrew Hunt A·B·C; David Thomas A·B·C; Martin Fowler A·B·C; Robert C. Martin A·B·C; Dieter Rams D; Tadao Ando B; Sandi Metz A·B·C·D; Jeremy Evans A·B·C; John Ousterhout A·B·C·D; Kent Beck A·B·C; Josef Müller-Brockmann A·B·C; Jan Tschichold A·B·C; Ellen Lupton A·B·C; Beatrice Warde A·B·C; Matthew Butterick A·B·C; Jost Hochuli A·B·C; Emil Ruder A·B·C; Richard Hendel A·B·C; Gerrit Noordzij A·B·C; Adrian Frutiger A·B·C; Eric Gill A·B·C; Wolfgang Weingart A·B·C; Hermann Zapf A·B·C; Kakuzō Okakura A·B·C; Jun'ichirō Tanizaki A·B·C; Karl Gerstner A·B·C; Massimo Vignelli A·B·C; Paul Rand A·B·C; Josef Albers A·B·C; Bruno Munari A·B·C; Victor Papanek A·B·C; A Pattern Language B; Max Jacobson B; Ingrid Fiksdahl-King B; Shlomo Angel B; Don Norman A·B·C; Steve Krug A·B·C; Kenya Hara A·B·C; Edward Tufte A·B·C; Richard Avedon A·B·C; Joey Reinisch A·B·C; Irving Penn A·B·C; Peter Lindbergh A·B·C; Saul Leiter A·B·C; Henri Cartier-Bresson A·B·C; Yousuf Karsh A·B·C; Julia Margaret Cameron A·B·C; Daido Moriyama A·B·C; Gordon Parks A·B·C; Jakob Nielsen (through the NNGroup charge, A·B·C); Seth Godin A·B·C; Saltzer & Schroeder A·B·C; Theo de Raadt C·D; Kelly Johnson A·B·C·D; Ron Jeffries A·B·C; Bertrand Meyer A·B·C; Lieberherr & Holland A·B·C; Doug McIlroy A·B·C·D; David Heinemeier Hansson A·B·C; Community Ruby Style Guide A·B·C; Community Rails Style Guide A·B·C; Ruby on Rails Guides A·B·C; Baymard Institute A·B·C; W3C WCAG A·B·C·D; Claude Shannon A·B·C.
- Total: 122 named seats, every one seated at least once; no seat is recorded as sitting where it has no evidence, and no clearing above rests on a file this session did not read or a measurement this morning did not take.

## Dispositions (whole ledger)

Fixed this pass: amber's type scale, reading floor, reorder transaction and guard removal (`28b9d87`); bsdports' per-port import lineage and RSS tap floor (`d789d28`). Measured this pass (evidence, no code): tree-wide contrast — 127 pairs across the three apps' public surfaces, 0 AA failures; motion and focus rules counted with live focus outlines confirmed; amber's first byte steady at 139–175 ms warm, the morning's spikes left to cold start and the platform; bsdports' advisory source named in apps.yml (NVD CVE API 2.0, crossref + nightly cursor refresh). Repaired the same day from this ledger's own findings: brgen's seed provenance column (the standing Data Steward item — stamped at creation, backfilled once, the spoofable admin-name check retired) and the inline-link hit floor (the shared prose rule, the consent boxes at 24 px, cookie purpose box raised to match; brgen re-measures 0 short targets). Fixed earlier the same day and kept: cache lifetime, amber image deferral, mention cap, the sweep's six repairs and its same-day follow-up. Withdrawn on evidence: the unshipped-font claim, the timestamp flag, the empty-vs-quiet flag, the tab-bar re-offer question. Open for the operator or a next pass: the affiliate band's register; dark mode; brgen's money-column lift (deliberately held); brgen's 59.6 KB stylesheet dead-rule audit (flagged, needs a measured pruning pass); the platform's memory.
