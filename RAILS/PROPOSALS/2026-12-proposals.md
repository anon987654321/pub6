# RAILS — proposals, 2026-12

Status: PROPOSAL. Nothing here is implemented or deployed. No change to
`apps.yml`, `rails_stack`, Gemfiles, routes or product copy is implied.
Admitted items must pass MASTER's `SMALLEST_EFFECTIVE_CHANGE`,
`PRESERVE_FIRST` and the RAILS shared-engine impact-review discipline
documented in `RAILS/README.md`.

Scope: the shared `__shared` engine, the three active sharing apps
(Brgen, Amber, BSDPorts), the two standalone apps (MASTER's web face
runs from MASTER; Mr Damascy; MyToonz is recovered-inventory and
remains out of the active deploy matrix).

## 1. Treat `apps.yml` as the only matrix in CI

Observation: `apps.yml` is the authoritative deploy matrix. Several scripts
(`_deploy.sh`, `deploy.sh`, per-app `bin/ci`) walk it today, but a change
to the matrix shape (for example, adding a new deploy group) is not caught
by automation; a stale caller only fails at deploy time.

Proposal: add `RAILS/test/apps_yml_contract_test.rb` that loads `apps.yml`
and asserts every active app's `deploy_root` exists, its `status` is in the
enum, its ports are unique within the matrix, and that the `rails_stack`
block matches the pinned source revision referenced by each Gemfile.lock.
No change to the matrix content.

## 2. Shared outbound HTTP boundary coverage report

Observation: `Shared::OutboundHttp` is the required path (README section
"Outbound network boundary"). Drift is easy: a new caller can bypass it with
`Net::HTTP.get` and only trip on a later audit.

Proposal: a static check `RAILS/test/outbound_http_discipline_test.rb` greps
the active apps and `__shared` for direct `Net::HTTP`, `URI.open`, `open-uri`,
`HTTParty`, `Faraday.new` and `Typhoeus` call sites; allow-list entries carry
a reason and the file path. Failing the check fails CI. This is cause
correction (`SEAMLESS_INTEGRATION`), not a new abstraction.

## 3. Strict-loading regression in tests

Observation: the README notes strict loading is enabled in every environment
and lazy associations off an id-fetched record raise. Tests and factories
can accidentally paper over this with `.includes` chains that would not
exist at runtime.

Proposal: a shared RSpec/Minitest helper `assert_strict_loading_profile!`
run from a representative controller spec per app, wrapping the request and
asserting no `StrictLoadingViolationError` was swallowed. Opt-in per spec;
no change to app behaviour.

## 4. I18n-key assertion lint

Observation: tests must assert through I18n keys, not English literals.
A reviewer currently relies on judgement to notice `expect(page).to have_text("Log in")`.

Proposal: a RuboCop custom cop
`RAILS/__shared/rubocop/cops/i18n_key_in_assertion.rb` flags string literals
of common Norwegian/English UI words inside `have_text`, `assert_select` and
similar matchers, suggesting `I18n.t(...)`. Advisory-only initially; not
enforced in CI until a PASS baseline is measured.

## 5. Health check depth is one contract

Observation: `/up` is liveness and `/health` is dependency depth (Solid
Cache, Solid Queue, database). The shape of the `/health` body is not
captured as a contract.

Proposal: `__shared/test/health_contract_test.rb` pins the JSON shape:
`{ "status": "ok"|"degraded", "checks": { "db": "...", "cache": "...", "queue": "..." } }`.
Each consuming app includes the shared test. No change to the current body
if it already matches; any deviation surfaces as a FAIL instead of a silent
behaviour change.

## 6. PWA service worker: one source, three deployments

Observation: Brgen, Amber and BSDPorts compile the same service worker from
`__shared/pwa`. The compile step runs at deploy time per app.

Proposal: emit the compiled worker once, record its SHA-256 in
`__shared/pwa/build.lock`, and have each app's deploy script verify the
hash rather than recompile. This removes three identical builds without
changing the artifact. Refuse-on-mismatch keeps `PRESERVE_FIRST`.

## 7. Falcon + Solid Queue runbook snippet

Observation: production is Falcon with Solid Queue/Cache on inherited SQLite;
`_deploy.sh` is the orchestrator and amber/bsdports go dark during a deploy.
The behaviour is documented, but a new on-call reviewer would benefit from
a per-app one-page checklist.

Proposal: `RAILS/<app>/RUNBOOK.md` per active app, each rendering the same
sections (ports, env file path on vm23, health endpoints, restart command,
expected log lines, revert command). Content is factual; no commitment to
new on-call processes. OPENBSD's `RUNBOOK.md` remains authoritative for
the host; app RUNBOOKs link to it, not duplicate it.

## 8. Horizon items stay invisible to agents

Observation: `apps.horizon.yml` is marked for agents to ignore. If an agent
walks the tree with a generic glob, it can still pick up horizon manifests
and start planning them.

Proposal: add a top-level `# agent: ignore` marker to the file (already
asserted elsewhere, but not enforced), and a pre-commit check that
`apps.horizon.yml` and any file under a declared horizon path contains it.
This is a text assertion only.

## Review guidance

- Every active-app change is a shared-engine impact review until proven
  otherwise. The README defines the procedure; these proposals do not
  waive it.
- Keep each app's product voice. Norwegian copy stays Norwegian; the
  shared editorial standard governs technical documentation only.
- Admit items individually, with measured evidence for the apps they
  touch; do not land a cross-app proposal in one commit.
