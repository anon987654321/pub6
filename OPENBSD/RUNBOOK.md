# Operator

Production runbook for the existing pub5 release. Read it before any live operation.

**pub6 is not approved for production.** The legacy workstation operator below
is absent from pub6; its examples describe the inherited pub5 workflow, not a
working pub6 entrypoint. Keep the running release until the pinned off-host
release, rollback and live health checks have been independently verified.
Never run repository scans, repairs, builds, tests, dependency installation or
asset compilation on vm23. Recovery is not an exception. Serialize deployments
and restarts; stop on sustained resource pressure.
[MASTER/README.md](../MASTER/README.md) covers the agent runtime; this runbook
owns the VPS, deployment and recovery procedures.

Every procedure names its prerequisites, target, command, expected result and
recovery path. Use the complete manuals for the exact OpenBSD release and
architecture before invoking native tools or changing host configuration.
A command example is an operational instruction: verify it before publishing
and never infer success from a plan or source inspection alone.

## Production deploy

From a clean workstation checkout on `origin/main`:

```zsh
MASTER/bin/operator vps deploy all --remote
MASTER/bin/operator vps deploy rails --remote
MASTER/bin/operator vps deploy all --remote --follow
```

The retired `pub5-admin` broker is not part of the active deployment path. The
fixed root-owned task helpers are installed by the tracked OpenBSD mirror. Review
`doas zsh OPENBSD/OPERATOR.sh --plan` before a mirror-only change; routine
application releases use the workstation operator and pinned deployment path.

Hands-off: workstation preflight + serial Rails CI + asset build/attestation →
pin SHA → stage production artifacts → `tmux` session `pub5-deploy` on vm23
→ `vps-deploy` as **root** (git still as `dev`) → workstation collector streams
tmux's in-memory pane into `~/.pub5/deployments/deploy-*.log` → local
`vps-state` + public canary → redacted, expiring paste. The workstation capture
process is detached from the terminal, so an SSH or terminal disconnect does
not stop the collector while the workstation remains running. vm23 writes no
deploy transcript: only structured recovery receipts remain under
`/var/db/pub5/deploy_runs`.

Before the long local checks, MASTER reads the SSH target and identity-file path
from `OPENBSD/data/operator.yml`. It checks that the local OpenSSH client and
private key are usable, then probes only `hostname` and `uname -srm`. The live
hostname, release and architecture must match the fresh OpenBSD preflight receipt.
SSH uses the pinned known-hosts database, explicit identity and non-interactive
authentication. A missing key, unknown host key or identity mismatch stops the
release before Rails CI or any remote change; MASTER must not fall back to
server4, accept a new host key, or guess another identity file.

A direct natural-language instruction to deploy **OPENBSD + all RAILS apps + MASTER/web
to vm23** is an explicit execution request; the equivalent shorthand **“redeploy
everything on vm23”** resolves to every active registered deployment surface (the
tracked OpenBSD mirror plus the complete app inventory, including MASTER/web). It
does not mean every repository file or arbitrary host path. These explicit full-scope
requests do not require a separate written plan or a second confirmation prompt.
The normal local preflight, pinned revision, mirror/manual admission gate, serial
production rollout, health checks and canary remain mandatory. A plan-only request
is conversational and cannot start a deploy. Requests with explicit exclusions and
partial or model-classified app/group requests retain the `/deploy --confirm` review
gate. Never run `/fix` on vm23.
Attach: `tmux attach -t pub5-deploy`.

## What a full deployment actually applies

The `all` target is the combined release path, not just the Rails fleet:

1. The workstation proves and pins one commit; vm23 checks that exact SHA before any service is stopped.
2. The remote `vps-deploy all` applies the tracked filesystem mirror by invoking `zsh OPENBSD/OPERATOR.sh --apply`.
3. The mirror installer validates native configs and NSD zones, backs up changed files and the managed root crontab, installs each file with its declared owner and mode, verifies read-back, and activates only affected services. SSH configuration remains protected; doas changes require the separate guarded path.
4. The application inventory is deployed serially, with bounded health checks, recovery of services that were up before the run, and post-deploy canaries.

The pinned checkout is the whole pub5 repository, so the same release also
advances all tracked STUDIO source under `/home/dev/pub5/STUDIO`. STUDIO is
source and local creative tooling (Dilla, LoRA, Postpro and the Studio CLI),
not a registered vm23 service: it is not installed as a daemon or exposed as
a separate deploy target. Workstation preflight syntax-checks STUDIO, but
STUDIO’s own suite (`rake -f replicate/Rakefile check test`) is not a vm23
release gate. A dirty or untracked file in any of MASTER, RAILS, OPENBSD or
STUDIO still blocks the release, so the pinned commit cannot silently omit
local STUDIO edits.

This is the controlled equivalent of copying the mirror into `/`, not a blind recursive copy. It deliberately does not reboot the host: the installer restarts the affected daemons/services after validation. A reboot is a separate maintenance decision, not an automatic side effect of every release.

For a mirror-only operation, inspect first with `doas zsh OPENBSD/OPERATOR.sh --plan`; apply only after review with `doas zsh OPENBSD/OPERATOR.sh --apply`; verify with `doas zsh OPENBSD/OPERATOR.sh --verify`. A full `vps-deploy all` already runs the apply step as part of its pinned release.

## Deployment transcripts and paste sharing

Deployment transcripts live on the operator workstation, not vm23:

- `~/.pub5/deployments/deploy-*.log`, directory mode `0700`, file mode `0600`.
- Each completed deploy publishes a redacted engineering transcript using
  MASTER's existing paste publisher. The preferred paste expires after one day;
  the fallback expires after seven days. The paste URL and publication result
  are appended to the local transcript.
- Credentials, private-key blocks, authorization headers, cookies, URL
  credentials, tokens and email addresses are redacted before publication.
  `MASTER_LOG_PUBLISH=0` disables paste publication without disabling local
  logging.
- OpenSSH transport diagnostics remain local at
  `~/.pub5/ssh-connections.log`.

On vm23, `vps-deploy` writes only the bounded recovery receipts under
`/var/db/pub5/deploy_runs`. Its receipt stores a `local://deploys/...`
reference, not a remote log path. Remote tmux scrollback is an in-memory
transport buffer and is removed after the workstation collector receives the
terminal exit marker. It is not a durable log store.

`newsyslog(8)` continues to rotate the system and host-service logs in the
OpenBSD mirror. It no longer has rules for deploy transcripts because those
files are not written on vm23.

## Repo layout

`MASTER/`, `RAILS/`, `OPENBSD/`, `STUDIO/` at the repo root, plus dotfolders. `MASTER/tools/` is inside MASTER and keeps compatibility entrypoints.
Canonical inventories: `RAILS/apps.yml`, `OPENBSD/deploy_inventory.json`. The
JSON is generated from `apps.yml` by `ruby OPENBSD/bin/sync_deploy_inventory.rb`,
and the `domain_alignment` check fails when the two disagree. Deploy
checks (`integrity_check.rb`, `verify_deploy_identity.rb`,
`deploy_inventory.json`) live at `OPENBSD/` top level, and so does
Old quarantine samples were deliberately removed from the tracked tree.
`bin/dr-pull` recovers databases. There is no `archive/`; git history holds
the old installers.

## Deployment map

```text
Internet
  -> pf
  -> relayd TLS/SNI
  -> loopback app ports
      -> MASTER Falcon on ai.brgen.no
      -> brgen Rails app and vertical subdomains
      -> amber Rails app
      -> bsdports Rails app
  -> NSD/acme/httpd for DNS and certificate plumbing
```

Runtime contract: TLS terminates at relayd; apps listen on loopback-only ports;
Rails uses SQLite plus Solid Queue/Cache; secrets live in `/etc/*.env`; source
of truth on the VPS is `/home/dev/pub5`; long deploys run under tmux.

HTTP serving is intentionally narrow: `httpd` listens on port 80 for
`/.well-known/acme-challenge/*` (HTTP-01) and answers everything else with a
301 to HTTPS, which the HSTS preload list requires of brgen.no. It hosts no
static sites and terminates no TLS. `acme-client` writes challenge
files under `/var/www/acme`; certificate renewal restarts `relayd` only when a
certificate actually changes. `relayd` terminates TLS on port 443 and forwards
all application traffic to the registered Falcon loopback services. The former
localhost Postpro static-photo preview on port 6666 is retired; Postpro itself
remains a local processing tool.

Check flow — workstation: `OPENBSD/bin/check` → `verify_deploy_identity` → Rails
production/domain/phantom/frontend checks → OpenBSD deploy smoke. Release:
`MASTER/bin/operator vps deploy <app|group|all> --remote` runs workstation
preflight, selected Rails `bin/ci` suites and asset builds, pins one SHA, then
stages and deploys that exact release on vm23. The host performs bounded sync,
attestation checks, read-only production-bundle verification, service operations
and loopback health checks. Finish with the workstation public canary. Never run
`git pull`, Rails test suites, bundle installation or asset precompilation on vm23.

## Privileged deploy boundary

