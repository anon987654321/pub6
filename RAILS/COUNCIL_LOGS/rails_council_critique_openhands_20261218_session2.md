# MASTER /fix council critique session — RAILS

- Date: 2026-12-18
- Main model: this session's own LLM (OpenHands agent), seated as `relay:openhands`
- Roster: Architect, Security, Skeptic, Maintainer, QA Engineer, Accessibility, Performance — advisory personas debated on the single lead model. `distinct_models` is 1. This is not independent deliberation, and no ballot here closes a consequential repair.
- Constitution: v1.6.13, 1111 lines, Git blob `57ed6d96c87aae37db9e43e8628753bb3c5c1bea`, SHA-256 `0cca5d49ec53498ec6db0c911c733692f6c0bf9912b3f9d3cfc749c5e01e5f10`, read in full before work.
- Publication authority: model identity is not verifiable from trusted runtime metadata in this sandbox, so MAIN_PUBLICATION_AUTHORITY places this work on a branch and pull request. Repository ruleset 29833241 refuses branch creation; see Publication.
- Toolchain: Ruby 3.3.14 (Debian trixie package), with user-local `sass-embedded`, `nokogiri` 1.19.7, `ruby-vips`, `ferrum` 1.0.0, and system `zsh`, `ksh`, `libvips42`, `chromium`. Installed in this sandbox only. Nothing ran on vm23.

## Gates measured before critique

```text
master0: FAIL 1 findings; 210 measured, 0 unmeasured, 34 intentional fixtures
master0: law0 MASTER/lib/master/perception.rb:805 ruby_long_method (BOUNDED_LOAD) 28 body lines (threshold 25)
master1: INCONCLUSIVE 0 findings; 3424 measured, 422 unmeasured (419 binary, 3 oversized), 0 intentional fixtures
suite0: 1184 runs, 13539 assertions, 4 failures, 2 errors, 0 skips (seed 8984)
suite1: 1184 runs, 13580 assertions, 0 failures, 0 errors, 0 skips (seed 8984, rerun)
suite2: 1184 runs, 13580 assertions, 0 failures, 0 errors, 0 skips (third run)
contracts0: 145 file(s) across 8 workers, 144 pass, 1 red, 1 ledger violation(s); exit 2
contracts1: FAIL test/rails_stack_contract_test.rb — contract runner Ruby is older than the lint target: 3.4 <= 3.3.14
craft0: constitution 1111 lines (advisory)
```

`master0` is `check MASTER`; `master1` is `check RAILS`. The three oversized RAILS files are the two JetBrains Mono Nerd Font `woff2` cuts under `__shared/public/fonts` (1,026,712 and 1,024,776 bytes) and the vendored `brgen/vendor/javascript/maplibre-gl.js` (1,060,696 bytes), all named and accepted in `RAILS/OPERATOR.md`. The contract red is the sandbox's Ruby: the tree's lint target is 3.4 and the runner refuses to pretend 3.3.14 satisfies it.

The MASTER suite is not deterministic at this head. One run reported 4 failures and 2 errors; rerunning with the same seed (8984) and a third run with a fresh seed both reported zero. The failing run's four `TestBrowser` refusals and two `TestBizVerify` Nokogiri `XPath::SyntaxError`s did not reproduce, and neither does the BIZ expression fail in isolation:

```text
ruby -rnokogiri -e 'd=Nokogiri::HTML5("...<script>x</script>..."); p d.css("script, style, template, noscript, svg, [hidden]").size'
1
```

So the red is a test-isolation or ordering defect, observed once and not reproduced: INCONCLUSIVE, and it belongs to MASTER's suite, not to RAILS.

## Scope

`/fix` boundaries put this mission in RAILS. Reviewed completely: `MASTER/constitution.yml` (1111), `RAILS/test/run_all.rb` (439), `RAILS/test/known_failures.yml` (13), `RAILS/test/app_duplication_test.rb` (69), `RAILS/__shared/app/services/shared/outbound_http.rb` (277), `RAILS/__shared/app/controllers/concerns/shared/rescue_handlers.rb` (56), `RAILS/brgen/app/controllers/business_verifications_controller.rb` (47), `RAILS/brgen/engines/messenger/app/jobs/link_preview_fetch_job.rb` (65), `RAILS/PARTICLE_PROPOSALS.md` (45), `RAILS/refinements.yml` (7), plus the sources each seat cites below.

