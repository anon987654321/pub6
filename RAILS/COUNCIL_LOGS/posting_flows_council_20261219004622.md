# Council critique: posting flows across the fleet

**Log id:** 20261219004622 · **Date:** 2026-12-19 (UTC) · **Subject:** making
posting on amber, brgen, the brgen verticals, and bsdports simple, quick, and
natural — precedent research plus a flow-by-flow council critique.

**Method, stated honestly.** The repo clone was lost in this sandbox's
recycle before this session, so this critique is grounded in two evidence
sources, not a fresh read of the tree: (1) live production captures —
brgen.no, brgen.no/posts/new, markedsplass.brgen.no, and
markedsplass.brgen.no/listings/new?kind=goods, fetched today; (2) the
surviving session records (`rails_receipt_lane_glm_20261218.md`,
`pub6_wishlist_batch4.md`, lane receipts). No law IDs are cited — the
constitution is not at hand and none are invented. amber and bsdports have no
host reachable from this sandbox, so their sections rest on the contract-test
and receipt evidence named inline, and say so where they infer. When the
clone is restored, every disposition below lands as its own boundary; nothing
here requires rethinking a law.

---

## Part 1 — Precedent research

### Craigslist: the taxonomy is the spine (captured live)

The posting funnel begins with one question — "what type of posting is this:"
— and twelve flat choices (`post.craigslist.org`, captured 2026-12-19). No
account gate precedes it; "log in / create account" are visible but optional.
Three lessons transfer directly: intent is captured **early and pairwise**
(offered/wanted is a hard split, and buy/sell doubles it with an owner/dealer
axis); catch-alls like "community" take a wider funnel with no split; and
everything downstream — fields, moderation surface, even fees — is
conditioned on a known type from the first interaction. The cost is also
instructive: misclassification at step 1 sends the poster down the wrong form
with no correction point until the category page.

### NN/g on progressive disclosure: two levels, not four

Nielsen Norman Group's article (`nngroup.com/articles/progressive-disclosure/`)
puts numbers on wizard depth: designs beyond two disclosure levels "typically
have low usability"; staged disclosure (wizards) suits linear, independent
steps and "fails when steps are interdependent"; fields belonging to a later
task phase should be deferred, and advanced options belong behind controls
with "strong information scent." Applied here: a media step plus a details
step is the right shape; a fourth review step is the ceiling; and any choice
that changes the meaning of an earlier step (like picking a listing kind
after photographs) is an interdependence the wizard hides.

### GitHub issue forms: structure raises quality without adding accounts

GitHub's docs (`docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests`)
describe templates whose purpose is to "help contributors create high-quality
issues": typed inputs, validation before submission, and every contributor
seeing the same scaffold. For a technical community, structure is not
friction — it is the thing that makes the resulting thread answerable.

### Discourse drafts: the composer is a place you can leave and return to

Discourse's drafts feature (meta topic 13720, implemented 2018 after being
shelved as "just a narrow power user feature that benefits few") puts a
Drafts tab under Activity in the profile with "Resume" and "Remove" actions,
auto-saves composer content in the background — confirmed on that topic for
both topics and messages ("This is already the case") — keeps drafts
entirely private, and cleans up anything older than 180 days. It also draws
the scope line: one new-topic draft may be in flight at a time, but reply
drafts are unlimited. The underlying lesson: composition is an interrupted
activity — email roundtrips, kids, dinner — and a composer that loses state
on interruption is a composer people abandon.

### Two principles the live fleet already proves

