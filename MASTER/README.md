# MASTER

`MASTER` — the constitutional agent for the pub6 monorepo.

[`RAILS`](../RAILS/OPERATOR.md) — web applications.
[`OPENBSD`](../OPENBSD/README.md) — infrastructure.
[`STUDIO`](../STUDIO/) — creative work.
[`BIZ`](../BIZ/) — plans.
[`constitution.yml`](constitution.yml) — absolute authority.
[`OPERATOR.md`](OPERATOR.md) — start, releases, certificates and models.
[`TODO.md`](TODO.md) — open work and evidence.
[`bin`](bin) — entry points.
[`lib/master`](lib/master) — execution.
[`test`](test) — proof.
[`contracts`](contracts) — shared interfaces.
[`data`](data) — design tokens and evidence guidance.

`bin/master` runs on a development machine with Ruby installed. Never run repair or heavy validation on vm23. A missing model route refuses repair; checks still run offline. Model fallback is a health-skipping round robin over the configured pool, never a silent substitution. Council observation runs serially unless the operator enables `MASTER_COUNCIL_PARALLEL=1` for exactly three distinct models. A missing local capability — zsh, ksh or libvips — becomes a named skip in the suite receipt, and an unexplained skip still fails.
