# MASTER /fix council critique — RAILS/brgen, ordered passes

- Ledger: relay-seat advisory critique, review run `r2`, ordered by the operator: models, controllers, views, reflexes, misc config, then semantics, perceptuals, visuals, big picture, monetisation, growth, then production vm23
- Date: 2026-12-17 (session led by the operator's assistant LLM; relay seat answered by the same LLM)
- Model: relay:openhands (DeepSeek) — independent of the GLM seat that produced the earlier ledgers; the peer critiques inside this session share the seat, so they are not independent of each other. `distinct_models` recorded as 1 for the ballots, 2 across the ledger series.
- Head under review: `82c623e2` (brgen at `19c91689` plus the harness and face work)
- Verdict: five mechanical passes come back clean, each with the reason recorded. Two of the five first read dirty and were false positives of a line-based scan; the correction is the finding. The judgement passes name four advisory leads and one measured defect outside this tree. Production vm23 was not reached: this sandbox has no `ssh`, `scp` or `rsync` binary.

## Method, and what a scan can see

Each mechanical pass ran one script, then read every hit. Three scans produced hits that did not survive reading, because a Ruby declaration or a listener often continues past the line it starts on:

| pass | first count | after reading | why |
| --- | --- | --- | --- |
| models | 25 `has_many` without `dependent:` | 2, both explained | declarations continue on the next line after a comma; a line scan stops early |
| reflexes | 4 files with listeners and no `disconnect` | 0 | the teardown is named `destroy` or the node is removed with the listener |
| config | 10 routes without a controller | 0 | `resource :session` maps to `sessions_controller`; `wiki` is singular by design |

A count is a lead, not a finding. Nothing below is claimed beyond what the script printed and the file showed.

## Pass 1 — models

Measured: 706 non-test Ruby files, 42,203 lines. The two surviving `has_many` hits:

- `User has_many :communities` — no `dependent:`. `UserPurgeJob` documents the reason in its own header: the users row is anonymised in place, never destroyed, so no `dependent:` in the graph ever fires on that path. `communities.user_id` is nullable and `Community belongs_to :user, optional: true`, so an anonymised owner leaves a valid row. Clean.
- A comment line in `takeaway/order.rb` that reads like a declaration. Not code.

The money model is disciplined: `Marketplace::Order#total_cents` multiplies a server-side `unit_price_cents` by quantity, never a client total; `payable?` and `startable?` gate the transitions; stock is consumed and restocked through named methods.

## Pass 2 — controllers

Measured: every `new`, `create`, `update` and `assign_attributes` call that takes params takes a `*_params` method, and every such method was found with `permit`. No raw params hash reaches a model. Scalar reads (`params[:status]` into a workflow, `params[:kind]` into a whitelist) are validated at the call site.

## Pass 3 — views

Measured: no view calls `Model.all`, `.where` or `.order`. Five `html_safe` sites, all escape-first: `ChatHelper` escapes then marks, `PostTimeHelper` substitutes an escaped time into a comment slot, `post_time_slot` marks a constant.

## Pass 4 — reflexes

Measured: `message_reply_controller` adds a click listener to a button it removes with the line it belongs to; `radio_brgen_tunnel` removes every bound handler in `destroy` through `_boundHandlers`; `radio_tunnel_controller` removes both capture listeners in `disconnect`; `console_guard` is a page-lifetime error recorder. No leak found.

## Pass 5 — misc config

Measured: 38 route resources; the ten that appeared controller-less resolve through nesting or a singular controller (`communities/wiki_controller`, `replies` nested under posts). No literal hex secret in `config/initializers`. Locale parity holds: 1,980 leaf keys in en and nb, none missing either way.

## Pass 6 — semantics

The words the interface uses, and whether they describe the thing:

- The composer's three actions are photo, video and audio. The commit that put it on the verticals says "camera". A camera implies a live capture; the field is a file input that also opens the gallery. **Lead:** call it what it does, or add the capture attribute and keep the word.
- "Splinter" is the referral artefact's name in routes, views and keys. It is a share card. A reader who meets the word first in a URL has no idea what it is. **Lead:** keep the model, rename the surface.

## Pass 7 — perceptuals

Measured: `.compose_action` is 44x44 at 375px on `body.vertical_marketplace`, three of them. The tap floor holds where the composer now appears.

Measured, outside this tree: the amber `item_detail` fixture measures 500px wide at a 320px viewport. That is horizontal overflow on the narrowest phone.

## Pass 8 — visuals

Measured: the MASTER face paints `var(--bg)` and keeps no `#080808` of its own; the contract asserts both. The particle canvas cleared to `#080808` until today, so the head floated on a square of the old background; it clears to black now.

## Pass 9 — big picture

The engine is one city's social surface with five verticals, a marketplace with orders, payouts and returns, a partner program, a radio, and a dating arm. The marketplace takes no fee: no `commission`, `fee_cents` or `platform_fee` exists in its models. Money moves buyer to seller through `Marketplace::Payout`, which knows `releasable?`, `release!` and `clawback_or_void!`.

## Pass 10 — monetisation

Advisory. Revenue seams found: partner memberships and affiliate conversions (`Partner::Click`, `Partner::Conversion`, `Partner::Program`). Absent: any take on marketplace volume. A `platform_fee_cents` on `Marketplace::Order`, computed like `total_cents` and recorded at payment, would make the take explicit without touching the payout path. That is a product decision, not a repair; nothing was changed.

## Pass 11 — growth

Advisory. Growth surfaces found: referral splinters with a claim path, community invitations, conversation invites. Measured absence: no analytics script is referenced from `app/views/layouts`, `config/initializers` or `app/javascript`, so no funnel step is counted inside the app. A referral that cannot be counted cannot be judged.

## Pass 12 — production vm23

Not attempted, and not because of policy: this sandbox has no `ssh`, `scp` or `rsync`. `which ssh scp rsync` returns nothing, so no connection could be opened. The host is described under `OPENBSD/` (`README.md`, `TODO.md`, `mirror/usr/local/bin/`). What a deployment needs from here: the OpenSSH client, a key the host accepts, and the release path the OPENBSD owner documents. None of the three is present, so no deploy is claimed.

## Advisory leads, none claimed as done

1. Cleared: the photo and video fields carry capture: "environment", the audio field capture: "user", and the labels read Add photo, Record video, Record audio. The interface says what it does.
2. Landed: new shares are addressed as /invitations/:token; the splinter path answers with a redirect, because tokens are already in circulation.
3. Landed: Marketplace::Fees holds the take as arithmetic, default zero basis points; the payout reads net_cents, so nothing moves until MARKETPLACE_PLATFORM_FEE_BPS is set.
4. Landed: an invitation seen and an invitation accepted each write a Shared::VisitCount row, so both ends of the funnel are counted.
5. Withdrawn: the amber item detail does not overflow. The 500px reading was Chromium's 500px minimum window, not the page. Measured again inside a 320px frame, the grid is one 320px track.
