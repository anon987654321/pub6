# /fix and council critique: all trees, Claude lead

Date: 2026-12-18
Lead model: Claude Opus 5.5 (Anthropic), hosted agent session.
Base: `db89894`. Pass head: `6669175`.
Constitution: v1.6.13, governing SHA-256 968cb7276bff.
Publication: direct to main under MAIN_PUBLICATION_AUTHORITY, through the
session's authenticated GitHub integration. An operator-pasted token was not
used.

Verdict: INCONCLUSIVE. Six repairs landed and are proved by the contract
suites. Exhaustive per-file review, booted app suites and rendered review of
the changed views are missing.

## Method

1. Native `master fix RAILS` started with `MASTER_MODEL=relay:claude-opus-5-5`.
   The relay admission probe passed (`model0: ... synthetic repair: PASS`) and
   pass 1 reported `findings 0 files 3853`. The run was then stopped.
   Answering one relay request per file read across about 4,400 files exceeds
   what one session can hold, so the run would end without a plateau.
2. The rest of the session followed the manual hosted-repair path in
   MASTER/OPERATOR.md: same constitution, same gates, Claude as the lead.
3. Mechanical baseline: `master check` reported 0 findings in all five trees
   (MASTER 214, RAILS 3,417, OPENBSD 73, STUDIO 219, BIZ 12 files measured).
4. Semantic sweep: whole-repository content identity (68 groups of identical
   blobs, 112 redundant copies), then law-specific scans for DASHES,
   TRUE_MARKS, NUMBERS, AUTH and STRUCTURE.
5. Perceptual review: the committed captures in `RAILS/test/screenshots`,
   starting with groups of byte-identical images, which mark pages that
   rendered the same thing.
6. Council: the seats below are perspectives played by the lead model. This
   is single-model critique, not independent deliberation (PRODUCTIVE_DISSENT).

## Baselines and receipts

- contracts: before 144 of 145 files pass; after 144 of 145.
- contracts red: `rails_stack_contract_test.rb`, runner Ruby 3.3.6 below the
  3.4 lint target. It is the same red before and after, an environment fact
  recorded by the earlier OpenHands session, not a regression.
- master tests: 66 files pass before and after. The 4 that fail before and
  after are test_browser (webrick), test_probe (ferrum), test_layout_harness
  (sass-embedded) and test_rails_capture (capture browser). This sandbox
  cannot reach rubygems.org.
- master check after the pass: 0 findings in every tree.

## Repairs landed

| commit | law | repair |
| --- | --- | --- |
| `defdc71` | ONE_OWNER, DRY | Sessions, passwords, SSO, reactions and outbound-clicks controllers and the Session model move to `__shared`. 18 byte-identical app copies removed, 4 engine files added, 2 namespaced Shared:: classes made top-level. The wiring contract now forbids an app copy that would shadow the engine. |
| `f083610` | TRUTHFUL_INTERFACE, NIELSEN | The dating identity gate names only a configured verifier. Five captures showed "logg inn med Vipps" above a sign-in page without a Vipps button. With no verifier configured, the gate now sends the reader to the front page (a redirect back into dating would loop through new_profile). The new contract fails on the old gate. |
| `9bf9c44`, `b750401` | DASHES | 43 em dashes in rendered Norwegian templates became en dashes (visible text and ERB string literals), and so did five Ruby-built strings: the fleet-wide `<title>` joiner in SeoKit, newsletter subjects, ban notices, voucher text and tracking notices. |
| `6669175` | DASHES | `norwegian_em_dash` now also reads product templates (visible text and printed literals; comments and code are blanked). It flags the old episode view and finds 0 on the repaired tree. |

## Council critique over the pass diff

Architect. Moving the five controllers is consistent with the engine's
existing top-level controllers (AccountSettingsController,
TwoFactorSetupsController) and models (ExternalIdentity). No app customised
these copies; every blob was identical. Risk: Zeitwerk precedence between
engine and app roots is proved by precedent, not by a boot. Accepted, with
the boot named as an evidence gap.

Security. SSO, sessions and passwords keep their concerns and their
`::ApplicationController` parent per host, so each app's authentication
before_actions still apply. No route, rate limit or CSRF rule changed. The
outbound-clicks CSRF skip moved verbatim. No new surface.

QA. Each contract change was red-first where it guards new behaviour
(identity gate, template law). The app suites that assert the changed titles
and strings (amber users_profile, brgen community_page, tv_shows_and_notes,
newsletter_edition_builder) were edited, not run. That is INCONCLUSIVE until
`bin/rails test` runs on a development host.

Typographer. The en dash now separates title, city and site name, so page
titles, mail subjects and list rows read as Norwegian composition.
Blank-value placeholders now use an en dash too. Ruby demo seeds and English
JS fallback labels still carry em dashes. The seeds are demo data and the JS
defaults are overridden by server copy; both are recorded below, not changed.

Skeptic. Is the dating redirect to the front page the least surprising
answer? The alternative, a dating page saying verification is unavailable,
needs a new view. The alert on the front page states the fact in one line and
adds no surface (SUBTRACTION_FIRST). Kept. A dissent stands: a dedicated
closed state on the splash would keep the reader in context. That needs a
rendered comparison before adoption.

Maintainer. The template law carries its own reason and tests. The RAILS path
filter excludes `RAILS/master`, which speaks English. If another
English-only product joins RAILS, the filter must name it.

## Findings recorded, not repaired

- Capture lane state leak (MASTER `tools/rails/operator/capture.rb`). Every
  page opens in the browser's default context, so the ambient-chat open state
  (`localStorage` key `pub4:ambient-chat:open`) carries over between captures.
  bsdports privacy, changelog and rules show the chat panel covering the whole
  page, so they carry no perceptual evidence. The smallest repair is
  `browser.create_page(new_context: true)` per page. It was not landed because
  it changes every baseline capture and ferrum is unavailable here to prove
  it.
- The storage key prefix `pub4:` names a retired project. Renaming it resets
  every reader's chat state, so it stays until the operator decides.
- Five brgen dating captures are identical sign-in redirects. The capture lane
  has no verified dating account, so those surfaces have no perceptual
  evidence.
- `adhoc_empty_lint` and `empty_state_lint` are two owners of empty-state
  policy. Absorbing the first into the second is a cross-tree change (MASTER
  tools, RAILS shared CI, two token files) and is left to a MASTER mission.
- Nine wardrobe photos in amber are byte-identical to the shared affiliate
  placeholders. They are distinct product assets (dressing room and affiliate
  feed), so they stay.
- The amber logo SVGs live in three places by contract (`logo_contract_test`
  keeps the served copies in sync with the plates). They stay.
- `RAILS/test/screenshots` (247 files, 15 MB) is tracked by explicit operator
  decision (2026-11-13). It stays.
- DraftsController is identical in amber and brgen but absent in bsdports.
  Moving it into the engine would load it on a host without drafts, so it
  stays.

## Evidence gaps

- Exhaustive review: not every admitted file was read whole. The semantic
  sweep was law-directed, not per-file. Coverage is INCONCLUSIVE.
- App boots and app suites: not run (no gem access).
- Rendered review of the changed views: not captured (no browser).
- Independent review: none. Every seat above is the same model.
