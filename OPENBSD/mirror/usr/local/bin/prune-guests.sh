#!/bin/sh
# Prune brgen's and amber's guest rows once the box is quiet.
#
# Moved out of /etc/daily.local on 2026-08-14: daily starts at 01:30 and the
# box is at load 4.12 by the time it reaches daily.local, over the job's 3.0
# ceiling, so the guard refused every night — the schedule and the guard were
# fighting each other. This slot runs after daily(8) finishes and waits for
# the load to fall instead of skipping the night.
#
# HOME is set explicitly: cron leaves HOME=/var/log and su -m preserves it,
# which made bundler relocate the home directory on every run.
#
# The result is printed on stdout: brgen's production logger does not write to
# stdout, so the one daily.local run left no trace of brgen at all — a job
# that cannot be told from a nightly crash is the same defect as not running.
#
# bsdports has no `guest` column on users and is deliberately absent.
# Crontab slot 04:20, tag prune-guests.

set -eu

PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin
export PATH

RUBY=${PUB5_RUBY:-}
if [ -z "$RUBY" ]; then
  RUBY=/usr/local/bin/ruby
  if [ ! -x "$RUBY" ] || ! "$RUBY" -e 'exit 0' >/dev/null 2>&1; then
    RUBY=
    for _r in /usr/local/bin/ruby[0-9]*; do
      [ -x "$_r" ] || continue
      if "$_r" -e 'exit 0' >/dev/null 2>&1; then
        RUBY=$_r
        break
      fi
    done
  fi
fi
[ -n "$RUBY" ] || { echo "prune-guests: no runnable Ruby found" >&2; exit 1; }

CEILING=${PRUNE_GUESTS_LOAD_CEILING:-3.0}
WAIT_TICKS=${PRUNE_GUESTS_WAIT_TICKS:-15}
TICK_SECONDS=${PRUNE_GUESTS_TICK_SECONDS:-120}

stamp() { date -u +%FT%TZ; }

load_is_low() {
  "$RUBY" -e '
    n = `sysctl -n vm.loadavg 2>/dev/null`.scan(/\d+(?:\.\d+)?/)
    exit(1) if n.size < 3
    exit(n[1].to_f <= ARGV[0].to_f ? 0 : 1)
  ' "$CEILING"
}

wait_for_quiet() {
  i=0
  while [ "$i" -lt "$WAIT_TICKS" ]; do
    if load_is_low; then return 0; fi
    i=$((i + 1))
    sleep "$TICK_SECONDS"
  done
  return 1
}

if ! wait_for_quiet; then
  echo "$(stamp) skipped: load stayed over $CEILING for $((WAIT_TICKS * TICK_SECONDS / 60)) minutes"
  exit 0
fi

rc=0
for app in brgen amber; do
  status=0
  out=$(su -m "$app" -c "cd /home/$app/app && set -a && . /etc/$app.env && set +a && HOME=/home/$app RAILS_ENV=production $RUBY bin/rails runner /usr/local/bin/prune_guests.rb" 2>&1) || status=$?

  result=$(printf '%s\n' "$out" | grep '^removed=') || result=""

  if [ "$status" -ne 0 ] || [ -z "$result" ]; then
    echo "$(stamp) $app FAILED (exit $status)"
    printf '%s\n' "$out"
    logger -t prune-guests "guest prune failed for $app - see /var/log/prune-guests.log"
    rc=1
    continue
  fi

  echo "$(stamp) $app $result"
done
exit "$rc"
