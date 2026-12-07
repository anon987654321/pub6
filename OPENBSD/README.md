# OPENBSD

The filesystem image for vm23. Each path in `mirror/` maps to the host root.

Prepare and verify releases off-host:

```zsh
ruby MASTER/bin/master deploy all --plan
```

The plan is read-only; live release admission remains blocked. Never
recursively copy the entire mirror onto vm23: preserve host ownership,
permissions, SSH and doas access, signed DNS zones, secrets and root cron.
Use a verified, serialized release with rollback.

Deployment machinery belongs in MASTER. The remaining operator tools and
[runbook](RUNBOOK.md) retain their existing safeguards during migration.
Never run repairs, scans, builds, tests or dependency installation on vm23.
