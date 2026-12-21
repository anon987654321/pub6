# OPENBSD backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](../MASTER/constitution.yml). This file owns the OPENBSD entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](../MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

<!-- agent-execution-index -->
**Execute, do not re-plan.** Read the constitution and applicable AGENTS.md; this index does not override them. Start with offline mirror/configuration consistency and focused MASTER OpenBSD contract tests. Run `ruby MASTER/bin/master check OPENBSD`. Native parser and live host acceptance are separate; do not deploy, restart services, alter DNS or run repairs on vm23 without the existing authorization and host gates.

1. Pull current main; inspect the selected unchecked row and its canonical owner. Prefer ready prerequisites, then small independent tasks. Historical receipts are context, not current proof.
2. Locate source and tests before editing. Define one observable acceptance condition; if already implemented, verify instead of rewriting. Reconcile duplicates at their owner.
3. Make the smallest coherent change. Run focused tests, then applicable integration checks. Record revision, command, result and remaining evidence gap. A skipped or unavailable test is not PASS.
4. Close only verified rows; preserve unresolved evidence and existing gates. If blocked, record the exact missing prerequisite and immediately select another ready row. Do not stop after a fixed number of tasks.
5. Reconcile upstream changes before publishing under existing authority. Never force-push, overwrite another agent's work or weaken a gate to obtain PASS.

For context economy, find unchecked rows with `git grep -n -F -- '- [ ]' OPENBSD/TODO.md` from the repository root. Read only the relevant section and its evidence first. Do not copy the backlog into a second queue.

<!-- /agent-execution-index -->

## Current priorities

Weekly health source now checks the live city network and application inventory via `MASTER/tools/openbsd/weekly_health.rb`. Before installation, compare the installed script, checkout path, interpreter and schedule on vm23. Record live responses separately. No installation or host check is claimed.

Current source review: `0b6f6157` on `main`, 2026-12-18. Offline on hosted Linux (dash 0.5.x, bash 5.2, Ruby 3.4.13): `check OPENBSD` PASS, 0 findings across 72 measured files. First Linux parse receipt for the mirror: every `/bin/sh`-shebang script passes `sh -n` under dash (stricter than OpenBSD pdksh for POSIX form); every `/bin/ksh`-shebang script passes a bash `posix`+`extglob` approximate parse; no ksh-family shell exists on this host, so the authoritative `ksh -n` receipt remains the Darwin one at `8a14f414`. Historical baseline and receipts below retain their original scope. No native runtime or live acceptance is established by this source review.

