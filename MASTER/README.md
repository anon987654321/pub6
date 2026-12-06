# MASTER

Constitutional agent. Rules: [`constitution.yml`](constitution.yml). Map: [`CORE.md`](CORE.md).

```zsh
cd MASTER
ruby bin/master        # session
ruby bin/master fix MASTER
ruby bin/master check MASTER
ruby bin/master status
ruby bin/master prompt --full
rake test
```

A local Ollama daemon with exactly one installed model is discovered without
credentials. Otherwise select `MASTER_MODEL=provider:model` explicitly.
No configured model means offline checks only. Use a local provider when
repository contents must stay local.

Repair changes are limited to admitted files; arbitrary model shell commands
cannot bypass that boundary. Closing checks use runtime-owned commands.
Consequential redesign can invoke a read-only council: three separate
specialist conversations, twelve proposals, two reciprocal critique rounds.
One configured model can fill all three roles; these are not independent
model providers. Review is not rendered or listening evidence.

[Face preview](web/index.html) is a standalone browser surface. The microphone
and camera stay local. The terminal is not connected to the Ruby runtime yet.

Status: `PASS` · `FAIL` · `INCONCLUSIVE` · `REFUSED`.
