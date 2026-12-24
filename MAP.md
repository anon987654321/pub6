# MAP

One screen that routes a fresh session into the tree. Every path named here
is asserted to exist by `RAILS/test/map_contract_test.rb`, so the map cannot
drift into the lie the tree elsewhere refuses to tell.

| question | answer |
| --- | --- |
| What owns what | `MASTER/` governance, CLI and tools; `RAILS/` the four Rails apps (`brgen`, `amber`, `bsdports`, `master`) plus the shared engine `__shared`; `OPENBSD/` host contracts; `STUDIO/` media tools (dilla, postpro, repligen, selfie); `BIZ/` the business documents |
| Where the backlog lives | `TODO.md` — the single consolidated ledger (one row per task, per-tree sections plus cross-tree council sections); gates at `MASTER/data/todo_gates_root.yml`; finished rows and earlier history in `TODO.archive.md` |
| Which suite runs which layer | `ruby RAILS/test/run_all.rb` — the contract suite (one process per file, cheap, runs on push). `RAILS/test/run_apps.rb` — the four app suites with the red ledger (slow, session granularity). Per app: `bin/ci` from its directory |
| Where session receipts and critique ledgers go | `RAILS/COUNCIL_LOGS/`, one row per landing in its `INDEX.md` |
| Where the red ledgers live | `RAILS/test/known_failures.yml` (contract files), `RAILS/test/known_app_failures.yml` (app-suite red files) |
| How to test off-host | `RAILS/test/off_host_lane.md` is the runbook; `MASTER/tools/lane/bootstrap.sh` rebuilds the lane on a bare host; `MASTER/tools/lane/receipt.sh` runs one focused receipt, suite, migration, dart build or rails-runner probe |
| Where the fleet inventory is | `RAILS/apps.yml` (admitted) and `RAILS/apps.horizon.yml` (not automatically admitted) |
| What the shared engine forbids | No engine migration path (`RAILS/__shared/lib/shared/engine.rb`): one migration per app, timestamps unique across apps |
| What a commit that touches `__shared` or `MASTER/lib` owes | A same-day full-suite receipt line quoted in the commit message |