The host has no command broker. Ordinary privileged operations use OpenBSD's
native commands under the single `:wheel as root` doas rule in
`OPENBSD/mirror/etc/doas.conf`. The rule has no `keepenv`; only the measured
`setenv` allowlist crosses the boundary. `OPERATOR.sh` installs the policy only
through `validate_doas.ksh`, which checks both the root path and the allowlisted
variables and restores the previous file on failure.

`OPERATOR.sh` also installs the fixed app-user helpers from the tracked mirror:

- `usr/local/libexec/ci-prepare.ksh` verifies app paths and grants checkout-read
  group access.
- `usr/local/libexec/ci-sync.ksh` stages tracked `HEAD` paths as the app user.
- App `bin/ci` runs on the workstation; vm23 refuses CI execution.
- The retired `ci-run.ksh` helper is a refusal stub.
- `usr/local/libexec/rails-task.ksh` exposes read-only bundle checks and
  essential database tasks, then drops to the app user.
- `usr/local/libexec/rails-sync.ksh` syncs the production tree as the app user
  and preserves runtime state.

`vps-deploy` controls services with `/usr/sbin/rcctl` as root. It writes durable
fleet receipts through `OPENBSD/lib/deploy_records.rb` to the root-private
`/var/db/pub5/deploy_runs/` directory. Receipt writes are inventory-derived,
atomic and readable as `root:wheel` mode `0640`; the pinned commit, original
service snapshot, port map, restore order and last stage are retained for
interrupted-run diagnosis. `vps-state` reads the same records directly and uses
native `rcctl` for service state. `vps_ci.sh` writes its per-app stamp with a
native atomic Ruby write.

`SECRET_KEY_BASE` is read or created by `RAILS/_database.sh` with an atomic
`File.link` write; it crosses only in the child environment, never in the shell
command text. Bundle directories and caches are app-owned. `relayd` route
verification is read-only: it checks the installed root-owned
`/etc/relayd.conf`, the TLS keypair and the app backend/port. New hostnames must
be added to `OPENBSD/mirror/etc/relayd.conf` in a deliberate `OPERATOR.sh`
change first. `deploy-smoke` uses native `rcctl`; the legacy installer is retired.

The retired `pub5-admin` program and manual page are not tracked. Do not restore
them. The active deployer, helpers, doas policy, mirror, tests, safety check and
recovery paths all use the native boundary above. Keep the `doas.conf` and wheel
membership unchanged until the focused and full OpenBSD contract suites pass;
narrow the `dev` rule only in a separately reviewed rollout with an authenticated
operator recovery path established first.

## Command selection and diagnosis

### Mandatory full-source and full-manual preflight

This gate covers **every file under `OPENBSD/`** and every OpenBSD-native
command, tool, daemon and configuration interface. It is not limited to
`rc`, `rcctl`, or configuration files under `etc/`.

Before editing any file in this tree, read the entire current file and the
relevant dependencies, callers, consumers, generators, schemas and tests.
Before invoking or relying on an OpenBSD-native interface, read the complete
manual pages for the exact target release and architecture:

- every native command/tool the operation will invoke;
- each configuration-file format/interface it reads or changes;
- the owning daemon/service and its lifecycle/control interface;
- the validation, reload, restart, update or recovery tools involved;
- all relevant `SEE ALSO` pages needed to understand the interface.

The target release's own pages are the ones that count: current-manual pages are not proof for an older host.

This applies across boot and init, services, accounts, permissions, storage,
filesystems, packages, patching, kernel/sysctl, devices, networking, PF, DNS,
NSD, relayd, TLS/certificates, cron, logging, monitoring, backup and recovery.
Those examples are illustrative, not a finite list. It applies to shell/ksh,
Ruby, service scripts, config, data, checks, tests, installers, documentation
and generated inputs. A prose/data file with no native interface still needs
complete source and schema/contract review; do not invent irrelevant manuals.

1. Establish the target host, OS release and architecture from authoritative
   inventory or a minimal read-only identity probe. Record hostname,
   `uname -srm`, `uname -v` and relevant PATH entries. Do not dump secrets.
2. Read each required page in full, including all sections; a synopsis,
   `man -k` result, search excerpt or remembered behavior is not a read.
   On the target, use the native manual reader with a non-interactive pager
   such as `man -P cat <section> <page>`. Follow relevant `SEE ALSO`
   references until the tool, file format and service lifecycle are clear.
3. Record one receipt per page: host, OS release, architecture, canonical
   page and section, source (target-local manual or exact release-versioned
   manual URL), SHA-256 of the full rendered text, byte count, line count and
   `complete=true`. The full content must be available for inspection;
   a hash alone does not prove it was read.
4. If a page is missing, mismatched, partial, truncated or unverifiable,
   report BLOCKED. Do not invoke the native tool, operate the daemon, edit
   the file or continue with dependent operations. Do not substitute current
   manuals for an older target release or training-data assumptions. When
   the target manual is unavailable locally, use only the exact release page
   at `https://man.openbsd.org/OpenBSD-<release>/<page>`, and cite that
   release; a current-manual URL is not equivalent.

The manual-reading interface itself and the minimum read-only identity probe
needed to establish an unknown target are the only preflight exceptions.

**Executable admission gate.** An OPENBSD task contract carries
`openbsd_preflight`: hostname, exact release, architecture, the in-scope
OPENBSD paths, full current source reads for the target and reviewed
dependencies/callers, and one content-bearing receipt per native manual
interface. Every source receipt binds its current repository bytes by SHA-256,
byte and line count. Every manual receipt retains the complete text, canonical
page/section, exact-release or target-local source, SHA-256, byte count, line
count and `complete=true`. A prose/data file with no native interface needs
an explicit evidence-based reason instead of fabricated manual pages.

The same receipt is checked by Fix::WriteGuard, the Fold Constitution and the
command Shell. Missing, stale, out-of-scope or incomplete evidence blocks the
write or operation before it is performed. Source edits invalidate receipts
for any reviewed source they change; rebuild the preflight before proceeding.

For a full `vps-deploy all` operation, the admission gate also inventories every
tracked configuration source in `OPENBSD/mirror/etc/`, `OPENBSD/mirror/var/nsd/`
(including every zone file), and the mirrored mail-client dotfiles. It derives a
per-file report joining source-read digests to the exact-release manual receipts
for each mapped interface. Any unmapped format, missing source read, stale source,
or missing manual receipt blocks the deploy. The intentionally inert
`etc/litestream.yml` still requires a complete source read, but no fictitious
OpenBSD manual is assigned to an uninstalled daemon.
The report is retained locally at
`MASTER/.master/openbsd_mirror_coverage.json`; it includes the target identity,
per-file status, source SHA-256 values and each required manual-page receipt.
The only bootstrap commands are the manual reader and the minimum read-only
identity probe. This is an admission requirement, not a claim that a remote
host has been inspected when no host evidence was supplied.

**Receipt hand-off for an interactive /fix.** The first contract is created
before the agent has read the target, so it deliberately contains no preflight.
The agent may read source and manuals without write permission. After completing
that read, it writes MASTER/.master/openbsd_preflight.json (ignored runtime
state, never committed) with this envelope:

```json
{
  "head_sha": "the exact 40-character output of git rev-parse HEAD",
  "created_at": "UTC ISO-8601 timestamp",
  "openbsd_preflight": {
    "hostname": "vm23",
    "os_release": "7.8",
    "architecture": "amd64",
    "scope": ["OPENBSD/**"],
    "source_reads": [
      {"path": "OPENBSD/mirror/etc/rc.conf", "content": "complete exact file content", "complete": true}
    ],
    "native_interfaces": ["rcctl(8)", "rc.conf(5)", "rc.d(8)"],
    "manual_pages": [
      {
        "page": "rcctl",
        "section": "8",
        "source": "https://man.openbsd.org/OpenBSD-7.8/rcctl.8",
        "content": "complete manual output, not synopsis or excerpt",
        "complete": true
      }
    ]
  }
}
```

Include every target/dependency source file and every applicable command,
configuration-format, owning-daemon, lifecycle, validation and recovery manual.
Use the exact target release in every versioned manual URL; the title in the
first eight lines must identify the requested page and section. The runtime
hydrates this receipt into the active TaskContract only when HEAD matches and
the receipt is no more than one hour old. Every source is re-hashed at admission.
If the file is absent, malformed, stale or outside scope, the operation remains
BLOCKED. Rebuild it after a source edit or a target release/architecture change.

For example, a PF change requires the full target-release `pfctl(8)` and
`pf.conf(5)` pages plus relevant network/anchor pages; an NSD change needs
the relevant `nsd(8)`, `nsd.conf(5)`, zone-format and reload pages; a package
change needs the package tools and package-specific documentation. Apply the
same dependency-driven rule to every native interface; these examples do not
limit it.

The target host determines command semantics. Begin with bounded, read-only
identity facts only, then satisfy the preflight above before using other
utilities. Never assume Linux `/proc`, GNU-only flags, or an optional package
exists on the host.

For a daemon incident, distinguish configured, enabled, running, locally healthy,
and publicly reachable. Check the relevant `rcctl configtest` and `rcctl check`,
then inspect the process, listening socket, and service logs. For a public outage,
trace DNS and TLS, PF and relayd/httpd, the loopback listener, and the application
in that order. A healthy TLS endpoint alone does not prove the backend is up;
a failed immediate service check during startup does not by itself prove a crash.
Verify independently with a service signal, an application-level request, and
the actual public route where relevant.

