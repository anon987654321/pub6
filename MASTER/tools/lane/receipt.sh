#!/bin/bash
# Receipts runner for the off-host lane: one focused receipt, one migration,
# one stylesheet build, one rails-runner probe. The lane layout is whatever
# MASTER/tools/lane/bootstrap.sh produced.
#
#   MASTER/tools/lane/receipt.sh <command> <app-dir-relative-to-repo> [args...]
#
# Commands:
#   test <app> <test-path>...   focused bin/rails test run (schema-loaded DB)
#   all  <app>                  the app's whole suite (bin/rails test)
#   migrate <app>               bin/rails db:migrate in development
#   dart <app>                  build the stylesheets before page renders
#   runner <app> <script>       bin/rails runner with a schema-loaded test DB
#
# Environment: LANE_DIR (default ~/pub6-lane). Every run gets its own
# TEST_DB_ID, per RAILS/test/off_host_lane.md.
set -euo pipefail
CMD="$1"; APP="$2"; shift 2
LANE="${LANE_DIR:-$HOME/pub6-lane}"
REPO="$(cd "$(dirname "$0")/../../.." && pwd)"
export PATH="$LANE/pkgs/root/bin:$LANE/pkgs/root/usr/bin:$LANE/ruby/bin:$PATH"
export GEM_HOME="$LANE/ruby" GEM_PATH="$LANE/ruby"
export LD_LIBRARY_PATH="$LANE/pkgs/root/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export BUNDLE_FROZEN=true BUNDLE_PATH="$LANE/bundle"

cd "$REPO/$APP"

case "$CMD" in
  test)
    export RAILS_ENV=test TEST_DB_ID="lane_$$" PARALLEL_WORKERS=1
    bundle check
    bundle exec ruby bin/rails db:schema:load >/dev/null
    bundle exec ruby bin/rails test "$@"
    ;;
  all)
    export RAILS_ENV=test TEST_DB_ID="lane_$$" PARALLEL_WORKERS=1
    bundle check
    bundle exec ruby bin/rails db:schema:load >/dev/null
    bundle exec ruby bin/rails dartsass:build
    bundle exec ruby bin/rails test
    ;;
  migrate)
    export RAILS_ENV=development
    bundle exec ruby bin/rails db:migrate
    ;;
  dart)
    export RAILS_ENV=test
    bundle exec ruby bin/rails dartsass:build
    ;;
  runner)
    export RAILS_ENV=test TEST_DB_ID="${TEST_DB_ID:-lane_runner_$$}"
    bundle exec ruby bin/rails db:schema:load >/dev/null
    bundle exec ruby bin/rails runner "$@"
    ;;
  *)
    echo "unknown receipt command: $CMD (test|all|migrate|dart|runner)" >&2
    exit 2
    ;;
esac
