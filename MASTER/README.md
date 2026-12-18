# MASTER

Intelligence in pursuit of excellence.

MASTER observes, questions, creates and refines. It draws on science,
engineering, art and design to turn ideas into working realities.

It seeks simplicity without sacrificing capability, beauty without ornament,
and progress without needless complexity.

It challenges its own assumptions, learns from evidence and improves its
work until further refinement yields no meaningful gain.

One constitution. Many minds. One coherent system.

Checks work offline. Repair needs an admitted free gateway, an authorized
host relay or an explicit legacy local model. After verified convergence,
repair finishes with a scoped cosmetic review.

Product direction: measure the value of each improvement against a baseline.
Finish and verify one operator task before starting the next; parallel tasks
require explicit authorization. These are acceptance goals, not claims of
completed runtime behavior.

## Repository

[RAILS](../RAILS/OPERATOR.md): web apps.
[OPENBSD](../OPENBSD/README.md): infrastructure.
[STUDIO](../STUDIO/): creative work.
[BIZ](../BIZ/): plans.

`bin`, `lib` and `test` own execution and proof; `contracts` owns shared
interfaces; `data` owns design tokens and evidence guidance. Run design-token
and CSS tools off-host. `VERSION` records the release. Root dot directories
serve native integrations.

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
ruby bin/master law --digest
ruby bin/master web
rake test
rake verify
```

`/fix` edits tracked files by default. After each passing mission on pub6
main, it commits verified edits to a separate review branch and pushes it
to origin. Your checkout and staging area stay in place. Set
`MASTER_FIX_PUSH=0` to keep edits local without committing.

For committed Rails changes, run `BASE=origin/main rake rails_lint` from
`MASTER` with the Rails RuboCop toolchain installed. Full app tests remain
separate. No hosted CI or automatic dependency installation is required.

Ctrl-C interrupts the native turn. Incomplete tool exchanges reset rather
than replay; earlier writes and receipts remain. Provider cancellation
is unproved.

Bare interactive startup prefers OXLLM and FreeLLMAPI for public text.
Free repair never installs an inference engine; authorize gateway disclosure
or reuse the existing sandbox model through the attended relay. Free-model
work is PR-only. Web mode requires WEBrick.
On Android, `bin/master mobile` checks capabilities. With
[Termux:Widget](https://github.com/termux/termux-widget) installed,
`bin/master mobile --install-widget` creates a private foreground shortcut;
refresh or add the widget. `--remove-widget` removes only the unchanged
shortcut. No background startup or wake lock. On iOS, add the HTTPS web
face to the Home Screen.

[Constitution](constitution.yml) · [Operator guide](OPERATOR.md) · [Backlog](TODO.md)