For patch state, `syspatch -c` lists available base patches and
`syspatch -l` lists installed patches. Neither alone decides a release upgrade.
Read the target release's upgrade instructions, establish a usable backup and
console/recovery path, and assess service and package compatibility before
proposing an upgrade.
OpenBSD supports upgrades only to the immediately following release. If the host
is more than one release behind the target, plan and verify each supported
transition in sequence; never assume a direct jump is supported.

Before any mutation, preserve the observed state and establish a recovery route.
Validate configuration with the service's supported test (for example,
`rcctl configtest` or `pfctl -nf /etc/pf.conf`), make one scoped change, and
verify its effect independently. Do not infer success from a wrapper's exit code
when the underlying operation has its own receipt or health check.

## SSH

PF has an explicit, unthrottled quick-pass rule for TCP port 22. There is no
dynamic brute-force table, automatic source ban, or global state flush. HTTP,
HTTPS and SMTP limits are local to their own service rules and cannot remove SSH
states. SSH remains key-only with root login and password authentication disabled.

| Target | Command |
|--------|---------|
| VM (apps) | `ssh -i ~/.ssh/id_ed25519_brgen dev@brgen.no` or `ssh brgen` |
| VMM host | `ssh -p 31415 -i ~/.ssh/id_ed25519_brgen dev@server4.openbsd.amsterdam` |
| Console | `vmctl console vm23` |

SSH aliases, host topology and provider access are kept in this runbook so live-operation guidance has one source.

## Domains

