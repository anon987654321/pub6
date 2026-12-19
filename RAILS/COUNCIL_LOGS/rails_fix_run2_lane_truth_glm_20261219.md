# Mission receipt — /fix run 2 over RAILS: the lanes' load sets tell the truth

Run 2 opened the boundary run 1 never measured: the other three app suites
and the loader-level contracts. Its failing test was authored first —
`test_class_collision_contract_test.rb`, a static scan of every lane's real
load set (brgen's widened DEFAULT_TEST joins app tree, engines and
`__shared/test` into one process; each other app loads its own tree) — and it
went red on its first run, naming exactly one crash and nothing else.

## Findings and repairs

- **`MarketplaceCheckoutTest` under two superclasses** (`test/models/marketplace_checkout_test.rb:12` as `ActiveSupport::TestCase`, `test/system/marketplace_checkout_test.rb:12` as `ApplicationSystemTestCase`, since 5850f962): any `bin/rails test` that does not carry the lane's system-exclusion scope dies at require with `superclass mismatch` — the crash the sandbox itself hit on the natural invocation. The contract pins the load-time truth, not style: reopening one name under the SAME superclass stays legal (brgen's `Shared`, bsdports' `Ports`). Repair: the system side becomes `marketplace_purchase_flow_test.rb` / `MarketplacePurchaseFlowTest` — the system lane names surfaces and flows (`front_pages_hold_up`, `listening_party_audio`), while the models file keeps the model-named class it lawfully tests (`Marketplace::Checkout`). No other file referenced the old class.
- **`front_pages_hold_up_test.rb` PAGES hash** carried `"playlist"` twice (the f1859e6f sed folded `"radio" => ["radio", "/"]` into it) — a Ruby warning and, worse, the silent loss of the legacy-alias host visit. Repair: one playlist entry plus an explicit `"radio"` alias entry, restoring the pre-rename visit set of ten; parity proven by evaluation (10 entries, `radio == ["radio", "/"]`, `playlist == ["playlist", "/"]`). Verification debt named: the system lane needs Chromium, which this sandbox does not have — the run evidence comes from the ci host; the hash shape and syntax are proven here.
- **b4f8012f landed incomplete** (it arrived on origin during this run's window): `__shared/test/coverage.rb` gained `SimpleCov.merge_timeout 3600` and the local-vs-CI coverage-path branch, but `coverage_layout_test.rb` — whose stand-in exists precisely to mirror the real gem surface — was not updated: three failures (`undefined method 'merge_timeout' for module SimpleCov`) plus a stale path pin. Repair: the stand-in mirrors `merge_timeout` and the test pins its deliberate value (3600); the copy-tree pin now covers both documented branches — outside CI `coverage/brgen-local` (a focused run must not clobber a ci run in flight, the incident the commit records), under `CI=true` `coverage/brgen`.
- **First app-lane receipts for the other three apps on this host** (the instrument run 1 used only on brgen): amber 651 runs, 3376 assertions, 0 failures, 0 errors, 0 skips (133s); bsdports 297 runs, 988 assertions, 0 failures, 0 errors, 0 skips (33s); master 7 runs, 57 assertions, 0 failures, 0 errors, 0 skips (2s). All four red ledgers empty, no registration.

## Critique over the pass diff

- The collision contract's groups mirror what the lanes actually load (brgen's
  `Pub5TestScope` glob including `../__shared/test`; the shared suite also
  loads as its own group, since a focused `bin/rails test ../__shared/test`
  loads those files together — the sandbox hit that load this session). It
  found exactly one violation tree-wide and passes with the repair.
- The system-file rename keeps the underscore naming law (class = snake_case
  of path) on both sides; the contract suite and JS suite stayed green across
  the rename.
- The coverage fixture's `merge_timeout=3600` pin is deliberate: the next
  person who extends coverage.rb's SimpleCov surface gets a loud failure
  telling them to mirror the stand-in, instead of a mysterious red three
  files away.

## Receipts

- Contract suite at the landing tip: 151 file(s), 747 runs, 0 red (the +1
  file, +2 runs are the collision contract).
- node --test RAILS/test/*.test.mjs: 114 pass, 0 fail.
- run_apps.rb: amber/bsdports/master receipts above; brgen at the landing tip
  recorded in the INDEX row for this landing.
- coverage_layout_test.rb standalone: 4 runs, 17 assertions, 0 failures.