Bounded scans, not reviews: 2,132 tracked Ruby files and 608 ERB templates searched for `html_safe`, `raw(`, `constantize`, bare `rescue StandardError`, CSRF skips and SQL interpolation, with results filtered to non-test, non-vendor code; 3,846 tracked RAILS files counted and classified; every cross-app byte-identical path computed.

Unreviewed: all views, stylesheets, migrations, most of brgen's engines and most of amber and bsdports product code. No claim is made about them. No rendered page and no Rails runtime was exercised.

## Council critique

### Architect

Ownership holds. The duplication test passes in-suite (3 runs, 13 assertions), and I recomputed the rule over every cross-app relative path, not only `app/**`: 12 byte-identical paths, 11 of them at or under the 12-line budget (controllers whose whole body is an `include Shared::…`, `session.rb`, `storage.yml`). The twelfth is `config/cache.yml` at 14 lines in all three apps, and it is not a missed extraction: each app's Rails root loads its own config, so there is no shared owner to move it to. No change.

### Security

`Shared::OutboundHttp` remains the strongest boundary in the tree, and I checked the parts the comments claim: the pinned connection sets `ipaddr=` while keeping the hostname for SNI and the Host header, disables the implicit `:ENV` proxy with `Net::HTTP.new(host, port, nil)`, refuses when `ipaddr=` is unavailable instead of falling back, fails closed on a mixed public/private DNS answer, caps the body while reading it, and puts one total deadline over a slow-drip response. `rescue_handlers.rb` builds its error filename from `Rack::Utils.status_code`, never from a parameter. `BusinessVerificationsController` resolves `params[:kind]` through its `KINDS` map and then checks ownership before use; a class name never travels in a parameter. The prior session's `constantize` debt in the shared link-embed job is closed: it now calls `safe_constantize`. No change.

### Maintainer

`RAILS/test/run_all.rb` still pinned "131 contract files" twice and "sixty-nine files" once. The runner's own globs select 145 today (143 under `RAILS/test`, 2 under `RAILS/plugins`), so the numbers had drifted by 14 and the sentence about `exit` named a population that no longer exists. The counts were load-bearing for the argument that one process is risky — two contract files do call `exit` or `abort` at line start — so the argument stays and the drifting numbers go. Repaired in commit `a09df5d`, comments only.

### QA Engineer

This is the first session that could run the whole contract suite here, and the result is specific: 145 files, 144 pass, 1 red, 1 ledger violation, exit 2. The red is `rails_stack_contract_test.rb` asserting the runner's Ruby is not older than the 3.4 lint target; the sandbox has 3.3.14, so the assertion is correct and the tree is not at fault. I did not register it in `known_failures.yml`: that ledger holds debt the tree accepts, and `envs: [sandbox]` would mislabel a Ruby-version limit as a stripped-checkout limit. The gate stays unweakened and the suite stays INCONCLUSIVE here. After the repair I reran the two contract files that cover the runner: `contract_runner_contract_test.rb` 14 runs, 79 assertions, 0 failures; `ci_contract_test.rb` 7 runs, 85 assertions, 0 failures.

### Skeptic

Against calling the MASTER suite green: one of three runs was red, and the same seed produced both results. A suite that reports 6 red in one run and 0 in the next is telling us something about its isolation, not about its subject. That is a work order for MASTER, not a RAILS repair, and I will not let this log's `suite1` line stand in for a stable gate.

### Accessibility

Reduced motion is honoured where motion exists: 50 files carry `prefers-reduced-motion`, including `RAILS/master/index.html:137` for the face and `amber/app/javascript/controllers/mannequin_controller.js:102` for the mannequin. Amber also pauses on `IntersectionObserver` and `visibilitychange` (`mannequin_controller.js:109,118`). Rendered appearance and focus order are unproved here: `master capture` needs an isolated host and no browser measurement was taken.

### Performance

The face field is fixed at `const count = 3800` (`RAILS/master/particles.js:76`), with the same geometry in amber, and the mannequin throws if the point count disagrees with its constant. Amber's tick is bounded by the intersection and visibility gates above. Network bounds are stated rather than assumed: 10-second socket timeouts, a 600-second total ceiling, 1 MB text and 8 MB media caps. No change.

## Peer critiques

**Skeptic to Maintainer.** A comment that misstates how many files the glob reaches is a claim about safety, not decoration; the repair is right, and comment-only is the right size. Do not let it be recorded as a quality pass for the runner.

