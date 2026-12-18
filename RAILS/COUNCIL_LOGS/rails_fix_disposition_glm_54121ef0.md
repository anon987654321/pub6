# Disposition ledger — the /fix repair pass at 54121ef0

The operator said "fix all". This ledger maps every finding in
`rails_council_critique_glm_54121ef0.md` to what actually happened. Committed
without a Ruby lane (no Ruby, bundler or node in the repair sandbox), so every
fix below is inspection-provable against the tree's own conventions; the
verification debt is named per entry. Deferred does not mean denied — each
deferred row carries its implementation path.

## Fixed

| finding | disposition | commit |
| --- | --- | --- |
| Deploy lane's own gate broken: `$SRC_DIR` undefined, `OPENBSD/lib/ruby_select.sh` missing, hygiene regex blind to the `:h` sourcing form | `ruby_select.sh` restored verbatim from before f1ef8602's minimal cut (two live consumers still source it); the guard now checks the checkout root this pipeline deploys and returns like its siblings; the test resolves both sourcing forms. Widened test passes against the restored file. | b6df763f |
| `StripeBilling.sync!` drops money events silently (handle already answered true; Stripe never redelivers) | Logs the dropped subscription with what was missing (user found, plan found) before returning. `BillingPlan.find` confirmed nil-returning, so the drop path was real. | dff8f597 |
| `Fees.take_cents` rounds money in Float | Integer round-half-up implementing the documented half-cent-up contract exactly; verified against the edge cases (0, exact half, just-below). No test pinned the Float behavior (grep: none). | dff8f597 |
| Out-of-stock refund keyed on message substring `"not in stock"` | Typed `Marketplace::OutOfStockError` raised at all three sites (order.rb:288, variant.rb:53, listing.rb:300 — grep confirmed exactly three raisers and one substring consumer), rescued by class in `PaymentPaid#mark_paid!`. | dff8f597 |
| Offline worker hard-fails `/about`, `/about/nb`, `/preview` | Navigate fallback extended to those routes (uncached, per the worker's stated contract); offline reload reaches the offline shell. Routes confirmed at master/config/routes.rb:3-5. | 7fe66f19 |
| ~~Master face stylesheet references 23 `var()` tokens, defines none~~ **CORRECTED — the fix was false and broke a pin** | The vars are defined at serve time: `Master::Web.tokens_block` inlines `__shared/public/styles/tokens.css`'s `:root` ahead of the face's rules (web.rb:207 — "The face keeps no palette of its own... one file owns the colours both faces draw"). The landed `:root` palette was a second palette, with values that even differ from the engine's (`--bg #080808` vs `#000000`, `--danger #d1594a` vs `#e46151`), and it breaks MASTER's own `test_web_face_tokens.rb` — both the no-palette refute (`#080808` now appears in index.html) and the tokens-before-rules ordering pin. The ledger row had checked the wrong pin: RAILS `face_test` compares served bytes to file bytes (passes either way); the MASTER tokens test is the one that guards this. index.html restored to the `7fe66f19^` bytes; the offline-widening half of 7fe66f19 stands (no test pins the offline page list). | revert commit |
| `posts#share` CSRF skip is the tree's one unexplained risky choice | The skip now names the contract: both PWA manifests declare `share_target` → `action: "/share"`, multipart POST, and the compensating staging contract (draft expires unpublished; publishing needs a real, verified, CSRF-protected session in ShareDraftsController). | 2de6d391 |
| TOTP issuer `"pub4"` is a stale tree name | Issuer is now the domain the reader signed in on (`request.host`); display metadata in authenticator apps, not security state. All three apps share the `App::Application` class name, so per-app class names were not a usable source. | 2de6d391 |
| bsdports `nvd_operator?` probes `email_verified?` on a model the tree deliberately keeps without verification columns | Dead `respond_to?` probe removed; the gate names the address match it actually performs. Behavior identical (probe was always false). | 2de6d391 |
| amber persists AI output without its own whitelist (`tag_item`) | `mood_effect`/`life_phase` validated against `Item::MOOD_EFFECTS`/`LIFE_PHASES` (item.rb:127-128), invalid values keep the current field instead of persisting garbage no scope can match. | af1e24bc |
| `partner/programs_controller#edit` `nil unless` guard is not a guard | `return unless` — on a refused owner the action fell through to a double render. | af1e24bc |
| NodeInfo advertises the `pub4` repository URL | Points at the tree it actually lives in (`anon987654321/pub6`). | af1e24bc |
| `_bundle.sh` `add_gem` dead-but-dangerous (Gemfile append on a deployed box) | `add_gem` and `add_gem_group` removed — grep confirmed zero callers tree-wide; only the definitions matched. | af1e24bc |
| apps.yml claims planned work lives in horizon while carrying planned rows with substance | Notes migrated into `apps.horizon.yml` (tv live-stream staging note; the four solidus/Dintero/Amazon-parity rows horizon lacked); apps.yml rows slimmed to `agent: ignore` pointers. Both YAMLs re-parse. | af1e24bc |

## Cleared — false findings, recorded as evidence

- **Password-reset lookup not normalized** (passwords_actions.rb:29): false. The tree runs Rails 8.2.0.alpha (brgen/Gemfile.lock); since Rails 7.1, `normalizes` applies to finder values, so `find_by(email_address:)` already receives the model's strip-downcase normalization. The explicit strip/downcase in `sessions_actions.rb:48` is redundant belt-and-braces, left untouched — adding another copy would violate MINIMUM_EXPRESSION without changing behavior.
- **`EmailVerification` fails open when the column is missing**: that is the documented cross-app contract ("nil where the app keeps no verification columns (bsdports)", email_verification.rb:45-47), matched by the `respond_to?` pattern in authentication.rb:219. Closing it would change a recorded design decision, not a bug.
- **s2s_postback_job float money**: the rendered postback value is identical under Float or Rational in every case — the value passes through URI encoding as the shortest round-trip decimal, and Revcontent's whole-dollar rounding is its documented contract. No change made.

## Deferred — needs the mission's Ruby lane, with the path recorded

- **TOTP code consumption** (replay across sessions): needs server-side state — a user column (migration + schema.rb per app) or a shared cache whose topology the mission must measure (Falcon workers; a per-process cache would look like protection without being one). Per-session cookie state does not stop cross-session replay.
- **Magic-link token hashing**: needs a `magic_link_token_digest` column + backfill-by-hashing existing plaintext + removal of the plaintext column, per app that carries the columns; worst case self-heals within MAGIC_LINK_DURATION. Same migration discipline as above.
- **Session idle expiry**: the recorded dissent stands — a permanent cookie may be a deliberate PWA retention choice. Needs operator intent confirmation before any expiry lands.
- **Session-cookie single owner** (initializer ↔ authentication.rb mirror comments): a pure refactor preserving exact values, but auth-critical and unverifiable without a browser lane; deferred to avoid shipping an unverified lockout risk.
- **Stripe webhook controller shell dedup** (amber/brgen): the two controllers differ in the verify→handle ladder and throttle limits; extraction needs both apps' webhook behavior tests green in the lane.
- **Conversation `find_or_create_direct` race**: the real fix is a tenant-scoped uniqueness constraint (participant pairing), not an app-level rescue — RecordNotUnique never fires without an index. Migration + test lane required.
- **routes.rb conversation block duplication, AccountMerger namespace**: route blocks differ in per-host constraints (merging changes routing behavior); AccountMerger may be deliberate for host-model routing — both need verification this sandbox cannot produce.
- **`pub4` consent cookie, idempotency prefix, protocol constant**: stored-data migrations, not renames; the council already ruled they follow the pub4→pub6 migration plan with dual-read windows.
- **Behavioral tests for verify!/sync! and SsoToken**: authored tests cannot be run here; landing an unverified test risks an unregistered red in the suite. First task on a dev host: `rake test`, then `BASE=origin/main rake rails_lint`.

## Operator-side (not code)

- SiteVerification asymmetry (brgen.no/oshlo.no verification file): an env/host configuration task on vm23, outside the tree.

## Follow-on: the master-face Rails-ization, staged (operator request, 2026-12-18)

The request: "the MASTER face index.html must be refactored into a standalone rails application (reusing Brgen's design tokens) like everything else in RAILS/". The measured state: `RAILS/master` already IS a standalone Rails application (routes, Falcon, deploy script, i18n locale files, integration tests), and the face already reuses Brgen's design tokens — `Master::Web.tokens_block` inlines the engine's compiled `__shared/public/styles/tokens.css` ahead of the face's rules, by recorded design ("one file owns the colours both faces draw"). What does not exist is the view/asset layer the sibling apps have: ERB views, Rails I18n (web.rb hand-parses `config/locales/about.*.yml` with `YAML.safe_load_file`), the asset pipeline, the `rails-shared` gem. Staged order, each step lane-verified before the next:

1. **About pages through Rails I18n + ERB** (lowest risk, public surface): `serve_about` becomes a rendered view with `I18n.t`; the SHA-pinned inline-style CSP is computed from the bytes the view actually renders, so the security contract carries unchanged.
2. **Face bytes under one owner**: the runtime keeps authorization and inference (`/session`, `/turn`, `/ingress/*`, foreign-host rejection); the face/about/preview/offline bytes become Rails-rendered views, with the tokens injection re-homed into Rails (same tokens.css source, so still one palette owner) and the CSP transcribed verbatim into a Rails-side policy object. `web.rb`'s face-serving half retires only after `serve_loopback`'s consumers are accounted for.
3. **Assets into the pipeline**: particles.js/speech.js/worker.js/manifest/icon under `app/assets`/`public`, byte-frozen pins re-expressed as content pins.

Each stage re-expresses the pins it touches (`face_test` byte pins, the globals-seam test, `test_web_face_tokens.rb`) before landing, and needs `rake test` in both MASTER and master on a dev host — the same lane condition as every deferral above.
