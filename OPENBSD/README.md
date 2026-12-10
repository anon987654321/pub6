# OPENBSD

The filesystem image for vm23 (`46.23.89.226`), the production OpenBSD host
for the Rails apps and MASTER. Applications and the deploy operator live
elsewhere. Each path under `mirror/` maps to the same path on the host.

Install only through a verified, serialized release with rollback. Do not
copy the mirror blindly over the host. Tracked cron entries and host files
do not prove that their installed copies agree.
Never overwrite host-only state: signed DNS zones, `/etc/*.env`, private
keys, or a live root crontab without merging.

## Host files

- `mirror/etc/` — pf, relayd, httpd, acme-client, doas, sshd, login.conf,
  rc.conf.local, rc.d, mail, newsyslog, daily/weekly.local
- `mirror/var/nsd/` — nsd.conf and zone sources (`*.zone`); signed files
  and DNSSEC keys stay on the host
- `mirror/usr/local/` — scripts installed on the box (cron, daily, helpers)
- `data/root.crontab` — source of truth for root cron (merge, do not blind-copy)

## Other owners

- Application code → `RAILS/`, `MASTER/`
- Deploy / release / check machinery → `MASTER/`
- Secrets, signed zones, live crontab state → host only

Prepare and verify releases **off-host**:

```zsh
ruby MASTER/bin/master deploy all --plan
```

The plan is read-only. The operator supports individual and serial fleet
releases, including MASTER. `deploy openbsd --release` admits updates to
existing maintenance scripts, manuals and httpd/relayd configuration when the installed bytes match
known Git history. Staging, checksums, atomic replacement and rollback use the
shared host lock. A detached host worker restores unconfirmed changes and
retains the lock when recovery is ambiguous. Web services require native
configuration admission and external health before acknowledgement. Unknown
drift, missing files, firewall, SSH, privilege and DNS configuration remain
blocked. Native end-to-end acceptance remains outstanding.
See [the operator guide](../MASTER/OPERATOR.md) for admission and rollback.
Never run repairs, repository scans, tests, dependency installation or builds on vm23.