| Service | URL |
|---------|-----|
| MASTER | `https://ai.brgen.no` |
| brgen | `https://brgen.no` |
| brgen · marketplace | `https://markedsplass.brgen.no` |
| brgen · dating | `https://dating.brgen.no` |
| brgen · playlist | `https://radio.brgen.no` (canonical), `https://playlist.brgen.no` (second host, restored 2026-11-19; DNS record and acme SAN from BOOTSTRAP.sh ALL_DOMAINS, relayd route beside radio's, app-side alias in `Brgen::DomainRegistry::RADIO_SUBDOMAINS`) |
| brgen · takeaway | `https://takeaway.brgen.no` |
| brgen · tv | `https://tv.brgen.no` |
| brgen · messenger | `https://messenger.brgen.no` |
| amber | `https://amberapp.art` |
| bsdports | `https://bsdports.org` |
| mrdamascy (demo) | `https://mrd.brgen.no` |

The brgen verticals (marketplace/dating/playlist/takeaway/tv/messenger + `maps`)
are one Rails app served under subdomains via `<brgen>`; relayd already routes
them all (`etc/relayd.conf`).

### Bringing a domain up

Seven city domains serve brgen, each scoped to its own city: `brgen.no`,
`oshlo.no`, `trndheim.no`, `stvanger.no`, `cardff.uk`, `edinbrgh.uk`,
`frankfrt.de`. Six more hold a zone that nsd serves and an `acme-client.conf` block, and
none has an NS record at its registrar, so nothing asks our nameserver for
them. Registry lookups on 2026-10-12 found only `brssels.be` registered.
`brmingham.uk`, `glasgw.uk`, `lverpool.uk` and `mnchester.uk` (Nominet,
"This domain name has not been registered", after "Renewal required" in
June) and `dnver.us` are unregistered: the .uk names lapsed on 24 and 25 June
2026 and anyone may now register them. Bringing one up starts with buying it
back, which is a registrar login, or with deleting its zone and
`acme-client.conf` block if the city is dropped (record that in
`data/domain_released.yml`). `ruby OPENBSD/bin/domain_watch.rb` is the check.

The order below is not a preference. Each step needs the one above it, and the
last step is the one that bites: relayd refuses to start when a `tls keypair`
names a certificate that is not on disk, so adding the keypair early takes down
every site relayd serves, not just the new one.

1. **Delegate at the registrar** — NS to `ns.hyp.net` and `ns.brgen.no`,
   matching `oshlo.no`. This is the only step that is not on this box.
2. **Confirm it resolves to us**, or acme cannot answer its own challenge: `ruby
   -rresolv -e 'puts Resolv.getaddress("glasgw.uk")'` → `46.23.89.226`.
3. **Issue the certificate.** The `domain` block already exists in
   `/etc/acme-client.conf`; `doas /usr/local/bin/renew-certs.sh` picks it up, or
   `doas acme-client -v glasgw.uk` for one.
4. **Check the certificate is on disk** before touching relayd: `doas ls -l
   /etc/ssl/glasgw.uk.fullchain.pem`.
5. **Add `tls keypair "glasgw.uk"`** to `etc/relayd.conf` beside the other city
   keypairs, then `doas relayd -n` and only then `doas rcctl reload relayd`.
6. **Verify**: `curl -sS -o /dev/null -w '%{http_code}' https://glasgw.uk/` is
   200, and the page title names the city.

The stack serves three Rails apps (brgen, amber, bsdports) plus MASTER. `baibl`,
`blognet` and `hjerterom` are retired; on 2026-08-12 their users, home
directories (1.6 GB between them), rc.d scripts, `/etc/*.env` files, login
classes, certificate symlinks and DNS zones were removed from vm23, and their
own domains (`baibl.no`, `blognet.no`, `hjerterom.no`) with them. Databases are
kept at `/var/backups/pub4/{hjerterom,deleted-apps}-20260812`. `foodielicio.us`
and the `anti{casino,gambling,betting}blog.com` trio were not removed: they stay
as static zone sources under `mirror/var/nsd/zones/master/`, and NSD still serves them.

The repo recorded baibl and blognet as removed two months before the box lost
them, which is why `port_inventory` scans the config files where that kind of
residue lives, so the next removal cannot be half-done quietly.

Seven city apexes serve as of 2026-08-12
(`Brgen::DomainRegistry::LIVE_DOMAINS`); the rest of `ENTRIES` is either
NXDOMAIN at the registrar or parked at Domeneshop.

TLS terminates at relayd. Rails sets `config.assume_ssl = true`; do not enable
`force_ssl`.

### NSD and DNSSEC

The committed `OPENBSD/mirror/var/nsd/etc/nsd.conf` and
`OPENBSD/mirror/var/nsd/zones/master/*.zone` files are the pregenerated
production payload. Normal deploy applies these files literally; it does not run
the generator. The single `MASTER/bin/operator vps deploy all --remote` path
validates the source zones, backs up current signed zones, signs every zone using
its already-active KSK/ZSK set, validates every resulting `.zone.signed` file,
then reloads or restarts NSD. A missing or ambiguous key pair fails the release
before NSD activation.

A signing success is not a public DNSSEC validation result. A validating
resolver also needs the parent zone to publish a DS record matching the active
KSK. `OPENBSD/bin/ds-records` derives DS records from the DNSKEYs in the signed
zone. Publish only for domains that are registered and delegated to this
nameserver; never publish DS for a parked, unregistered or differently
delegated domain. Verify with a validating resolver (for example
`delv <domain> SOA`) and require a validated answer.

Routine signing preserves the DNSKEY set already published by each signed zone.
A new key appearing on disk is not automatically adopted. KSK rollover requires
publishing the new DNSKEY, adding its DS at the parent, waiting the parent DS
TTL/propagation interval, and only then retiring the old KSK. The private keys
must be backed up off-host in encrypted storage and a restore verified before
any DS publication or key change.

### Mr. Damascy demo

`https://mrd.brgen.no` serves RAILS/mrdamascy, the restaurant's ordering PWA, as
a demo for its owner. It is an ordinary inventory app (apps.yml port 47314,
`rc.d/mrdamascy`, `vps-deploy mrdamascy`) kept deliberately light: production
uses Falcon's tracked `RAILS/mrdamascy/falcon.rb` host configuration and
`preload.rb`, one loopback-only worker with a three-connection Active Record
pool, SQLite under `/home/mrdamascy/app/storage`, no jobs
worker (the app enqueues none), and Vipps, Stripe and Wolt in mock mode, so no
payment key exists on the box. `mrd` is an A record in the brgen.no zone and a
SAN on the brgen.no certificate; `/etc/ssl/mrd.brgen.no.crt` and
`/etc/ssl/private/mrd.brgen.no.key` are symlinks to the brgen.no pair, the same
arrangement as ai.brgen.no. resource_guard does not know it, so it is never shed;
under pressure the guard sheds bsdports and amber instead.

The menu comes from `db/seeds.rb`, which destroys and recreates every row,
orders and users included. It ran once at first deploy; a deploy never seeds,
so run it again only to reset the demo:

```zsh
doas /usr/local/libexec/rails-task.ksh mrdamascy db-seed
```

**Stop the demo** (reversible; the tree, database and certificate stay):

```zsh
doas rcctl stop mrdamascy
doas rcctl disable mrdamascy
```

`disable` takes it out of `pkg_scripts`, so a reboot does not start it.

relayd then marks `<mrdamascy>` down and mrd.brgen.no answers TLS with an empty
reply. Start it again with `doas rcctl enable mrdamascy && doas rcctl start mrdamascy`.

**Remove the route as well**, so mrd.brgen.no stops terminating at all. Every
mrdamascy line in relayd.conf names `mrdamascy` or `mrd.brgen.no`:

```zsh
doas cp -p /etc/relayd.conf /etc/relayd.conf.$(date +%Y%m%d%H%M)
doas ruby34 -e 'f = "/etc/relayd.conf"; File.write(f, File.readlines(f).reject { |l| l.match?(/mrdamascy|mrd\.brgen\.no/) }.join)'
doas relayd -n -f /etc/relayd.conf && doas rcctl restart relayd
```

Then in the repo: put `deployed: false` back on mrdamascy in RAILS/apps.yml
(drop its `domain` and `deploy_script`), run `ruby OPENBSD/bin/sync_deploy_inventory.rb`,
edit the `mrd` record in `mirror/var/nsd/zones/master/brgen.no.zone` (advance its SOA serial),
remove the matching SAN from `mirror/etc/acme-client.conf`, and remove the route from
`OPENBSD/mirror/etc/relayd.conf`, so the tree matches the box. The DNS record and the
SAN can stay until the next certificate renewal; neither serves anything.

## Agent contract

Modes: local contributor (edit repository files and run local checks; do not SSH),
workstation release operator (run preflight, selected Rails CI and asset builds;
start one pinned remote deployment at a time), and recovery (human-directed console
or resource guard only to restore access or health, then document the fix).

**Hard stops — AI agents must not autonomously:**

| Action | Why |
|--------|-----|
| `vmctl console/stop/start/reboot` on server4 | Serial console sessions have caused VM reboots and site outages |
| `pkill`/`kill` of `cu`, `vmctl`, or other VMM console sessions on server4 | Disrupts other operators and can wedge vm23 |
| `vps_console.exp` without human approval | Gated by `I_UNDERSTAND_CONSOLE_RISK=1`; recovery-only |
| Deploy, install, or `pkill` deploy workers from the serial console | Bypasses SSH safety, tmux, and load checks |
| Target vm27 or any non-vm23 VM | Wrong tenant; production is vm23 (`dev`) |
| `BOOTSTRAP.sh --stage-1` without `I_UNDERSTAND_DNS_WIPE=1` | Destructive DNS wipe |
| Parallel SSH deploys, parallel workstation `bin/ci` suites, or broad `rcctl restart` without a named target | 1 GiB VPS; contention causes outages |

When SSH to vm23 is required, use normal paths — but note which of them takes
`doas` and which must not:

| | |
|---|---|
| `doas zsh OPERATOR.sh --apply` | root, it installs `/etc` |
| `zsh OPENBSD/bin/vps-deploy <app>` | **root** (or `dev` via passwordless doas re-exec) |
| `zsh OPENBSD/bin/vps_ci.sh <app>` | internal child of pinned `vps-deploy`; bounded app copy-tree sync and read-only bundle check, not a test runner |

`vps-deploy` runs as root. Git fetch/checkout still run as `dev` so the
`/home/dev/pub5` tree and GitHub deploy key are never used by root. Typing the
command as `dev` is fine: passwordless doas re-executes it as root.

**Laws:**

- Run `MASTER/bin/operator status` before starting work; the copy-paste paths
  are in `OPENBSD/data/operator.yml`.
- Treat `RAILS/apps.yml` and `OPENBSD/deploy_inventory.json` as inventories, not
  suggestions.
- Any `/etc` change made on vm23 must be copied back to `OPENBSD/mirror/etc/`.
- Use the available compatible Ruby on OpenBSD (resolved dynamically by `OPENBSD/lib/ruby_select.sh`, which sets `$RUBY` and `$BUNDLE`). The workstation runs each selected app's `bin/ci`; vm23's `vps_ci.sh` validates the live parent lock and matching workstation proofs, refreshes the bounded app copy-tree, then checks the preinstalled production bundle.
- Keep secrets in `/etc/*.env`; never commit them.
- Keep Rails `config.assume_ssl = true`; do not enable `force_ssl` behind
  relayd.
- Prefer local checks first (`OPENBSD/bin/check`) before any SSH.

**Agent dmesg (verbose file operations):** external agents (Grok CLI, Claude
Code, Cursor) and MASTER should log mutations in OpenBSD dmesg style — terse,
lowercase, one fact per line, path-first, e.g.:

```
write OPENBSD/mirror/etc/rc.d/brgen 412B +12/-3
read MASTER/lib/reach/base.rb sha256=a1b2c3… 2048B
run zsh OPENBSD/bin/check-openbsd exit=0
```

Name the path on every read/write/delete; show evidence on writes (diff stat or
byte size); show command + exit code for shell, not "deployed successfully."
Silence on success is fine for bulk checks; speak up for each mutated file.
MASTER: `/dmesg` or `toggle dmesg` streams bus events.

**Reporting** — good deploy closeout: exact host/environment, commands run,
checks passed/skipped/ failed, services restarted, remaining manual verification.
Bad: "deployed" without host/command, public health not checked, asset
precompile skipped after web changes, route/cert changes without relayd/acme/NSD
context.

## Console automation check

Recovery-only expect scripts refuse to run unless a human operator exports
`I_UNDERSTAND_CONSOLE_RISK=1` (same pattern as `I_UNDERSTAND_DNS_WIPE=1` for
`BOOTSTRAP.sh --stage-1`).

## doas.conf

OpenBSD rejects `/etc/doas.conf` without a trailing newline — `doas` breaks for
everyone. `BOOTSTRAP.sh` fixes the repo copy before install, validates `su dev -c
'doas id'`, and rolls back on failure. No cron job installs it: the only other
path is a deliberate `doas ksh OPENBSD/bin/validate_doas.ksh install <file> <reason>`,
which validates the same way. The comment atop `etc/doas.conf` says what dev's
passwordless rule exposes and why neither command scoping nor a password can
narrow it.

## Backups

`OPENBSD/bin/dr-pull` is the backup. It runs nightly on the operator Mac under
launchd, writes a `VACUUM INTO` snapshot of every production database on vm23,
streams them back in one tar, checks `PRAGMA integrity_check` on arrival and
rotates the last fourteen. `ruby OPENBSD/bin/dr-pull --check` reports the newest
pull and its age, and fails when the newest is stale — read that rather than the
launchd exit status, because a snapshot that has stopped working exits 0.

Each pull also records `SHA256SUMS`, taken from vm23's own `sha256` before the
stream and compared on arrival, and copies the newest Active Storage blobs (the
two-character directories beside the databases) to `~/pub5-dr/blobs/<app>`.
`ruby OPENBSD/bin/dr-pull --drill` is the restore test: it copies the newest pull
to a scratch directory, checks the bytes against `SHA256SUMS`, runs
`integrity_check` on the copy, reads the migration version, table count and user
count, prints the seconds, and removes the scratch. Run on 2026-10-12 against
pull `20261011-0330` it restored and read back all three databases in 1.3 s
(amber 303 users, brgen 11316, bsdports 0; integrity ok; the pull predates
`SHA256SUMS`, so that run checked integrity only). The 11 pulls from 1 to 11
October sit on the operator Mac under launchd job `no.brgen.pub4-dr`, which
makes the Mac the only copy off vm23.

**Restored separately.** `dr-pull` holds databases and uploads, not host
secrets. The DNSSEC KSK/ZSK private files in `/var/nsd/zones/master` are
irreplaceable signing material and are not currently included in the off-host
database pull. Before publishing DS records or changing any key, add these files
to an encrypted off-host disaster-recovery set and verify a restore. Do not
commit them to Git or regenerate a KSK as a deployment convenience. Other
separate recovery inputs are `/etc/master.env`, `/etc/<app>.env`, the DKIM
private key, SSH host keys and the acme-client account key. Certificates and
their domain keys under `/etc/ssl` can be reissued by `acme-client` once DNS
answers.

**Litestream replicates nothing and never has.** It is not in OpenBSD ports, so
`pkg_add litestream` cannot install it, `/usr/local/bin/litestream` does not
exist, and `/var/backups/litestream/` has been empty since the day it was
created. It is out of `pkg_scripts` and has no `rc.d` script, so it no longer
keeps `rcctl ls failed` permanently non-empty. `OPENBSD/mirror/etc/litestream.yml` is
kept because the config is correct for the day someone builds the binary from Go
and adds an off-host bucket; its header says why the service stays off the boot
list.

Nothing on the box is a disaster-recovery replica: dr-pull's copies live on the
Mac, which is one other disk, not a bucket. An off-host object store is the
remaining gap and it needs an account.

## OpenBSD deploy

Use the workstation operator for routine releases. It performs preflight, selected
Rails CI, asset builds and SHA attestation locally, then starts the pinned remote
deployment in tmux on vm23 and collects its transcript on the workstation.
The host-side `vps-deploy` is an internal deployment child, not the workstation
entrypoint.

```zsh
cd ~/pub5
MASTER/bin/operator vps deploy all --remote --follow
```

For a mirror-only maintenance change, inspect the payload first with
`doas zsh OPENBSD/OPERATOR.sh --plan`; apply and verify only the reviewed,
scoped change. This is separate from a routine application release.

**`OPENBSD/mirror/etc/` is canonical in intent, not in verified-deployability.** Diff
before you install, every time:

```zsh
diff -u /etc/relayd.conf OPENBSD/mirror/etc/relayd.conf   # read every hunk
doas cp -p /etc/relayd.conf /etc/relayd.conf.bak-$(date +%Y%m%d-%H%M%S)
doas install -o root -g wheel -m 644 OPENBSD/mirror/etc/relayd.conf /etc/relayd.conf
doas relayd -n -f /etc/relayd.conf                 # must print "configuration OK"
doas rcctl restart relayd
```

On 2026-08-02 the repo copy carried `tls keypair "bplan.pub.healthcare"` for a
cert that does not exist. relayd refuses to load an absent keypair, so a
straight repo→live copy would have taken **every** site on the box down. The two
files had quietly diverged since July precisely because nobody could sync them.
`OPENBSD/sync.rb` (see *Occasional operator tools*) is the return leg that keeps
this from building up.

Note also that relayd's `match response header set` **overwrites** whatever the
backend sent, so the edge value is the only `Permissions-Policy` any browser
sees, for every app. It has to be the union of what all backends need — a
`geolocation=()` there silently killed brgen's `#nearby` while the Rails
initializer said `(self)`.

When `bin/vps-deploy` fails, the exit trap records the failing stage in
the durable receipt under `/var/db/pub5/deploy_runs/`, prints
`FAILED at stage "<stage>"`, attempts to restore services that were running
before the release, and releases the deploy lock and resource-guard marker.
The durable receipt remains on vm23; the full transcript belongs to the
workstation collector under `~/.pub5/deployments/`. A dropped SSH session,
signal or failed stage is not a successful release.

### The deploy sequence and its recovery

Run `MASTER/bin/operator vps deploy <app|group|all> --remote` from the
workstation. The workstation performs the expensive and proof-producing work;
vm23 admits, synchronizes and activates the pinned release. The flow stops at
the first failure.

1. On the workstation, run preflight and the selected Rails apps' complete
   `bin/ci` suites. Build production assets and record SHA attestations for
   the same commit. The operator sends the exact preflight, CI and asset proofs
   with the remote deployment request. No suite, dependency install, repository
   scan or asset build runs on vm23.
2. vm23 acquires the deploy lock, clears any caller-supplied admission token,
   fetches and pins the exact requested SHA (or the fetched `origin/main`
   default), and refuses a non-fast-forward update. It requires a matching
   workstation preflight attestation; every selected Rails app also requires
   a matching workstation CI attestation. A missing or mismatched proof is a
   refusal before services are touched. The host does not run a fallback scan.
3. The lock-owning parent records the original running-service snapshot in the
   durable receipt, then checks host load, free swap and recent CPU pressure
   before any mirror or app rollout. Fleet admission runs once; serial child
   deploys inherit only the parent's internally established token. Resource
   shedding remains active during the release.
4. For `all`, apply the reviewed `OPENBSD/mirror/**` payload after admission.
   Select the deployment order from the inventory and live service/memory
   evidence. If the evidence is missing or degraded, move MASTER to the end.
5. For each target, verify the checkout still matches the pinned SHA, check
   disk and host-load limits, and run the bounded app sync plus frozen,
   read-only production-bundle check. Verify that the staged asset manifest
   and workstation build stamp both name the pinned SHA. A missing bundle or
   asset is an off-host build blocker; vm23 does not install gems or compile.
6. Prepare and migrate the production databases, restart only the selected
   service, and verify `/up`, stylesheets, Solid Queue and the app's loopback
   flow checks. Wait for one app to settle before touching the next. Finish
   with the independent public canary from the workstation.
7. On failure, the lock-owning parent restores services recorded as running
   before the release, in serving order, one at a time. Each restore waits up
   to `VPS_DEPLOY_RESTORE_WAIT` (240) seconds for `/up`. The receipt records
   the stage, recovery outcome and any service that remains down. The original
   failure exit status is preserved.

#### Public release acceptance

The remote `MASTER/bin/operator vps deploy <app|group|all> --remote` path
waits for the pinned vm23 deploy and then runs `OPENBSD/bin/canary --public`
from the workstation's independent network vantage. The collector returns a
nonzero result if that public canary fails or cannot run; the deploy is not
accepted as complete until the log records `post-deploy public canary (PASS)`.
A `--detach` response means only that the tmux job was started. It is not a
successful release; follow the local deploy transcript and public-canary result.

A direct invocation of `OPENBSD/bin/vps-deploy` on vm23 does not perform
workstation preflight, Rails test suites or asset builds. The supported path is
`MASTER/bin/operator vps deploy <app|group|all> --remote` from the workstation;
it supplies matching SHA attestations and runs the independent public canary.
The host-side `vps_ci.sh` is not a test runner: before it changes the app
copy-tree, it verifies the pinned SHA, workstation CI/preflight proofs and the
parent admission token. It then performs a bounded sync and checks the
preinstalled production bundle. After any separately
authorized manual or recovery operation, run `MASTER/bin/operator vps canary`
from the workstation before reporting public release success. A failed public
canary remains a failed release assessment even when the local deploy stamp says
`ok`. 

#### Interrupted deploy receipt recovery

The EXIT/HUP/INT/TERM path writes a terminal receipt after it attempts restoration.
`SIGKILL`, a kernel crash or power loss cannot run that trap; the last atomic receipt
remains `running` with `recovery_state=pending`. It records the exact run ID, owner
PID and process fingerprint, pinned and previous SHAs, original running services,
restore order, ports, per-run log path and last durable stage.

The first rollout of this receipt protocol has one host prerequisite. `vps-deploy`
deliberately refuses before service control if it cannot create the durable
receipt. This is a one-time mirror bootstrap, not a normal release. Use only the
exact commit already reviewed and preflighted on the workstation; do not pull an
unpinned `origin/main`. If that exact commit cannot be established, stop before
changing the host. The receipt preflight runs before the normal mirror apply:

```sh
# Set this to the exact 40-character SHA already verified on the workstation.
export VPS_DEPLOY_SHA="<workstation-verified-40-character-sha>"
cd /home/dev/pub5
git fetch -q origin main
git merge --ff-only "$VPS_DEPLOY_SHA"
doas zsh OPENBSD/OPERATOR.sh --plan
doas zsh OPENBSD/OPERATOR.sh --apply
doas zsh OPENBSD/OPERATOR.sh --verify
```

The bounded state and five-minute monitor view read
`/var/db/pub5/deploy_runs/` directly. A missing, symlinked or wrongly owned
directory is shown as unavailable by `vps-state` and raises a monitor alert; it
is never treated as an empty receipt list. Re-run the reviewed
`OPERATOR.sh --plan/--apply/--verify` sequence after updating the mirror before
relying on the new monitoring fields.

After an interrupted run, inspect first:

```sh
zsh OPENBSD/bin/vps-deploy recover --plan
```

The plan is serialized by the deploy lock and does not start, stop or restart
services. It reports `LIVE` when the receipt's owner fingerprint still matches,
and `AMBIGUOUS` when a visible PID cannot be identified, another deployer process
may still be active, or the process-table scan fails. `RECOVERY AVAILABLE` is
shown only when the recorded owner is gone or its PID was reused, the full service
snapshot is present, and no other deployer process is visible. Never apply a
`LIVE` or `AMBIGUOUS` receipt. Copy the exact ID from a `RECOVERY AVAILABLE` row,
review its stage and log, then explicitly request restoration:

```sh
zsh OPENBSD/bin/vps-deploy recover --apply 20261117T010000Z-all-12345
```

`--apply` does not fetch, check out or redeploy code, and it does not roll back
database migrations or application data. It restores only services recorded as
running before that run, in the saved order, then verifies brokered service state
and each recorded app's loopback `/up` endpoint. A failed check leaves the receipt
pending and the command reports the log/daemon diagnosis path; inspect
`/var/log/daemon` before retrying. A successful restore marks the original receipt
`recovered` / `complete`. There is no automatic boot-time recovery and no guessed
release rollback.

Recovery by hand, one app at a time, waiting for each port before the next. Falcon
needs 30 to 40 seconds under load, and two booting together is how the apps got
shed. Use `restart`, not `start`: `rc.d/master` runs its relayd restart, TTS warmup
and deploy-flag removal only on restart.

```zsh
doas rcctl restart brgen
until curl -fsS http://127.0.0.1:38182/up >/dev/null; do sleep 3; done
doas rcctl restart amber
until curl -fsS http://127.0.0.1:61352/up >/dev/null; do sleep 3; done
doas rcctl restart bsdports
until curl -fsS http://127.0.0.1:47312/up >/dev/null; do sleep 3; done
doas rcctl restart master
until curl -fsS http://127.0.0.1:53187/up >/dev/null; do sleep 3; done
OPENBSD/bin/canary --local        # ports, rcctl, every public route, then each flow journey
```

`rcctl restart master` may print `kill: <pid>: No such process`. That was rc.subr's
own wait-for-start timer, not a stale pid (the service has no pidfile); the rc.d now
silences that one signal. The stop path exits 0 when the process is already gone,
kills the process group if one is left, and `rc_post` fails the stop if `:53187` is
still held, so a start never races a survivor. The ports above are the ones in `RAILS/apps.yml`; read them there if they change.

To deploy an exact commit, not the tip, run the workstation operator from a
clean checkout at that commit:
`VPS_DEPLOY_SHA=<sha> MASTER/bin/operator vps deploy all --remote`.
Do not invoke the host-side deployer directly. A stale
`/home/dev/.pub5-vps-deploy.lock` is reaped by the next supported run when its
owner is gone; every exit, including a halted `all`, releases it.

## Deploy-all disambiguation

The operator resolves deployment groups and app IDs from `RAILS/apps.yml`.
Group membership follows `deploy_root`, while `deploy_order` controls the
serial order. MASTER belongs to its own namespace; a RAILS group request cannot
silently include it. The degraded order moves the MASTER namespace last.
Four scripts read as “do everything”, and they do four different things. Pick
deliberately:

| Script | CI | Scope | When |
|--------|----|-------|------|
| `MASTER/bin/operator vps deploy <app|group|all> --remote` | **Yes** — workstation preflight and serial `bin/ci` for every selected Rails app; assets must be built and SHA-attested before SSH | Selected app, group or full fleet | Normal code release; vm23 only syncs, verifies, migrates and restarts |
| `ksh OPENBSD/bin/start_all_apps.sh` as `dev` | **No** — recovery only | Starts every inventory app with native `rcctl`; checks all services and pins them against `resource_guard.sh` shedding | Recovery after a deliberate decision to keep every app running despite load |

Use the workstation operator command; it must complete local tests before SSH.
The asset archive must also be transferred and attested for the pinned SHA;
vm23 refuses deployment when it is missing.

## Occasional operator tools

Nothing in the repo calls these — they are run by hand, which is exactly why
they need to be listed somewhere. An orphan script is indistinguishable from a
dead one until it is written down.

| Script | Run from | What it is for |
|--------|----------|----------------|
| `ruby OPENBSD/sync.rb` (as `doas ruby`) | vm23 | Mirror live `/etc` config **back into** `OPENBSD/`, with secret redaction. The repo→live direction is well travelled; this is the return leg, and skipping it is how `relayd.conf` drifted for weeks (see the warning under *OpenBSD deploy*). |
| `ruby OPENBSD/ptr_openbsd_amsterdam.rb --ipv4 … --hostname …` | anywhere | Set the PTR record via openbsd.amsterdam's `ptr4`/`ptr6` endpoints; `--ipv6` sets the v6 record. Needed only if the VM's IP changes. It prints the request as a dry run unless `APPLY_PTR=1` is set. |
| `vps_run_remote.sh`, `vps_install_all.sh`, `vps_on_vm_install.sh` | nowhere | Retired; refuse all execution. Prepare compatible artifacts off-host. |
| `sh OPENBSD/bin/amber_queue_sweep.sh [APP]` | vm23 | **Deletes** finished jobs, orphaned executions, unfinished Turbo broadcasts and duplicate media jobs from a Solid Queue backlog (amber by default); drain-jobs.sh runs due jobs, this removes what should never run. Named in `RAILS/amber/README.md` |
| `zsh OPENBSD/bin/deploy-diff.sh` | workstation | Read-only: runs `config_drift_check.rb --remote`, then diffs `relayd.conf` (which the check excludes) and prints `rcctl check`. It changes nothing in either direction; `sync.rb` above is what pulls the live side back into the repo. |
| `sh OPENBSD/bin/amber_queue_sweep.sh [APP]` | vm23 | Delete a stale Solid Queue backlog (finished jobs, orphaned executions, unfinished Turbo broadcasts, duplicate media jobs) with sqlite3, no Rails boot. `drain-jobs.sh` runs due jobs hourly; this removes what should never run. |

## Self-healing cron (vm23)

Tracked mirror: `OPENBSD/data/root.crontab` (installed idempotently by
`OPERATOR.sh`). Hand-edits on vm23 should be copied back to that file.

| Job | Schedule | Log / signal |
|-----|----------|--------------|
| `relayd-watchdog` | `*/5 * * * *` | syslog tag `relayd-watchdog` — restarts relayd when unhealthy or backend table stale. It does **not** heal `doas.conf`: that step ran `validate_doas.ksh` from a dev-owned checkout as root every five minutes and was removed, with the reason in the script's own header |
| `config-drift-check` | `*/15 * * * *` | `/var/log/config_drift.log` — relayd Host routes vs acme SANs vs NSD zones vs DNSSEC paths |
| `cpu-pressure-watch.sh` | `* * * * * -s` | five one-second CPU samples; `/var/log/cpu-watch.log`; heartbeat and pressure signal under `/var/db/pub5` |
| `network-watch.sh` | `*/5 * * * * -s` | `vio0` RX/TX byte deltas in `/var/log/network-watch.log`; optional provider-derived thresholds |
| `resource_guard.sh` | `*/5 * * * *` | sheds bsdports then amber under sustained pressure; critical pressure overrides the all-apps pin; `/var/log/resource_guard_history.log` |
| `uptime-check.sh` | `*/5 * * * *` | `/var/log/uptime-check.log`, with `ALLOW_BSDPORTS_DOWN=1` |
| `pub5-alert watch` | `*/5 * * * *` | `/var/log/pub5-alerts.log`, shown by `vps-state` — disk 90%, swap 92%, load at or above 2.00 for three checks (15 minutes), stale CPU/network monitor heartbeats, failed services except `brgen_jobs`, and a missing or stale (48h) dr-pull backup report. Ordinary recurring keys quiet for 6 hours |
| `drain-jobs.sh` | `5 * * * *` | `/var/log/drain-jobs.log` |
| `core-reclaim.sh` | `40 * * * *` | `/var/log/core-reclaim.log` — returns a core app's grown resident set |
| `keep-warm.sh` | `*/10 * * * *` | `/var/log/keep-warm.log` — brgen and amber only |
| `prune-guests.sh` | `20 4 * * *` | `/var/log/prune-guests.log` |
| `renew-certs.sh` | `0 2 * * 1` | `/var/log/cert-renewal.log` |
| `declutter-hygiene.sh` | `0 6 * * *` | `/var/log/declutter-hygiene.log` — nightly amber `DeclutterHygieneJob` by load-gated `rails runner`; its recurring schedule has no resident scheduler, so the wrapper is the only trigger |
| `ports-import.sh` | `0 3 * * *` | `/var/log/ports-import.log` — nightly bsdports `PortsImportJob`, same load-gated shape |
| `purge-deleted-users.sh` | `55 3 * * *` | `/var/log/purge-deleted-users.log` — nightly amber GDPR Art. 17 erasure (`UserPurgeJob`); five minutes after the documented 3:50 slot so a future resident scheduler cannot race it |
| `vps_weekly_integrity.sh` | `30 3 * * 0` | Tracked schedule and mirror payload exist. **Historical observation (2026-09-12):** absent from root's live crontab and `/usr/local/bin`. Current installation is unverified; compare the live crontab and installed file with the tracked mirror. |

Fifteen rows because `data/root.crontab` schedules fifteen jobs. This table listed four
for long enough that six self-healing jobs existed only in the file nobody
reads next to the one they do; the three recurring-schedule hygiene wrappers
(`declutter-hygiene.sh`, `ports-import.sh`, `purge-deleted-users.sh`) joined the
crontab after the last table audit and are now named here too.

A healer that works hides the fault that makes it run. `relayd-watchdog` stamps
each restart in `/var/db/pub4/relayd-watchdog.restarts` and raises a
`relayd-restarts` alert on the third inside an hour; `uptime-check.sh` raises
`uptime-down` when an endpoint is down for three ticks running. Sustained load
is watched by `pub5-alert watch` (1-minute load at or above 2.00 across three
consecutive five-minute checks) and shed by `resource_guard.sh` on its own load
and memory strikes. `cpu-pressure-watch.sh` samples five one-second `vmstat`
intervals each minute, writes an atomic pressure signal after sustained 80% CPU,
and records process identity only. The guard can override the all-apps pin under
confirmed CPU pressure, critical load or less than 6% available memory; it still
never restarts core services. `pub5-alert watch` also checks both monitor
heartbeats. `pub5-alert show` and `vps-state` print the durable alerts. The dr-pull job
reports to the box by writing `~dev/.dr_pull_ok` after each pull, which is what
the stale-backup alert reads.

`nsd-resign` is **not** in root crontab — it runs from `etc/daily.local` (daily
DNSSEC re-sign + backup pass). Failures surface in syslog (`daily.local` tag)
and `/var/log/nsd-resign` if present.

## Network accounting

Network accounting is observational until the provider supplies an agreed traffic
budget. `network-watch.sh` samples OpenBSD's cumulative
`netstat -I vio0 -b` byte counters and records RX/TX deltas and average bit
rates. Set `PUB5_NET_WARN_TX_BPS` and, if useful,
`PUB5_NET_WARN_RX_BPS` in the installed root cron environment only after
comparing Mischa's exact limits and measurement window. Zero means no threshold
alert. This is interface-wide accounting, not per-process attribution; use the
provider's flow reports and bounded connection/socket inspection to identify a
source. No PF shaping or blocking is applied automatically.

## External uptime check

Off-box detection (no alerting pipeline yet):

```sh
sh OPENBSD/bin/uptime-check.sh
```

A wrapper with no URL list of its own: it execs `health_check.rb --public-only
--all-ready-apps`, which derives the fleet from `RAILS/apps.yml` and the deploy
inventory. A second list here is how the paragraph came to name four hosts after
the wrapper had stopped naming any. Runs from a laptop or vm23, and `--public-only`
means it asks the internet and checks nothing on the box — the service, certificate
and relayd checks are the same script without that flag.

The Mac side carries the independent vantage: `MASTER/bin/mac-uptime-watch.sh`
runs on the operator's Mac under launchd or cron (every five minutes, one
shot, state in `~/.pub5/`). It polls each public host's `/up` and also SSHes
to `dev@brgen.no` with the documented `~/.ssh/id_ed25519_brgen` key to take
five one-second `vmstat` intervals. It raises a macOS notification after
three consecutive five-minute samples at 80% CPU (15 minutes), two at 95%
(10 minutes), three recovery samples below 60%, or two consecutive failed
SSH probes. That outside check still runs when vm23's own cron/watch process
is wedged. The on-box sampler is faster (five one-second samples per minute)
and supplies process-identity diagnosis and the optional-app shedding signal; the Mac check is
the independent alert path. The public `/up` checks still raise on the third
consecutive failure and recovery — catching DNS, TLS, relayd or registrar
failures from a real visitor's network. Hosts and waivers mirror
`uptime-check.sh` (`PUB4_UPTIME_HOSTS`, `PUB4_UPTIME_WAIVED`); drop the
bsdports.org waiver in the same commit on both sides when delegation returns.

