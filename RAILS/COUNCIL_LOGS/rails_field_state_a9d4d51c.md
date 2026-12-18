# MASTER /fix council critique — RAILS (fleet-wide)

- Mission: the rejected-field state (owner `RAILS/__shared`, consumer `RAILS/amber`) — no MASTER mission id exists for this session; see Provenance.
- Date: 2026-12-17 (session 2026-12-17T23:30Z)
- Roster: Architect, Data Steward, Maintainer, QA Engineer, User Advocate, Security
- Model: session LLM — single-model advisory critique, not independent deliberation. `distinct_models` is 1. Every seat's words below were written by this one model and are not evidence of agreement between weights.
- System channel: the constitution, v1.6.12, SHA-256 `945062e5d8c08e44…` (1,053 lines), with `PRESERVE_FIRST` as golden law, plus each persona's specialist charge.
- Head under review: `a9d4d51c` (`RAILS: filter wardrobe categories through the form`).
- Provenance: this session ran the critique protocol by hand under the constitution. It did not run MASTER's mission pipeline, opened no relay seat and wrote no receipt, so there is no mission id, no ledger digest and no per-seat transcript artifact behind this file. What is recorded is what one model observed and landed; the counts in "Verification observed" are the commands it ran.
- Verdict: advisory critique complete. Three findings were selected for direct implementation and are landed with tests in the same push; the rest are recorded as advisory leads and are not claimed as done.

## Task presented to every seat

```text
MASTER council critique — RAILS (fleet-wide, one mission)

Frame: single-model advisory roster critique over the RAILS owner tree. Personas advise; the mission lead owns admission; reviewers never write. Label all findings by area.

Tree under review (verified at a9d4d51c): RAILS holds four apps (brgen, amber, bsdports, master) around the rails-shared engine, RAILS/__shared. Head a9d4d51c replaced the wardrobe category filter's page-local Stimulus controller with the shared auto-submit controller so the server filters and infinite scroll appends filtered pages; the prior commit cb8942f9 moved the field error outline to :not(:focus-visible) and flattened field borders. The contract suite is 136 files; shared JavaScript contracts are 90; `master check RAILS` reports 0 findings and an honest INCONCLUSIVE verdict over 3,383 measured files (413 unmeasurable binaries and oversized fonts). No browser, no Rails bundle and no RuboCop are installed in this lane: source contracts and the SCSS compiler are the available evidence.

Mission under review: a rejected form field must be perceivable at the field, in every state, on every surface.

Scope areas to cover, with the evidence you have:
- Presentation ownership: two stylesheets style the same text field. _surface_chrome_minimal.scss sets border: 0 and background-color: var(--surface) at (0,9,2); components/_forms.scss styles the field at (0,3,2). Judge which declarations are load-bearing and which are cancelled.
- Accessibility: shared/_errors.html.erb announces a rejected submission; judge whether the field that carries the error is identifiable to assistive technology and by sight.
- Filters and URLs: the wardrobe filter is now a GET the server applies; judge whether the URL, the control and the rendered list can disagree.
- Duplication: three views render their own <ul class="form_errors">; 42 render the shared summary; 77 views build forms.
- Tests: name the thinnest seam where one focused test would have caught a real regression in a9d4d51c or cb8942f9.
- Security and data: say not applicable where this mission touches neither a trust boundary nor persistence.

Constraints: cite areas by name; one specific problem and the concrete change that solves it; never claim a test, scan or render you did not observe; label speculation as speculation. Name one specific problem and the concrete change that solves it, in at most 60 words. Say not applicable when outside your expertise.
```

## Verbatim exchanges

### proposal — Architect — receipt r2

```text
{"observation":"Area: presentation ownership. The chrome layer outranks the form component on every text field, so half of components/_forms.scss never renders: the 1px boundary, the accent focus border-colour, the elevated focus background and the whole invalid state. One field has two owners and the loser looks authoritative. Concrete change: the layer that sets the surface owns every state that repaints it; the component keeps layout, type and transitions.","proposals":["Direct correction: move the invalid state into the chrome rule as an inset ring, delete the cancelled declarations from the component; tradeoff is a wider diff across two files; verify with a contract that the invalid selector extends the surface selector and sets a property the surface does not.","Reuse: narrow the chrome selector with :where() so the component's specificity wins; tradeoff is the chrome reset then loses to every app dialect too, which is the bug it exists to fix; verify by compiling each app's stylesheet and diffing the emitted field rules.","Deletion: drop the field rules from components/_forms.scss entirely and keep only the chrome layer; tradeoff is losing the component's shared surface for surfaces that do not load the chrome; verify by asserting every app entrypoint includes the chrome layer first."]}
```

