#!/bin/bash
set -eu
# What a full receipt run of one app needs, checked on the host you are
# standing on. The wishlist item this answers: the suites quietly needed
# libvips, zsh, ksh, webrick, chromium and a built stylesheet, and five
# environment reds were found by trial before any test ran (wishlist batch 4,
# cross-tree item 2). A documented skip beats a red with no name.
#
#   MASTER/tools/lane/env_check.sh <app>      # brgen|amber|bsdports|master|contracts
#
# Exit 0 when every required check for that app passes; exit 1 names what is
# missing. SKIP-OK lines are dependencies known-absent on this host with the
# recorded reason — the OPENBSD doctrine for a documented skip.
set -euo pipefail
APP="${1:-}"
LANE_TOOLS="$(cd "$(dirname "$0")" && pwd)"
# Self-configuring like receipt.sh: the lane is wherever LANE_DIR says (or
# ~/pub6-lane from bootstrap.sh), and its Ruby leads PATH. On a host with a
# system ruby that passes every check, nothing here is needed — the checks
# still run, they just answer with what they find.
LANE="${LANE_DIR:-$HOME/pub6-lane}"
if [ -x "$LANE/ruby/bin/ruby" ]; then
  export PATH="$LANE/pkgs/root/bin:$LANE/pkgs/root/usr/bin:$LANE/ruby/bin:$PATH"
  export GEM_HOME="$LANE/ruby" GEM_PATH="$LANE/ruby" BUNDLE_PATH="$LANE/bundle"
  export LD_LIBRARY_PATH="$LANE/pkgs/root/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
RUBY="${RUBY_BIN:-ruby}"

if [ -z "$APP" ]; then
  echo "usage: env_check.sh <brgen|amber|bsdports|master|contracts>" >&2
  exit 2
fi

status=0
say() { printf '%s\n' "$*"; }
check() { # check <label> <command...>
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    say "OK      $label"
  else
    say "MISSING $label"; status=1
  fi
}
skip_ok() { say "SKIP-OK $1 ($2)"; }

# App-scoped checks (bundle, stylesheet, sqlite) run from the app directory.
REPO="$(cd "$LANE_TOOLS/../../.." && pwd)"
case "$APP" in
  brgen|amber|bsdports|master) cd "$REPO/RAILS/$APP" ;;
esac

ruby_ok() { check "ruby ($($RUBY -v 2>&1 | cut -d' ' -f1-2))" "$RUBY" -e 'true'; }
extensions_ok() { check "ruby extensions zlib/openssl/ffi" "$RUBY" -rzlib -ropenssl -rfiddle -e 'true'; }
# The gems live in the app's locked bundle, so these load under bundler.
vips_ok() { check "libvips (bundle exec ruby -rvips)" bundle exec ruby -rvips -e 'Vips.version_string'; }
bundle_ok() { check "bundle check (frozen)" bash -c "BUNDLE_FROZEN=true bundle check"; }
sass_ok() { check "built stylesheet (bin/rails dartsass:build)" test -f app/assets/builds/application.css; }
sqlite_ok() { check "sqlite3 gem loadable" bundle exec ruby -rsqlite3 -e 'SQLite3::SQLITE_VERSION'; }
zsh_ok() { check "zsh (test_tool_gates)" zsh -fc 'true'; }
chromium_available() { command -v chromium >/dev/null || command -v chromium-browser >/dev/null || command -v google-chrome >/dev/null; }

case "$APP" in
  brgen)
    ruby_ok; extensions_ok; vips_ok; bundle_ok; sass_ok; sqlite_ok
    ;;
  amber)
    ruby_ok; extensions_ok; vips_ok; bundle_ok; sass_ok; sqlite_ok
    ;;
  bsdports)
    ruby_ok; extensions_ok; bundle_ok; sqlite_ok
    # The suite measures green without vips; reporting it as a named skip
    # rather than a surprise or a red is the whole point of this tool.
    if bundle exec ruby -rvips -e 'Vips.version_string' >/dev/null 2>&1; then
      say "OK      libvips (bundle exec ruby -rvips)"
    else
      skip_ok "libvips" "the bsdports suite measures 291 runs green without it"
    fi
    ;;
  master)
    ruby_ok; extensions_ok; bundle_ok; sqlite_ok
    check "webrick (MASTER test_browser)" "$RUBY" -rwebrick -e 'true'
    if ! chromium_available; then
      skip_ok "chromium" "only the capture lanes and system tests need it"
    else
      say "OK      chromium (capture lanes, system tests)"
    fi
    ;;
  contracts)
    ruby_ok; extensions_ok; zsh_ok
    # The runner is plain ruby (no bundle), so anything Ruby 3.4 demoted out
    # of the default gems must exist in GEM_PATH: MASTER/lib/master requires
    # base64 in four files, and the lane discovers that only here or by trial.
    check "base64 gem (demoted from the Ruby defaults, MASTER/lib requires it)" "$RUBY" -rbase64 -e 'true'
    check "minitest gem (demoted from the Ruby defaults, the runner parses its summaries)" "$RUBY" -rminitest/autorun -e 'true'
    # ksh serves only test_maintenance_coordination, which the runner
    # records as a documented skip when it is absent (the OPENBSD doctrine).
    if command -v ksh >/dev/null 2>&1; then
      check "ksh (test_maintenance_coordination)" ksh -c 'true'
    else
      skip_ok "ksh" "test_maintenance_coordination documents the skip on hosts without it"
    fi
    ;;
  *)
    echo "unknown app: $APP" >&2
    exit 2
    ;;
esac

if [ "$status" -eq 0 ]; then
  say "env-check $APP: ready"
else
  say "env-check $APP: missing requirements — see RAILS/test/off_host_lane.md for the recipe"
fi
exit "$status"
