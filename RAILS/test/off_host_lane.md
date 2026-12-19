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
