# OPENBSD

Filesystem image for **vm23** (`46.23.89.226`).

vm23 is the production OpenBSD host for this repository: it runs the
**RAILS** apps (brgen, amber, bsdports, mrdamascy, …) and **MASTER/web**.
This tree is the host shape only — not the applications and not the
deploy operator.

Every path under `mirror/` maps 1:1 onto the host root.

```sh
# from repository root (review SSH/doas/cron/secrets first)
doas cp -R OPENBSD/mirror/* /
```

Prefer a verified, serialized release with rollback over a blind copy.
Never overwrite host-only state: signed DNS zones, `/etc/*.env`, private
keys, or a live root crontab without merging.

### What belongs here

- `mirror/etc/` — pf, relayd, httpd, acme-client, doas, sshd, login.conf,
  rc.conf.local, rc.d, mail, newsyslog, daily/weekly.local
- `mirror/var/nsd/` — nsd.conf and zone sources (`*.zone`); signed files
  and DNSSEC keys stay on the host
- `mirror/usr/local/` — scripts installed on the box (cron, daily, helpers)
- `data/root.crontab` — source of truth for root cron (merge, do not blind-copy)

### What does not

- Application code → `RAILS/`, `MASTER/`
- Deploy / release / check machinery → `MASTER/`
- Secrets, signed zones, live crontab state → host only

Prepare and verify releases **off-host**:

```zsh
ruby MASTER/bin/master deploy all --plan
```

The plan is read-only; live release admission remains blocked until the
release workflow is restored. Never run MASTER repairs, repository scans,
tests, dependency installation or builds on vm23.
