# Rails verification off-host

Use an isolated checkout and the locked bundle for each app. Record the Git SHA,
Ruby and Bundler versions, host, command, exit status, test counts and skips.
Never run the test lane on vm23. Keep a separate database ID per concurrent run.

From the repository root, run `ruby RAILS/test/run_all.rb`. Then run each
app’s `bin/ci` from its directory. For a focused run in brgen, amber or bsdports,
use a disposable test database and build the stylesheets before rendering pages.

```zsh
set -euo pipefail
export RAILS_ENV=test TEST_DB_ID="lane_$$" PARALLEL_WORKERS=1 BUNDLE_FROZEN=true
bundle check
bundle exec ruby -rzlib -rvips -e 'puts Vips.version_string'
bundle exec ruby bin/rails db:schema:load
bundle exec ruby bin/rails dartsass:build
bundle exec ruby bin/rails test
```

The schema load replaces the selected test database. Use a fresh ID.
Seeds can interfere with fixture foreign keys. Keep zlib headers paired with
their runtime, install libvips and confirm the platform’s sass-embedded binary.
Check migration timestamps against upstream before generating a migration.
Review schema diffs and exclude unrelated Solid schema header changes.

For the MASTER face, run `bin/ci` and `bin/dev` in RAILS/master. The latter
rehearses Falcon on loopback, checks the served assets and releases the listener.
Report focused and full runs separately. Recheck remote ancestry after publishing.

## What each test context needs

`MASTER/tools/lane/env_check.sh <app>` checks this list on the host in front
of you; each app's `bin/env-check` runs the same table. A dependency known
absent is a named skip, not a red.

| context | needs | notes |
| --- | --- | --- |
| contract suite (`ruby RAILS/test/run_all.rb`) | ruby, zlib/openssl/ffi, zsh, ksh | ksh only `test_maintenance_coordination`; the runner records its documented skip |
| brgen suite | libvips, sqlite3 dev, built stylesheet | `bin/rails dartsass:build` before any test that renders a page |
| amber suite | libvips, sqlite3 dev, built stylesheet | same dart rule; WardrobeMediaJob grades through postpro |
| bsdports suite | sqlite3 dev | 291 runs measure green without libvips |
| master suite | sqlite3 dev, webrick | `test_browser.rb` shells out to webrick |
| capture lanes / system tests | chromium | `RAILS/test/capture_*` and Capybara system cases |
| STUDIO (dilla, postpro, repligen, selfie) | libvips, numo | postpro `--help` under the lane Ruby says whether it can start |