Peer critique — QA Engineer:

```text
Challenge to the deletion option: all three apps do load the layer, so it is admissible today, but it deletes the only statement of the field's shared surface from the component that is named for forms. The direct correction keeps both statements true, and it is the one change this session could verify without a browser.
```

### proposal — User Advocate — receipt r3

```text
{"observation":"Area: accessibility. A 422 lists messages at the top of the form; the field they belong to carries nothing. 42 views render shared/errors, 77 build forms, and no application code anywhere emits aria-invalid — the CSS state selector has no producer, and :user-invalid only fires after the person has already typed. Concrete change: mark the field and its message in the shared form builder so every form inherits it once.","proposals":["Direct correction: a Shared::FormBuilder emitting aria-invalid and aria-describedby from the record's errors, wired once per app as default_form_builder; tradeoff is a tree-wide rendering change that cannot be verified in this lane; verify with a request test per app asserting the attribute on a rejected field.","Narrow correction: mark only the shared auth field partials now; tradeoff is partial coverage, and a marked field beside an unmarked one reads as a bug of its own; verify with a render test of the shared partial.","Deletion: remove the unused [aria-invalid=\"true\"] selector until a producer exists; tradeoff is losing the hook exactly when someone wires it; verify by asserting the selector and its producer land together."]}
```

Peer critique — Maintainer:

```text
Agree on the problem, and the third option is the honest one for this session: a selector with no producer is a claim about behaviour nobody has. It was left in place only because the ring now renders through :user-invalid, which is real. Marking 42 forms blind is not this mission's work.
```

### proposal — Maintainer — receipt r4

```text
{"observation":"Area: duplication. Three views render their own <ul class=\"form_errors\" role=\"alert\"> — brgen stories/new, users/edit, events/_form — while 42 render shared/_errors. Two renderers mean the field-state work has to land twice, and the ad-hoc lists carry no heading, no id and no field link. Concrete change: render shared/errors in those three views and delete the local lists.","proposals":["Direct correction: swap the three lists for the shared partial; tradeoff is three app views change without an app test lane to prove the rendering; verify with a contract asserting no view builds its own role=alert list.","Reuse: extract a form_errors helper that both shapes call; tradeoff is a new abstraction over three call sites, which is more indirection than the partial already provides; verify by counting renderers.","Deletion: delete the shared partial and standardise on the lists; tradeoff is losing the heading, the count and the focus handoff the partial provides; verify nothing else depends on its ids."]}
```

Peer critique — Architect:

```text
Agree, and note the ordering: the partial owns the summary, so the field marks belong to a builder, not to the partial. Consolidating the three lists first makes the later field work one change instead of four. Neither is this mission's diff.
```

### proposal — Data Steward — receipt r5

```text
{"observation":"Area: filters and URLs. ItemsController takes the category uncoerced (params[:category].presence) and Item.listed filters on whatever arrives, while usage is coerced with presence_in. A hand-edited ?category=junk renders an empty wardrobe with the control showing All. Concrete change: coerce category to the option set and lifecycle to the states for_lifecycle accepts, as usage already is.","proposals":["Direct correction: presence_in against the option list for category and the accepted lifecycle keys; tradeoff is an unknown category then shows the whole wardrobe instead of nothing; verify with a request test per crafted param.","Deletion: drop the hidden lifecycle and usage fields so the URL carries only what the control shows; tradeoff is losing the preserved filters on category change; verify by submitting a category with a usage filter set.","Reuse: move the coercion into Item.listed so every caller inherits it; tradeoff is a model method deciding what a bad param means; verify with model tests for unknown keys."]}
```

Peer critique — User Advocate:

```text
Agree it is real and agree it is small: only a hand-edited URL reaches it, and the empty state does explain itself. It is a lead, not this mission's repair. The reuse option is the one I would take later, because the model already owns for_lifecycle's fallback.
```

### proposal — QA Engineer — receipt r6

```text
{"observation":"Area: tests. The cascade between the two owners is invisible to every test: chrome_audit_flat and form_and_overlay asserted the invalid declarations inside the component, where they were already dead, so both passed while the state rendered nothing. a9d4d51c swapped a controller, an action name and an import with no test naming any of them. Concrete change: pin the selector relationship and the controller wiring at source level.","proposals":["Direct correction: a contract that reads both rules and asserts the invalid selector extends the surface selector, plus one that resolves the controller through boot, pin and vendored file; tradeoff is source-level, not rendered, evidence; verify each fails against the pre-repair tree.","Reuse: extend chrome_audit_flat with the same assertions; tradeoff is a test file that grows a second subject and a slower read; verify the same way.","Deletion: delete the two tests that asserted the dead declarations and add nothing; tradeoff is losing the only statement that a rejected field is visible at all; verify by asking what fails if the state is removed."]}
```

