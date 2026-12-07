# OPENBSD

Filesystem image for the production host (vm23).

Every path under `mirror/` maps 1:1 onto the host root.

```sh
# from repository root
doas cp -R OPENBSD/mirror/* /
```

### What lives here

- `mirror/etc/` — pf, relayd, httpd, acme-client, doas, sshd, rc.conf.local,
  rc.d scripts, mail, newsyslog, daily/weekly.local, litestream, login.conf
- `mirror/var/nsd/` — nsd.conf + zone templates
- `mirror/usr/local/` — host-installed scripts and helpers that belong on the box
- `mirror/home/johann/` — deliberate user files only

### Special cases

- **SSH / doas** — review before overwriting. These are high-impact.
- **Root crontab** — do not blind-copy. Source of truth is `data/root.crontab`
  (or the live crontab). Merge idempotently.
- **Secrets** — stay on the host (`/etc/*.env` and similar). Never committed here.
- **NSD signed zones** — host-owned under `/var/nsd/`. Only templates live in the mirror.
- **Daily/weekly.local** — may call scripts that currently live outside the mirror;
  keep those references accurate or move the scripts into `mirror/usr/local/bin/`.

### Rules

- This tree is the host shape only.
- Operator, deploy, check, inventory and release machinery belong in MASTER.
- Never run MASTER repairs, repository scans, tests, dependency installation
  or builds on the production host.

The previous OPERATOR.sh / plan-apply-verify layer, PATH_OWNERSHIP.yml,
bin/, lib/, checks/ and related scaffolding are legacy. Prefer the simple
copy above. Those tools will be moved into MASTER or removed in a follow-up.
