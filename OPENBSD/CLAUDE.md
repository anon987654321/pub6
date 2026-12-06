# OPENBSD — tree contract

Apply [MASTER's constitution](../MASTER/constitution.yml) and
[law corpus](../MASTER/REFERENCE.yml). OPENBSD owns host configuration,
deployment and recovery. Start with the [project guide](README.md) and
[runbook](RUNBOOK.md); `data/operator.yml` records operator recipes.

Prefer native OpenBSD facilities. Preserve DNS, TLS, firewall, service and
rollback contracts. Treat missing inherited tooling as a deployment blocker.
vm23 remains production: no /fix, heavy builds or unverified migration.