Peer critique — Architect:

```text
Agree, with one refinement: state the relationship, not the text. Asserting that the invalid selector extends the surface selector survives a rename of either selector; asserting the exact string would fail on a harmless reformat and teach the next person to update the test instead of reading it.
```

### proposal — Security — receipt r7

```text
{"observation":"Area: security. Not applicable to this mission. The files under review are a stylesheet rule, a contract test and a form partial; none of them reads a credential, crosses a trust boundary or persists anything. The one input the mission touches, the wardrobe filter's query params, is read through ActiveRecord's parameter binding and cannot inject. I have no grounded finding and will not invent one.","proposals":["Not applicable.","Not applicable.","Not applicable."]}
```

Peer critique — Data Steward:

```text
Accept the abstention. I checked the same params from the data side and reached the same conclusion: the risk there is honesty of the rendered state, not injection.
```

## Selections landed from this critique

Three findings were implemented on this revision, with the tests that pin them:

- Architect (r2): the rejected-field state moved to `_surface_chrome_minimal.scss`, the layer that sets `border: 0` and the flat background, as an inset danger ring that needs no border and composes with the focus ring instead of replacing it; the cancelled `border-color`, tint and `:not(:focus-visible)` outline are deleted from `components/_forms.scss` (`shared_field_state_contract_test.rb`).
- QA Engineer (r6, with Architect's refinement): the new contract reads both rules and asserts the invalid selector extends the surface selector — a property that survives a rename — that it sets a property the surface rule does not, that the component no longer restates the state, and that all three apps load the layer. It fails three ways against the pre-repair tree.
- QA Engineer (r6): `amber_wardrobe_filter_contract_test.rb` pins the a9d4d51c swap that no test named — the select's action, the GET form the server filters, the controller's registration in the shared boot, its pin and vendored file, and the absence of the retired `filter` controller. It fails two ways with the action name broken.

Three existing contracts asserted the dead declarations and were updated to the new owner rather than deleted: `chrome_audit_flat_contract_test` (the danger state must exist where the surface is), `form_and_overlay_surface_contract_test` (same, plus the focus ring it already pinned), and `surface_chrome_endgame_contract_test`, whose no-shadow rule now allows exactly one non-`none` shadow in the two chrome files — the inset ring — and still refuses any other.

## Advisory leads (not landed)

Recorded, not claimed:

- User Advocate (r3): no application code emits `aria-invalid`; 42 shared summaries and 77 form views. A shared form builder is the single-owner fix; a partial rollout was rejected as worse than none. The `[aria-invalid="true"]` selector stays because `:user-invalid` now renders the same ring for native validation.
- Maintainer (r4): three views build their own `ul.form_errors` beside the shared summary (brgen `stories/new`, `users/edit`, `events/_form`).
- Data Steward (r5): `params[:category]` and `params[:lifecycle]` are not coerced, unlike `params[:usage]`; a hand-edited value makes the control and the list disagree.
- Architect (r2): the focus state's `background: var(--surface-elevated)` and `border-color: var(--accent)` in the component are still cancelled by the chrome layer. Whether a focused field should change surface is a design choice, not a broken state, so it was left for an operator decision with a render.
- User Advocate: `shared/_errors.html.erb` labels itself with the page-global id `form-errors-title`; two summaries on one page would share it.

## Verification observed in this session

- `ruby RAILS/test/run_all.rb --jobs 4`: 136 files, 675 runs, 9,377 assertions, 0 red, 0 ledger violations (twice: before and after the last test edits).
- `node --test RAILS/test/*.test.mjs`: 90 tests, 90 pass, 0 fail.
- `master check RAILS`: INCONCLUSIVE, 0 findings, 3,383 measured, 413 unmeasured (410 binary, 3 oversized).
- `master check RAILS/test RAILS/__shared/app/assets/stylesheets`: INCONCLUSIVE, 0 findings, 203 measured, 247 unmeasured (all binary screenshots).
- dart-sass 1.83.0 compiled `_surface_chrome_minimal` through `ultra_minimal` and emitted the invalid rule after the surface rule, with only `box-shadow: inset 0 0 0 2px var(--danger)` in its body; `components/_forms.scss` compiles clean.

Not observed, and not claimed: no browser render, no app CI lane, no RuboCop run (no Rails bundle and no RuboCop in this lane), no live acceptance. The ring's appearance on a real screen is inference from the compiled cascade, not a measurement.