The captures themselves document the fleet's existing strengths worth naming
before any critique: guest posting without an account ("gjester kan poste
uten konto"), anonymous-by-default with late identity attach ("Poster som
anonym. Logg inn for å bruke navnet ditt"), photo-first listing creation with
camera coaching ("Vis hele varen · Naturlig lys · Ta med feil og mangler ·
Første bilde = forside"), and a live 500-character counter in the feed
composer. These are the right instincts; the critique below defends them and
fills the gaps around them.

---

## Part 2 — Council critique, by flow

For each flow: the recorded current state, what the council keeps, the
friction found, and the smallest boundary that fixes it. Commit-shaped —
each recommended boundary is one reviewable change.

### F1 · Guest discovers the door (brgen.no)

**Current.** Three entry points converge on `/posts/new`: the header CTA
"Post til Bergen", the bottom-nav compose icon, and the empty state "Vær den
første – gjester kan poste uten konto." The marketplace hub mirrors this with
"Selg" in the category bar, a kind picker, and "Selg noe" in its empty state.
**Keep.** Funnel redundancy; the guest permission is stated before any
commitment is asked. **Friction.** None material. **Disposition: keep as
built.**

### F2 · Guest's first post (`/posts/new`, two-step)

**Current.** Step 1 "Start med media" offers photo/video/audio capture plus
an "Uttrykk" style selector ("Ingen", "Portrett", "Landskap", "Storfilm");
step 2 asks community, neighborhood, "Tittel", "Tekst" — with no character
limits shown and no preview step. Anonymous is the default with "Logg inn"
offered only "for å bruke navnet ditt."
**Keep.** Media-first ordering (media is the product); anonymous-by-default
with identity as an upgrade, which is the single most natural choice on the
whole page.
**Friction 1 — the style selector has weak scent.** "Uttrykk" sits before
title and text on every composer, yet it is an advanced option by NN/g's
definition; on the marketplace listing form it appears again alongside
camera capture. A poster deciding what to say does not want to choose an
expression style first.
**Friction 2 — inconsistent limits.** The feed dialog shows a live
"et Live-innlegg rommer 500" counter; the page composer shows none. The
surprise arrives at submit.
**Friction 3 — production data bug.** The community list offers both
"Food" and "Mat", "Music" and "Musikk" as separate entries — captured today
on `/posts/new`. Untranslated duplicates in the picker are visible to every
first-time poster and undermine trust in every other step.
**Boundaries:** move "Uttrykk" behind a clearly labeled disclosure inside the
media step (one); carry the same live counter into the page composer (two);
deduplicate the community list and name its locale rule (three — smallest
boundary in this log, and the one every guest sees).

### F3 · The two-composers problem

**Current.** The feed's "Opprett innlegg" dialog (placeholder "Hva skjer i
Bergen akkurat nå?", B/i/• formatting, Anon toggle, live counter) and the
`/posts/new` page composer are two different surfaces doing one job, with
different fields and different limits.
**Critique.** A returning poster cannot build one mental model of "where I
post." The task analysis is the same act — say something to the city — so
NN/g's advice about choosing splits from task analysis, not features, says
these should be one surface.
**Boundary (larger, one commit):** make the dialog the composer; its media
section collapses the two-step page flow, and `/posts/new` becomes the same
Stimulus controller at full width. Until then the fleet has two UXes to keep
consistent, and they will drift — the counter mismatch already proves it.

### F4 · Marketplace listing, step by step (markedsplass)

**Current.** Four steps: "1 Bilder", "2 Detaljer", "3 Sted", "4 Se over".
Step 1 pairs camera capture with a dismissible coaching strip and "Første
bilde blir forsiden"; step 2 re-asks the kind ("Hva legger du ut?": Ting /
Jobb / Bolig / Oppdrag) after "Tittel" and before "Pris (kr)"; step 3 adds
place, delivery estimate ("I dag i Bergen" … "Hentes"), and fulfillment;
step 4 renders fallbacks like "Annonse uten tittel", "Pris ikke satt" and
offers "Lagre utkast".
**Keep.** Photo-first with coaching is the best-practice listing funnel, and
the review step that mirrors the post ("Se over") instead of interrogating
again is exactly right.
**Friction 1 — kind asked twice, and late.** The hub already collected the
kind in the URL (`/listings/new?kind=goods`); step 2 asks it again. Worse,
by NN/g's interdependence rule, a poster who photographs a sofa and only
then realizes this is a "Jobb" listing must redo step 1's meaning — the
wizard hides the dependency until it hurts. Craigslist collects type before
anything else for exactly this reason.
**Friction 2 — nothing is marked required.** No asterisks anywhere; the
review fallbacks imply title, price, and place all start empty. Tolerance is
good, but the poster learns the contract only at the end.
**Boundaries:** stop re-asking the kind when the URL already carries it —
render it as a confirmation chip with an escape hatch, and move any residual
kind choice to the very front of step 2 (one); mark required fields at
entry, keeping the review fallbacks as the safety net rather than the
contract (two).

### F5 · Drafts: the killer flow is the email roundtrip

**Current.** "Lagre utkast" exists only at step 4 of the listing flow; the
post composer shows no draft affordance at all. The offline banner promises
reading persistence only ("Det som allerede vises, kan fortsatt leses").
**Critique — this is where natural dies.** The fleet's most natural choice,
guest-posting with late sign-in, collides with its weakest machinery: a
guest writes 480 characters, hits the name wall, follows "Logg inn" into the
magic-link email roundtrip (bsdports receipts record the 15-minute one-shot
link; the session-boundary receipts record per-app session machinery) — and
returns to an empty composer. Composition is an interrupted activity
(Discourse's whole drafts model), and email is the longest interruption in
the product. The bsdports receipt capture shows the loss mechanism directly:
the magic-link mailer renders a full HTML page while the poster's text sits
in a browser that has moved on.
**Boundary (highest value in this log):** autosave every composer to
`localStorage` under a per-form key, silently, and greet the return with a
resume chip — "Utkast klart: [title] · Fortsett / Forkast" — so the
magic-link roundtrip, the offline gap, and the accidental refresh all become
non-events. Pair it with an explicit "Lagre utkast" button at every step of
the listing stepper, not only the last. One controller, shared via the
engine, per-app receipts — a batch-shaped boundary exactly like the ones the
wishlist already maps.

### F6 · Errors: mirror at the end, validate at the point of entry

**Current.** Validation feedback surfaces as review-step fallbacks ("Pris
ikke satt", "Sted ikke satt"); no field-level error states appear anywhere in
the captures.
**Critique.** The review-as-mirror concept is right, but a mirror is not a
gate: by the time "Annonse uten tittel" appears, the poster has re-read four
steps to find the mistake. Field-level errors at the point of entry are the
established form-design baseline, and per-step validation keeps the wizard's
promise — a step that says "Fortsett" should mean the step is done.
**Boundary:** validate each step on "Fortsett", render inline messages, keep
"Se over" as a mirror with no new blocking.

### F7 · Sign-in: keep it late, make it round-trip-safe

**Current.** Magic-link, one-shot, 15 minutes (bsdports receipt); brgen
offers sign-in only to attach a name; the notification prompt "Vil du få
beskjed når noen svarer deg?" is timed at the moment of posting intent —
well judged.
**Critique.** The friction is not the magic link; it is the return path.
**Boundary:** after sign-in, land back on the composer with state restored
(this pairs with F5's autosave and needs a return-to param on
`/session/magic` acceptance). One-line-plus-test boundary per app.

### F8 · bsdports: structured posts, passwordless identity

**Grounding, stated.** No bsdports host resolves from this sandbox; this
section rests on the receipts — Norwegian-language magic-link mailer with a
branded HTML shell ("BSDports"), `passwordless_sessions_test` and
`bsdports_social_check_test` in the contract suite — and on the app's
domain (ports and packages discussion).
**Precedent.** GitHub's issue forms show that typed, validated structure
raises contribution quality without an account wall. For a ports audience
the natural template set is small: a port submission (name, category,
version, patch or Makefile link, tested-on), a problem report (port,
version, error, build log excerpt), and an announcement. The "Anon"-style
late identity already proven on brgen fits a technical crowd equally well:
post first, attach the mailbox when they want replies.
**Boundaries:** a kind-first entry ("Nytt / Port / Rapport / Kunngjøring")
with typed fields and client-side presence checks, mirroring the marketplace
kind machinery the fleet already has — the shared engine makes this one
boundary, not one per app.

### F9 · amber: capture-first, with the erasure contract visible

**Grounding, stated.** amber has no reachable host; the evidence is the
contract suite: `amber_photo_camera_contract_test.rb` (11 runs, 70
assertions), `amber_wardrobe_filter_contract_test.rb`,
`amber_erasure_contract_test.rb`, `amber_architecture_coverage_test.rb`
(lane receipts, 2026-12-18). The most reasonable reading is an app whose
core act is capturing and styling photographs of clothing — and whose photo
pipeline is the "Uttrykk" style selector ("Ingen / Portrett / Landskap /
Storfilm") that appears on the brgen and marketplace composers, presumably
via the shared engine. That reading is marked as inference; correct it
against the tree when the clone is restored.
**Critique if the reading holds.** Two things. First, naming: "Uttrykk"
("expression") does not tell a poster what will change about their photo,
and "Storfilm" ("cinema") is charming but scent-free; a one-line caption
under the selector — what each style actually does to the image — would cost
nothing. Second, trust: an erasure contract as strong as a dedicated
contract test deserves to be user-visible at capture time — "Du kan slette
bildet når som helst" on the capture screen converts a legal guarantee into
posting courage. For a wardrobe app, posting *is* photographing yourself;
courage is the bottleneck.

### F10 · Cross-cutting trust surface

**Current.** The city switcher sends posters to deliberately misspelled
sister-city domains (cardff.uk, denvr.us, wshingtondc.com — captured today,
three places on the marketplace shell); the cookie dialog offers "Avslå" as
a full-value peer of "Godta"; the affiliate disclosure is present and honest.
**Critique.** A posting flow asks strangers to publish a price, a photo,
and a location; every doubt elsewhere on the page taxes that willingness.
The misspelled domains are presumably intentional (availability), but to a
first-time poster they read as phishing. Recorded here because it is the
highest-leverage trust item adjacent to posting; its fix is a host-brand
page or a legal-name line on each city shell, not a posting boundary.
**Disposition: record, assign elsewhere.**

---

## Part 3 — Priority ranking

Quick wins (data or copy, no architecture):
1. Deduplicate the community list (Food/Mat, Music/Musikk) — F2.
2. Live counter on the page composer — F2.
3. "Lagre utkast" button on every listing step — F5 (the explicit-button half).

Boundaries (one commit each, per-app receipts, shared engine where noted):
4. Composer autosave + resume chip (shared controller; survives the
   magic-link roundtrip) — F5/F7. Highest value in this log.
5. Sign-in return path preserves composer state — F7.
6. Kind confirmation chip instead of re-ask in the listing stepper — F4.
7. Per-step inline validation, review stays a mirror — F6.
8. One composer instead of two (dialog is the composer) — F3.
9. bsdports kind-first structured submission — F8.
10. "Uttrykk" behind a labeled disclosure with a caption per style — F2/F9.

Explicitly kept as built: guest posting without accounts;
anonymous-by-default with late identity attach; photo-first listing creation
with camera coaching; the "Se over" mirror step; the 500-character feed
discipline; the notification prompt's timing.

---

## Part 4 — Receipts and limitations

Evidence: live captures of brgen.no, /posts/new, markedsplass.brgen.no, and
the listing form (2026-12-19); post.craigslist.org capture (2026-12-19);
nngroup.com/articles/progressive-disclosure/;
docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests;
meta.discourse.org/t/drafts-view-in-profile/13720; lane receipts
(`lane/receipts/`) and session records under `download/` for bsdports and
amber contract facts. Limitations: the repo clone was lost in the sandbox
recycle before this session, so no law IDs or INDEX rows are cited (none are
invented), amber's product reading is inference from contract-test names and
is marked as such, bsdports has no reachable host, no thumb-reach citation
is made (the attempted NN/g thumb-zone fetch 404'd on 2026-12-19, so
thumb-reach claims are kept qualitative), and Landing is blocked until the clone is restored (remote URL needed);
this file is written in council-log form with a 20261219004622 id so it can
drop into COUNCIL_LOGS verbatim once the tree is back, with the INDEX row
added then.