1. PRs [#81](https://github.com/anon987654321/pub6/pull/81) and [#82](https://github.com/anon987654321/pub6/pull/82) are merged. Uptime inventory, relayd failure propagation and bounded exact-revision off-host verification have source repairs. `b628eb0` also recognizes installed relayd match routes. Prove native parsers, guarded configuration admission, ownership, signed-zone preservation, serial locks, failure rollback and safe interrupted-release recovery.
2. Recheck the fourteen active Slave-DNS domains against [RAILS/apps.yml](../RAILS/apps.yml): primary and secondary SOA/NS, transfer parity, delegation, DS/DNSKEY chains and TLS. Temporary unsigned admission is not a DNSSEC PASS. Registrar/secondary failures require external confirmation; do not mutate dormant domains or rotate keys as a permission fix.
3. Verify pf, httpd, ACME, relayd, NSD, SMTPD and unprivileged rc.d routing together; inspect WebSocket forwarding, liveness/readiness, runtime bundle and asset identity, and rollback of the exact revision. Preserve host-only secrets and live crontab state.
4. Reconcile legacy environment keys and helper paths, including the old Rails-root references; migrate consumers together with off-host tests and a compatible installed-host cutover. Check watchdog, resource guard, alert relay and crontab integration.
5. Rehearse backup and clean-host restoration off-host. Release only with authorized exact-revision evidence, strict host-key identity, resource admission and serial execution. No repair, scan, test, dependency installation or build on vm23. Live production acceptance is unproved.
6. Finish cosmetic inventory 241–260 and relevant shared root/documentation work without altering native configuration semantics. [Host README](README.md) owns architecture and operational facts.
7. Verify live playlist aliases after a separately authorized rollout. [6ced2d2](https://github.com/anon987654321/pub6/commit/6ced2d2348759fdd3f28d24af237bb29d681a075) adds ten playlist A records, advances their unsigned source SOAs, extends ten ACME SAN sets and adds twenty relay routes. All eleven cities retain radio. The new registry check failed on oshlo.no before the edit and passed 136 assertions afterwards. Domain alignment checked 68 registry entries with no failures, errors or unchecked results. Fourteen ingress tests passed 188 assertions. The separate full-tree token scan lacked a complete tracked checkout. Native syntax, signed zones, secondary propagation, issued certificates and live HTTPS still need verification. Publish DNS before requesting certificates.

## Historical proposal acceptance

These are migrated open acceptance entries; the detailed historical proposal descriptions and receipts remain in MASTER/TODO.md.

- [ ] Complete the still-unproved parts of #32 in the existing OPENBSD installer, checks and recovery path.

## Implementation and acceptance

At `8a14f414`, `ruby MASTER/bin/master check OPENBSD` exited 0 with zero findings across 72 measured files. On Darwin, `sh -n` and `ksh -n` parsed all 30 mirror files with `/bin/sh` or `/bin/ksh` shebangs with zero failures. The local ksh emitted style warnings. Native OpenBSD and installed-host acceptance remain open.

Migrated open implementation and evidence requirements.

- [ ] /fix OPENBSD: Migrate the legacy Rails-root environment key and path
  across service, deployer and design-tool consumers. At `8a14f414`, the key
  remains in the Brgen web service, three job services, `RAILS/_sync.sh` and
  the MASTER design-tool fallback. The historical `vps_ci.sh` is absent from
  the checkout. Inventory: revision `9054d7d`. The
  contract test and `MASTER/tools/rails/operator/ci_guard.rb` it named left
  the tree in the 2026-12-08 minimal cut. Establish
  which MASTER paths the VPS vendors before migration. The three stylesheet
  traversals now use `EngineRoots.app_stylesheet_paths` in RAILS; source-reading
  Brgen tests use their owning checkout, not old per-app mirrors. Legacy
  production service flags and installed helper paths require a separate
  compatible cutover. At `49a5483`, all three old traversals and their shared
  replacement select exactly 79 stylesheets. The engine layout, checkout
  selection and fallback tests pass (11 runs, 874 assertions); the design
  projection, rhythm and fallback checks pass. App-level Rails tests and
  installed-host compatibility remain unverified.

## Convergence and evidence

Migrated workstream entries retain their identifiers and historical wording. Reconcile them against live owners; an entry is not proof of a defect.

- [ ] `ops_alert_channel` — Heartbeat FAILs leave the box through one operator-owned relay with an allowlisted endpoint and a secret held outside the tree, instead of relying on the operator looking

- [ ] `openbsd_appliance` — vm23 deploy, restore, DNS, TLS and resource proof

- [ ] `recovery` — Off-host backup and clean-host restore

- [ ] `openbsd_runner_acceptance` — Updated full OpenBSD runner and native proof on the supported host

## Operator-dependent acceptance

These require the named environment, evidence or operator decision; do not manufacture acceptance.

- [ ] `shell_init_credential_rotation` — credential
- [ ] `unregistered_domains` — registrar
- [ ] `watched_all_target_deploy` — console
- [ ] `deploy_failure_trap_window` — console
- [ ] `second_offhost_backup_and_key_recovery` — console
- [ ] `dnssec_ds_at_registrars` — registrar
- [ ] `monitoring_and_crontab_on_vm23` — console
- [ ] `two_consecutive_deploys` — console
- [ ] `syspatch_in_a_console_window` — console
- [ ] `full_check_after_deploy` — console
- [ ] `privilege_migration_on_vm23` — console
- [ ] `manual_pages_on_openbsd` — console
- [ ] `prompt_parity_on_a_live_openbsd_shell` — console
- [ ] `openbsd_native_suite` — console
- [ ] `outbound_http_host_egress` — console
- [ ] `csp_enforced_on_vm23` — console
