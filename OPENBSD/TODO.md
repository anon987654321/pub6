# OPENBSD backlog

Baseline: [`4dc75b0`](https://github.com/anon987654321/pub6/commit/4dc75b06d86b7873b548b9a19de10306babb4d23), 2026-12-13. Governed by [MASTER constitution](../MASTER/constitution.yml). This file owns the OPENBSD entries moved from the [original execution index](https://github.com/anon987654321/pub6/blob/4dc75b06d86b7873b548b9a19de10306babb4d23/MASTER/TODO.md); [MASTER/TODO.md](../MASTER/TODO.md) retains cross-tree orchestration, historical receipts and the complete cosmetic inventory. Existing source and feature ledgers remain authoritative. Open items may be partial, evidence-only, blocked or awaiting a decision. No new runtime test or deployment is claimed here.

## Current priorities

Weekly health source now checks the live city network and application inventory via `MASTER/tools/openbsd/weekly_health.rb`. Before installation, compare the installed script, checkout path, interpreter and schedule on vm23. Record live responses separately. No installation or host check is claimed.

Current source review: `0b6f6157` on `main`, 2026-12-18. Offline on hosted Linux (dash 0.5.x, bash 5.2, Ruby 3.4.13): `check OPENBSD` PASS, 0 findings across 72 measured files. First Linux parse receipt for the mirror: every `/bin/sh`-shebang script passes `sh -n` under dash (stricter than OpenBSD pdksh for POSIX form); every `/bin/ksh`-shebang script passes a bash `posix`+`extglob` approximate parse; no ksh-family shell exists on this host, so the authoritative `ksh -n` receipt remains the Darwin one at `8a14f414`. Historical baseline and receipts below retain their original scope. No native runtime or live acceptance is established by this source review.

1. PRs [#81](https://github.com/anon987654321/pub6/pull/81) and [#82](https://github.com/anon987654321/pub6/pull/82) are merged. Uptime inventory, relayd failure propagation and bounded exact-revision off-host verification have source repairs. `b628eb0` also recognizes installed relayd match routes. Prove native parsers, guarded configuration admission, ownership, signed-zone preservation, serial locks, failure rollback and safe interrupted-release recovery.
2. Recheck the fourteen active Slave-DNS domains against [RAILS/apps.yml](../RAILS/apps.yml): primary and secondary SOA/NS, transfer parity, delegation, DS/DNSKEY chains and TLS. Temporary unsigned admission is not a DNSSEC PASS. Registrar/secondary failures require external confirmation; do not mutate dormant domains or rotate keys as a permission fix.
3. Verify pf, httpd, ACME, relayd, NSD, SMTPD and unprivileged rc.d routing together; inspect WebSocket forwarding, liveness/readiness, runtime bundle and asset identity, and rollback of the exact revision. Preserve host-only secrets and live crontab state.
4. Reconcile legacy environment keys and helper paths, including the old Rails-root references; migrate consumers together with off-host tests and a compatible installed-host cutover. Check watchdog, resource guard, alert relay and crontab integration.
5. Rehearse backup and clean-host restoration off-host. Release only with authorized exact-revision evidence, strict host-key identity, resource admission and serial execution. No repair, scan, test, dependency installation or build on vm23. Live production acceptance is unproved.
6. Finish cosmetic inventory 241–260 and relevant shared root/documentation work without altering native configuration semantics. [Host README](README.md) owns architecture and operational facts.
7. Provision `playlist.<city-apex>` where the registry makes it canonical. `city_subdomain_for(:playlist, entry)` returns `PLAYLIST_SUBDOMAINS.first` (`playlist`), and `city_network_href` builds every city link from it, but only `brgen.no` carries the record. The other ten live apexes (`cardff.uk`, `denvr.us`, `edinbrgh.uk`, `frankfrt.de`, `lndon.uk`, `lsangeles.com`, `oshlo.no`, `stvanger.no`, `trndheim.no`, `wshingtondc.com`) have `radio.<apex>` only in the zone, in the relayd keypairs and in the ACME names, so a visitor on the playlist vertical follows a link to a host that does not resolve. Add the address record, the relayd keypair and the ACME alternative name together, and keep `radio` as the legacy accept-alias. Evidence: `mirror/var/nsd/zones/master/*.zone`, `mirror/etc/relayd.conf:73-74`, `mirror/etc/acme-client.conf:12`, and the registry comment at `RAILS/brgen/lib/brgen/domain_registry.rb:37-61`.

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
