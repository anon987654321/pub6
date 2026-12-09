# MASTER

Intelligence with discipline. MASTER helps people understand, repair and create
software and other work without accumulating needless complexity.

Ask a question, check a project or request a repair. Checks work offline;
repair requires a suitable local model or an attended relay. After verified
convergence, pub6 repair finishes with a scoped cosmetic review.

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
rake verify
```

For committed Rails changes, run `BASE=origin/main rake rails_lint` from
`MASTER` with the Rails RuboCop toolchain installed. Full app tests remain
separate. No hosted CI or automatic dependency installation is required.

Ctrl-C interrupts the current native turn; a project conversation with an incomplete tool exchange is reset, not replayed. Earlier writes and receipts remain. Provider-side cancellation is not assumed.

Bare interactive startup answers through free routes (oxllm, freellmpool,
OpenRouter free) as public text, starting the keyless freellmpool through `uvx`
when none answers. No API key is needed. Local models run only
with `MASTER_AUTO_INSTALL_MODELS=1`. Web mode requires WEBrick.
On Android, `bin/master mobile` inspects the local capabilities. With [Termux:Widget](https://github.com/termux/termux-widget) installed, `bin/master mobile --install-widget` creates a private foreground shortcut; refresh or add the widget in Android. `--remove-widget` removes only the unchanged shortcut. No background startup or wake lock is installed. On iOS, add the HTTPS web face to the Home Screen.

See the [operator guide](OPERATOR.md) for setup, models, recovery, council,
visual review and web deployment.

[Constitution](constitution.yml) · [Core map](CORE.md) · [Backlog](TODO.md)