## Post-deploy smoke (one page)

After `vps-deploy` / rcctl restarts, run:

```sh
# on vm23 — local ports + public + brgen HTML checks (no splash, nav tablist)
sh OPENBSD/bin/deploy-smoke.sh

# laptop / public only
sh OPENBSD/bin/deploy-smoke.sh --public

# policy: amber optional on 1GB hosts
ALLOW_AMBER_DOWN=1 sh OPENBSD/bin/deploy-smoke.sh
```

Checks `rcctl` (when present), localhost `/up` ports (master 53187, brgen 38182,
amber 61352), public HTTPS, free-RAM warning, and brgen homepage regressions.
vm23 has 1 GB, so three apps leave little headroom. Restart order when recovering: **master → brgen → amber → relayd**.

## vps_console.exp modes

Recovery-only — requires `I_UNDERSTAND_CONSOLE_RISK=1`. One script, the mode
as its first argument: `expect -f OPENBSD/bin/vps_console.exp <mode>`.

| Mode | Purpose |
|------|---------|
| `short [cmd]` | Bounded diagnostics: `uptime`, `hostname`, `uname -srm`, `vmstat 1 5`; 15s timeout |
| `status` | Tail install log + `rcctl check` master/brgen/amber/bsdports |
| `probe` | Raw console banner/login probe (debug connectivity) |
| `fix_key` | Install vm23 `authorized_keys` |
| `poll_install` | Inspect historic install log and process/rcctl snapshot; starts nothing |
| `start_install`, `install`, `sync_and_install`, `drop_install` | Retired; refuse before SSH, even with recovery approval |