**Maintainer to QA Engineer.** Agreed on not registering the Ruby-version red. A ledger entry that says "sandbox" for a 3.4 target would hide the real work order: run the suite on the toolchain the tree targets.

**Security to Architect.** The 12-path duplication result matches mine, and `config/cache.yml` is the one I would have flagged; Architect's reason for leaving it is the correct one. Note for the record that `[hidden]` and namespace-aware CSS translation remain a portability risk in Nokogiri-dependent code, which is why `BIZ/verify.rb`'s own comment warns about it.

**Architect to Skeptic.** The suite's instability and the tree's design are different questions. Nothing in this session's RAILS diff depends on the suite being deterministic, and the two runner contract files I can rerun are green.

**QA Engineer to Skeptic.** The flake is real and I will not defend a green claim. What I can defend is narrower: 144 of 145 contract files passed in one full run, and the only red is explained by the sandbox's Ruby.

**Accessibility to Maintainer.** Nothing I own was touched: no markup, no focus order, no label, no motion. My seat stays honestly empty.

## Disposition

- Stale contract-file counts in `RAILS/test/run_all.rb` (three comment lines) — Maintainer, laws TRUTHFUL_STATUS, MINIMUM_EXPRESSION, POLA — repaired in `a09df5d`, comments only; verified by diff and by the two runner contract tests.
- One unregistered red from the sandbox's Ruby 3.3.14 against the 3.4 lint target — QA Engineer, laws TRUTHFUL_STATUS, CONSTITUTIONAL_INTEGRITY — recorded here, not registered in the ledger; work order: run the suite on the tree's toolchain.
- MASTER suite nondeterminism (6 red once, 0 red twice at seed 8984) — Skeptic, law FALSIFIABILITY — recorded as a MASTER work order; no RAILS change.
- `check MASTER` red at `lib/master/perception.rb:805` (28 body lines against a 25-line review threshold) — recorded as a MASTER work order; out of this mission's boundary.
- Cross-app duplication — Architect, laws ONE_OWNER, DRY — clean by recomputation; no change.
- `Shared::OutboundHttp`, error rendering, business-verification lookup — Security, law FAIL_SAFE — no change.
- Reduced motion and particle bounds — Accessibility and Performance — no change; rendered proof still missing.

## Verification

```text
diff0: git show --stat a09df5d => 1 file changed, 6 insertions(+), 6 deletions(-); every changed line a comment
syntax0: ruby -c RAILS/test/run_all.rb => Syntax OK
counts0: Operator::ContractSuite.new.files.size => 145 (143 RAILS/test, 2 RAILS/plugins)
tests0: contract_runner_contract_test.rb 14 runs, 79 assertions, 0 failures
tests1: ci_contract_test.rb 7 runs, 85 assertions, 0 failures
tests2: app_duplication_test.rb 3 runs, 13 assertions, 0 failures
```

`diff0` is the safety proof: a comment-only diff cannot change behaviour. It is not a runtime receipt, and no Rails runtime receipt exists.

## Publication

```text
ruleset0: repository ruleset 29833241 "Disallow branch creation", enforcement active, ref_name include ~ALL, bypass_actors []
push0: REFUSED GH013 for refs/heads/rails-council-critique-20261218-session2 — "Cannot create ref due to creations being restricted."
```

The intended path under MAIN_PUBLICATION_AUTHORITY is a branch and a pull request, because this agent's model identity cannot be verified from trusted runtime metadata. The repository refuses to create any branch, so that path is closed by the repository's own policy. The remaining path — pushing to `main` with the operator's credential — is the one MAIN_PUBLICATION_AUTHORITY forbids an unidentified model family: publishing this work would mean lending a privileged credential to a PR-only agent. Nothing was published. The repair commit `a09df5d` and the commit carrying this log exist in the local clone above `cd3a46e`; the operator can push or merge them.

## Status

Overall: INCONCLUSIVE for RAILS. PASS for the reviewed comment-truth repair on source evidence. REFUSED for publication, on the authority rule and the ruleset above. The contract suite is 144/145 with one environment red, `check RAILS` has no finding over 3,424 measured files and cannot reach PASS while 422 files are unreadable by the detectors, and `check MASTER` is red on one long method. No Rails runtime, rendered surface or live model judgment was proved.
