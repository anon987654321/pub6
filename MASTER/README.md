# MASTER

Constitutional agent. Rules: [`constitution.yml`](constitution.yml). Map: [`CORE.md`](CORE.md).

```sh
bin/master              # session
bin/master fix [paths]  # exhaustive repair until plateau
bin/master check        # detectors only
bin/master status       # constitution, model, voice, detectors
bin/master prompt [--full]
```

`MASTER_MODEL=provider:model` required for autonomous `/fix`.

Status: `PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`.