Laptop SSH to vm23: `source OPENBSD/lib/ssh_vm23.sh` or `zsh
OPENBSD/lib/ssh_vm23.sh <cmd>`. Long deploys: `vm23_tmux deploy 'doas zsh
OPENBSD/OPERATOR.sh …'`.

## Rails deploy

Rehearse from the workstation checkout you intend to ship:
`OPENBSD/bin/rehearse` runs fast static deployment contracts. It does not replace
the selected Rails apps' full `bin/ci` suites or a booted Rails check. The
supported workstation operator performs preflight, selected Rails CI and asset
builds before it contacts vm23. vm23 verifies the pinned CI/preflight attestations
and checks the already-installed production bundle; it does not install gems,
run Rails suites or compile assets.

```zsh
cd /path/to/pub5
git status --short --branch
OPENBSD/bin/rehearse
MASTER/bin/operator vps deploy rails --remote
MASTER/bin/operator vps deploy brgen --remote
MASTER/bin/operator vps deploy all --remote --follow
```

Use `MASTER/bin/operator vps deploy <app|group|all> --remote` from the
workstation for production releases. `OPENBSD/bin/vps-deploy` is the pinned
host-side child and is not the workstation entrypoint. Group membership is
derived from `deploy_root` in `RAILS/apps.yml`; the `rails` group excludes
MASTER and does not apply the host mirror. The full `all` target applies the
reviewed `OPENBSD/mirror/**` payload before the serial application deploy.
The individual `RAILS/<app>/<app>.sh` entrypoints refuse root because they
source code from the dev-writable checkout. Do not run them with `doas`.
The production bundle must already be installed; a missing bundle is an
off-host build blocker, not permission to install gems on vm23.

