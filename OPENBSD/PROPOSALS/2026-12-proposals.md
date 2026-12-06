# OPENBSD — proposals, 2026-12

Status: PROPOSAL. Nothing here is applied to vm23. Live-operation
prerequisites in `RUNBOOK.md` remain authoritative; this file does not
authorize deployment. The pub6 full-release command is not restored, and
these proposals do not restore it.

Scope: `OPENBSD/mirror/` payload, `OPENBSD/bin/` tooling, `checks/`,
`PATH_OWNERSHIP.yml`, the filesystem installer `OPERATOR.sh` and the
`deploy_inventory.json` projection. Nothing below changes `apps.yml`.

## 1. Mirror install dry-run diff is the default

Observation: `doas zsh OPENBSD/OPERATOR.sh --plan` shows intended changes,
`--apply` performs them. In practice, a `--plan` reviewer wants the exact
diff (mode, ownership, content) that `--apply` would write, not a summary.

Proposal: `--plan` emits a stable, line-oriented report:
`{path} {action=create|modify|chmod|chown|skip} {old} -> {new}`
for every tracked file under `OPENBSD/mirror/`. `--apply` requires an
explicit `--confirm` flag after a plan was emitted in the same shell
session (TTL recorded in the state directory). Reduces the chance of a
blind recursive write, matching the README's warning about `doas cp -R`.

## 2. relayd config lint before activation

Observation: `mirror/etc/relayd.conf` is tracked. A broken relayd config
is caught by `rcctl check relayd` or by a failed restart on the host, not
in the repository.

Proposal: `OPENBSD/bin/check-relayd` runs `relayd -n -f mirror/etc/relayd.conf`
in a build sandbox (OpenBSD or a relayd-portable image), reporting the
parser's result. Local lint; not a substitute for `rcctl check` on vm23.
The installer still activates services as today.

## 3. NSD zone signing determinism report

Observation: signed NSD zones remain host-owned under `/var/nsd/`. The
repository tracks only `mirror/var/nsd/etc/nsd.conf`. A reviewer cannot
tell from the tree whether a zone was resigned, by whom and when.

Proposal: `OPENBSD/bin/nsd-signing-report` reads the operator-owned signing
log on vm23 and renders a tabular summary (zone, serial, DNSKEY ids,
RRSIG inception/expiration, signer). Read-only; off-host it prints
`REFUSED (not on vm23)`. No key material enters the repository.

## 4. `deploy_inventory.json` regeneration is a check, not a chore

Observation: the README states "regenerate it with
`ruby OPENBSD/bin/sync_deploy_inventory.rb`, never edit it by hand". A
stale projection is only visible to the operator who happens to run the
script.

Proposal: `OPENBSD/test/deploy_inventory_contract_test.rb` runs the same
generator in-memory and asserts byte-equal output to the tracked file.
Any manual edit or stale sync fails the check; CI status: FAIL.
No change to the projection content.

## 5. `PATH_OWNERSHIP.yml` is enforced by the installer

Observation: `PATH_OWNERSHIP.yml` declares which files the installer owns
and which host paths it must not touch. Today the installer follows this
implicitly; a tracked file that drifts outside its declared owner block
would still be installed.

Proposal: `OPERATOR.sh --plan` loads `PATH_OWNERSHIP.yml` and refuses to
proceed when a tracked path lacks an ownership entry, naming the path and
suggesting an entry. SSH and `doas.conf` protections remain as they are.

## 6. Recovery evidence is signed by the host clock

Observation: `RUNBOOK.md` requires recovery evidence. A reviewer today
sees command transcripts whose timestamps come from the shell, not from a
tamper-resistant source.

Proposal: `OPENBSD/bin/recovery-receipt` writes a per-recovery receipt
with `date -u +%FT%TZ`, the output of `uptime`, `dmesg | tail -40` and
the operator's typed scope line, hashed and stored under
`/var/log/pub6/recovery/`. Append-only on the host; replicated to the
repository only as a hash reference. Not evidence of correctness, only
evidence of what the operator attempted and when.

## 7. `vm23`/`master` boundary is asserted in tooling

Observation: multiple READMEs warn against running MASTER repairs or heavy
builds on vm23. The guard today is prose and `MASTER_PRODUCTION=1`.

Proposal: `OPENBSD/lib/vm23_guard.sh`, sourced by every script in
`OPENBSD/bin/`, refuses to proceed on vm23 unless the caller is on the
explicit allow-list (`check-openbsd`, `canary`, `OPERATOR.sh`,
`sync_deploy_inventory.rb`). Matches the constitution's `SANDBOX_BOOTSTRAP`
rule. Local-only safety; not a substitute for MASTER's `vm23` detection.

## 8. One-command restore rehearsal in the dev tree

Observation: `OPENBSD/dev/` already contains development aids. A new
operator does not have a guided "assume vm23 is lost; practice restore"
flow against a disposable VM image.

Proposal: `OPENBSD/dev/restore-rehearsal.md` documents a vmd(8)-based
rehearsal: build the image from `mirror/`, run the installer, bring up a
Rails canary, and verify `/up` and `/health`. The rehearsal is manual and
scoped; it does not touch vm23 or any real DNS.

## Review guidance

- No proposal below authorizes a change to vm23. Every admitted item must
  carry its own operator approval and runbook update.
- Prefer a check that reads to a script that writes. The installer is the
  only approved writer.
- Keep `OPENBSD/bin`, `lib`, `checks` and `test` out of the host root;
  only `OPENBSD/mirror/` is copied, through the guarded installer.
