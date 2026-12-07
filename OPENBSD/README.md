# OPENBSD

Infrastructure you can trust begins with knowing what runs, where it lives
and how to recover it. OPENBSD holds the settings, installation tools and
recovery instructions for the server that serves our applications.

vm23 remains on the existing pub5 production release. This tree describes
the intended host configuration; its presence in pub6 does not establish
that the new release is ready for deployment. Start with [RUNBOOK.md](RUNBOOK.md)
before changing a live server. Never run MASTER repairs, repository scans,
tests, dependency installation or builds there. Legacy BOOTSTRAP.sh is for
isolated non-production hosts only.

## Filesystem mirror

`OPENBSD/mirror/` is a filesystem image: each path beneath it maps to the
same path beneath the host root.

```text
mirror/etc/relayd.conf                  -> /etc/relayd.conf
mirror/usr/local/bin/resource_guard.sh  -> /usr/local/bin/resource_guard.sh
mirror/var/nsd/etc/nsd.conf              -> /var/nsd/etc/nsd.conf
```

The old `doas cp -R mirror/* /` command expresses the same basic idea. The
routine installer is its guarded equivalent; do not replace it with a blind
recursive copy.

From the repository root, inspect, apply and verify the mirror:

```sh
doas zsh OPENBSD/OPERATOR.sh --plan
doas zsh OPENBSD/OPERATOR.sh --apply
doas zsh OPENBSD/OPERATOR.sh --verify
```

The installer uses tracked regular files only. It backs up changed files,
validates supported configurations, installs their declared ownership and
mode, and activates affected services. It does not delete unrelated host
files. SSH configuration is protected; `doas.conf` has a separate guarded
path; the managed root crontab is merged rather than copied as a file.

## Full production release

Inspect local release admission with `ruby MASTER/bin/master deploy all --plan`
from the repository root. This reads Git, inventory and SSH identity availability;
it never connects, builds or deploys and returns an incomplete release status.

The inherited pub5 full-release command was `MASTER/bin/operator vps deploy all --remote`.
That entrypoint is not present in pub6. Do not run a substitute or deploy this
checkout until the release and rollback workflow is restored and verified.
The host-side deployer also refuses a native MASTER revision before changing
the shared checkout, including for Rails-only targets.

The inherited workflow pins one revision, applies the mirror, then deploys every active
application in `RAILS/apps.yml`, including MASTER's in-place web app.
Live-operation prerequisites and the direct `doas`/`rcctl` workflow are documented
in [RUNBOOK.md](RUNBOOK.md). Read it before SSH, `doas`, deployment, DNS, service
changes or recovery.

## Native MASTER service migration

Prepare a separate local source snapshot from clean main at cached origin/main:

```zsh
ruby OPENBSD/bin/stage-master /path/to/existing/output-directory
```

The directory is created outside the checkout and contains the native runtime,
static face assets, constitution and a file-by-file Git blob and SHA-256 manifest.
No credentials, dependency installation, remote transfer, service activation or
production state are included. The snapshot is not a platform-tested release.
Verify the staged directory again against the trusted Git commit before using it:

```zsh
ruby OPENBSD/bin/stage-master --verify COMMIT STAGED_DIRECTORY
```

The verifier refuses extra paths, altered bytes, links, modes and a mismatched
manifest. It runs off-host against the source repository, not against an
untrusted manifest alone. Keep the current service and its state until startup
and rollback are proven.


On a separate development host with Falcon installed, rehearse the native
face from the repository root with `ruby MASTER/web/probe.rb --rehearse`.
The probe exercises the staged `falcon.rb` configuration through `falcon host`
with one worker on loopback port 53188. The same probe and configuration are
included in the verified source snapshot. This does not install packages,
change the mirror, start production services,
or read production credentials. Retain the existing pub5 service and its
persistent data. A successful loopback probe is not authorization to cut over:
OpenBSD startup and rollback, TLS routing, Rails preview and all legacy API
contracts still need independent proof. Follow RUNBOOK.md for native operations.

Retain the legacy origin and database while staging the native face on a
separate approved HTTPS origin. Rails can select that face with
`MASTER_WEB_PREVIEW_URL` and `MASTER_WEB_PREVIEW=1`; its server-side ingress
can be moved independently with `MASTER_WEB_INGRESS_URL`. No relayd, DNS,
service or database changes are implied by these application settings.

## Ownership

- `OPENBSD/mirror/` contains tracked filesystem payload, not operator tools.
- `OPENBSD/bin/`, `lib/`, `checks/` and `test/` contain the tooling and
  proof; they are not copied wholesale to the host root.
- `RAILS/apps.yml` is the application and domain source of truth.
  `deploy_inventory.json` is a generated deployment projection; regenerate
  it with `ruby OPENBSD/bin/sync_deploy_inventory.rb`, never edit it by hand.
- Host secrets remain in `/etc/*.env`; signed NSD zones remain host-owned
  under `/var/nsd/`. The root crontab source is
  `OPENBSD/data/root.crontab`.

Read [CLAUDE.md](CLAUDE.md) for operational sharp edges and
[PATH_OWNERSHIP.yml](PATH_OWNERSHIP.yml) before changing a path. The exact-release
manual and evidence requirements are defined in [RUNBOOK.md](RUNBOOK.md).
Render the local pub5 manual pages from the repository root:

```sh
MANPATH="$PWD/OPENBSD/mirror/usr/local/man" man -P cat 8 vps-deploy
```
