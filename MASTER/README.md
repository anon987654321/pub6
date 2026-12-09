# MASTER

Intelligence with discipline. MASTER helps people understand, repair and create
software and other work without accumulating needless complexity.

Ask a question, check a project or request a repair. Checks work offline;
repair requires a suitable local model or an attended relay.

## Start

On a development machine with Ruby installed, never on vm23 for repair:

```zsh
cd MASTER
bin/master
ruby bin/master check MASTER
ruby bin/master fix MASTER
ruby bin/master status
ruby bin/master deploy all --plan
ruby bin/master prompt --full
ruby bin/master web
rake test
```

Bare interactive startup reuses a local model, discovers configured loopback
compute gateways for public chat, or prepares one local lead on an
unprivileged development machine. No API key is needed. Set
`MASTER_AUTO_INSTALL_MODELS=0` for offline startup. Web mode requires WEBrick. See the [operator guide](OPERATOR.md) for setup,
model configuration, recovery, council, visual review and web deployment.

[Constitution](constitution.yml) · [Core map](CORE.md) · [Backlog](TODO.md)