Run Git maintenance only on a non-production checkout.

## Checks

```zsh
OPENBSD/bin/check                         # local static deploy checks
OPENBSD/bin/check-vps                     # vm23/live health checks; skips off-VPS
ruby OPENBSD/checks/integrity_check.rb              # full chain: production, phantom_fk, frontend, relayd, domain_align, crawl
ruby MASTER/tools/rails/crawl_probe.rb           # HTTP manifest + apps.yml ↔ deploy_inventory.json sync
MASTER_CRAWL_BROWSER=1 ruby MASTER/tools/rails/crawl_browser.rb   # Ferrum element crawl (workstation only)
cd MASTER && bundle exec ruby bin/probe integrity deploy crawl crawl-browser
```

`bin/probe deploy` and `bin/probe integrity` alias the integrity check. On macOS,
`crawl-browser` skips unless `MASTER_CRAWL_BROWSER=1` or
`PROBE_FORCE_BROWSER=1`. Matrix and blockers: `RAILS/README.md` ("Production
readiness" section).

## Secrets

`/etc/master.env`, `/etc/<app>.env`. Never commit. Operator keys stay in the
workstation environment.

## Recovery

Load shedding: `ksh OPENBSD/bin/resource_guard.sh` as `dev`; the wrapper refuses root and delegates to the installed root-owned runner. Full stack: `ksh OPENBSD/bin/start_all_apps.sh` (as dev; it uses native `rcctl`). Core health: `doas /usr/sbin/rcctl check master` (repeat for brgen/relayd)
pf`.

SSH lockout only: `ssh server4`, then `vmctl console vm23` (manual — not
agent-automated). pf lockout from console: `doas pfctl -t bruteforce -T flush`.

Any file changed on the VPS under `OPENBSD/` must be copied back to git and
committed.

## A daemon that answers ok and does nothing

`rcctl check` asks whether a process exists. Three things on vm23 were dead
behind a green answer, found 2026-09-11, and they are one class rather than
three incidents: the evidence of work and the evidence of life were the same
signal, so silence meant both.

**pflogd, suspended for 34 days.** `rcctl check pflogd` said ok; the process
title said `pflogd: [suspended]`. It had been handed a `/var/log/pflog` written
with a different snaplen than its own `-s 160`, and `pflogd(8)` is explicit
about what happens next: an invalid or incompatible file suspends logging until
a SIGHUP or SIGALRM. It retried on every 60-second flush and wrote
"Invalid/incompatible log file, move it away" into `/var/log/messages` each
time, which nothing reads. Packet filter logging was off from 8 August.

    doas pflogd -x -f /var/log/pflog        # integrity, without touching it
    doas mv /var/log/pflog /var/log/pflog.incompatible-$(date +%Y%m%d)
    doas rcctl restart pflogd
    ps -axo command | grep pflogd           # must read [running], not [suspended]

**brgen_jobs, failed.** The Solid Queue worker is not in `apps.yml`, so
`health_check.rb` — which walks the apps and the core services — could not see
it. `rcctl ls failed` names it. Nothing ran a background job for as long as it
was down.

**core-reclaim, inert since 30 August.** Its trigger was `rss_mb >= 320`, and
brgen resident reads 199M while its address space is 877M and swap sits at 76%.
The script's own header says RSS understates a swapped process; it then used
RSS as its only signal. So the reclaim never fired under exactly the pressure
it exists for, and the kernel did the work instead — `UVM: killed: out of swap`
21 times for brgen in one dmesg buffer, plus relayd once and three root shells.
It reads swap pressure as well as RSS now, and writes `/var/db/core_reclaim_seen`
on every run so "nothing to do" and "never ran" stop being the same silence.

`health_check.rb` asserts all three: the suspended title, `rcctl ls failed`, and
the heartbeat's age.

## Updates: syspatch, packages, release upgrades

There is no staging box (CLAUDE.md, "Refused, and why"), so staging an update
means recording the box's state and a way back before touching it. Observed on
vm23 on 2026-10-12: OpenBSD 7.8 GENERIC#54, `syspatch -c` lists 69 patches
(`002_xserver` to `070_wsdisplay`) and `/var/syspatch` holds only `78-001_syspatch`,
so none is applied. Among the 69 are services this box runs: `004_libssl` and
`060_libressl`, `005_smtpd`, `026_smtpd`, `038_smtpd`, `051_smtpd`, `013_httpd`,
`058_nsd`, `010_unbound`, `059_unbound`, `057_ldapd`, and kernel patches
(`040_elf`, `048_kernproc`, `049_ttyioctl`, `054_shmat`, `061_procargs`) that
take effect only after a reboot. `pkg_add -un` reports only `quirks`, so packages
(ruby 3.4.9p0, sqlite3 3.50.7p0, openssl 3.5.6v0, ffmpeg 6.1.3p0v1) are current
for the 7.8 package set. `/bsd.upgrade` and `/home/_sysupgrade` do not exist, so
no release upgrade is armed.

Patches are cumulative; `syspatch` applies all of them and cannot apply a subset.
The way back is `doas syspatch -r`, which reverts only the newest patch from
`/var/syspatch/<patch>/rollback.tgz`, so reverting a bad run is one patch at a
time and kernel patches need another reboot. Plan the window as a reboot.

Before the window:

1. `ruby OPENBSD/bin/dr-pull` on the Mac and `ruby OPENBSD/bin/dr-pull --drill`;
   a patched box is one failed boot from needing the pull.
2. `zsh OPENBSD/bin/deploy-diff.sh` and `ruby OPENBSD/bin/domain_watch.rb --tls`,
   saved, as the "before" for relayd, certificates and ports.
3. Note libvips: vm23 runs a locally built libvips (daily.local explains why
   `pkg_add -u` would replace it with a build that has no SVG loader); do not run
   `pkg_add -u` in the same window, and keep the console reachable.
4. Have the `server4` console session ready (`vmctl console vm23`, manual).

In the window: `ruby OPENBSD/bin/vps-admin updates apply` (`doas syspatch`), then
`doas reboot`. After a reboot the apps cold-boot together and starve each other on
one vCPU (the 2026-08-24 boot storm): start them one at a time, master and
`brgen_jobs` last, and wait for each to answer on its own port before the next.
Then `ruby OPENBSD/bin/domain_watch.rb --tls` against the saved "before". No
deploy is needed afterwards, because syspatch does not touch `/home`.

`vps-admin upgrade check` only reads the running release and the mirror. Do not
call `sysupgrade -n` a check: it downloads the sets and creates `/bsd.upgrade`,
which the bootloader runs at the next boot, whatever the reason for that boot.
Release upgrades go through `vps-admin upgrade stage` in a console-attended
window of their own, after 7.9 is out and the Ruby, Chromium and ffmpeg packages
exist for it.

## Repair playbooks

- Integrity failure: run `ruby OPENBSD/checks/integrity_check.rb` and fix the first
  failing check.
- App CI failure: reproduce it on the workstation with that app's `bin/ci`;
  never run a suite on vm23.
- Missing production gems: build the matching OpenBSD/Ruby ABI bundle on an
  isolated OpenBSD builder; never run `bundle install` on vm23.
- Missing or stale assets: build on the workstation and stage them with a
  `.pub5-build-sha` marker matching the pinned SHA; vm23 refuses to precompile.
- MASTER dead tap: build and attest `MASTER/web` assets on the workstation,
  stage them before restart, then verify `https://ai.brgen.no`. MASTER startup
  verifies only; it never compiles.
- relayd/domain drift: run `MASTER/checks/runner.rb domain_alignment` and
  `OPENBSD/checks/deploy_smoke_check.rb` before restarting relayd.
- pf lockout: use the server4 console and flush the `bruteforce` table; do not
  keep reconnecting.
- Silent TTS: `checks.tts` on `https://ai.brgen.no/health` is the authority, and
  it already checks the deploy — `health_check.rb` fails on `checks.tts false`,
  `MASTER/web`'s health controller 503s the whole endpoint on it, and
  `bin/check-vps` runs both. On the source side `MASTER/checks/runner.rb
  production` runs `MasterTtsCheck`, which pins the worker, the supervisor's
  bundle isolation and `rc.d/master`'s `ensure_daemon!`, and probes for a host
  backend when `MASTER_TTS_REQUIRE_HOST_BACKEND=1`. It is a capability check
  (`MASTER/bin/tts-worker` executable *and* EventMachine built with SSL, or
  espeak at `/usr/bin/espeak` or `/usr/local/bin/espeak`), not socket liveness —
  the daemon socket is spun up per synthesis. So `checks.tts true` with a silent
  tap is a web-route or audio-graph problem, not a missing binary. Do not go
  hunting for an `edge-tts` CLI: `Speech.edge_tts_available?` never consults one
  — edge TTS is the `rb-edge-tts` gem, reached only through the worker.
  `OPERATOR.sh` `pkg_add`s espeak, which is the fallback path.

## Patch examples

A good operator patch updates every authority affected by a domain or port
change, lists exact checks, and reports host, commands, result, and intentional
skips. A bad patch changes one app script, says only "restarted stuff", or runs
the full installer from macOS.

## Post-change

- Run `ruby OPENBSD/checks/health_check.rb --public --all-ready-apps`.
- Copy any live `/etc` changes back into `OPENBSD/mirror/etc/`.
- Put a lasting reason in a comment beside the config or script it explains, a
  standing refusal in `OPENBSD/CLAUDE.md`, and operator-only work in
  `MASTER/data/operator_seams.yml`.

## Launch wipe (demo data -> cold start)

Written 2026-08-22 as the cherry-picked answer to the demo-content launch
blocker; a runbook on purpose, not a script — GUARD_EXPENSIVE_OPS exists
precisely so no bin/ file carries a fleet-wide delete. Run it BY HAND, per app,
on launch day:

1. `ruby OPENBSD/bin/dr-pull` from the Mac — a verified pre-wipe snapshot.
2. On vm23, stop the app and its optional job worker: `doas /usr/sbin/rcctl stop <app>` and, if configured, `doas /usr/sbin/rcctl stop <app>_jobs`.
3. Move the primary aside (never delete): `mv
   /home/<app>/app/storage/production.sqlite3{,.pre-launch}`.
4. As the app user: `bundle exec bin/rails db:prepare` — schema, no seeds.
   Brgen demo seeds are the DEMO; a launch database starts empty. If a curated
   skeleton is wanted (cities, categories, admin), create a separate launch
   seed for that release, review it that week, and never reuse demo data.
5. Start the app with `doas /usr/sbin/rcctl start <app>` and, if configured, start its job worker with `doas /usr/sbin/rcctl start <app>_jobs`; then run the route-manifest probe.
6. The .pre-launch file stays until the first week survives; dr-pull keeps
   pulling nightly either way.

Not before the operator decides: which cities open, whether demo mode
(clearly-badged fictive content) is wanted instead of a wipe, and the
announcement noindex question. Those are product calls, not runbook steps.

## Source-level PF policy guard

Run `ruby OPENBSD/checks/pf_policy_check.rb` for the tracked `OPENBSD/mirror/etc/pf.conf` policy invariants, and `ruby OPENBSD/test/test_pf_policy_check.rb` for positive and negative fixtures. The guard checks that a default-deny rule precedes pass rules, inbound passes are scoped to `$ext_if`, and the explicit SSH exception precedes the quick `<bruteforce>` block. It rejects pass rules without explicit `$ext_if` scope, including protocol-specific passes such as `pass inet proto tcp all`. The only unscoped exception is the current explicit ICMP type allowlist (`echoreq`, `unreach`, `timex`), whose scope is retained as a deliberate tracked-policy exception.

This is a deliberately narrow policy check, not a replacement for OpenBSD's parser. Validate syntax on the target host with `pfctl -nf /etc/pf.conf` before applying a change. PF evaluates rules in order and the last matching pass/block rule decides the action unless `quick` terminates evaluation, so a terminal catch-all block is not a required policy invariant ([OpenBSD pf.conf(5)](https://man.openbsd.org/pf.conf)).


## Filesystem mirror and operator entrypoints

The deployment model remains deliberately simple: a filesystem tree maps onto
`/`. Historically the host was updated with `cp -R etc/ var/ /`, followed by
a reboot. The current mirror has grown beyond those two trees: its 119 tracked
files span `etc/`, `home/`, `usr/` and `var/`. The mapping is still direct:
`mirror/etc/<path>` → `/etc/<path>`, `mirror/usr/<path>` → `/usr/<path>`, and so on.

`OPENBSD/OPERATOR.sh` is the controlled equivalent of that copy, not a new
configuration-management layer. It copies only changed tracked files, applies
the declared owner and mode, verifies read-back, and keeps a recoverable backup.
It deliberately protects `sshd_config`; `doas.conf` has its own canary and
rollback path. Root cron is merged separately, and NSD signed zones are backed
up around re-signing. A blind recursive copy would bypass those safeguards and
could replace access policy or overwrite generated state.

A normal mirror apply does not reboot. It validates and activates only affected
services. Reboot is reserved for changes that actually require one (for example
a kernel/base-system patch), with a maintenance window and recovery path.

Use the native, Ruby-free installer for routine host configuration:

```sh
doas zsh OPENBSD/OPERATOR.sh --plan
doas zsh OPENBSD/OPERATOR.sh --apply
doas zsh OPENBSD/OPERATOR.sh --verify
```

The root crontab is managed separately from the filesystem mirror using
`OPENBSD/data/root.crontab` and `crontab(1)`. The redacted user shell
snapshot and sample environment are not installable payload. SSH configuration
is protected from routine replacement; doas configuration needs the explicit
`--doas` canary/rollback path.

`OPENBSD/BOOTSTRAP.sh` is retained for first-install and staged legacy
bootstrap/recovery only. It must not replace the routine mirror apply path.
