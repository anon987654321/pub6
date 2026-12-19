#!/bin/sh
# Run amber's GDPR erasure once the box is quiet.
#
# UserPurgeJob's only trigger is its recurring schedule, and amber holds no
# resident Solid Queue worker, so drain-jobs.sh can never start the worker it
# needs. The deletion grace period is 30 days and an erasure that never runs
# is a compliance violation, so this entry is deliberate: 03:55, five minutes
# after the documented slot, so a future resident scheduler cannot race it.
# UserPurgeJob also holds limits_concurrency to 1 for the queue path.
#
# This entry runs purge_deleted_users.rb directly, load-gated, no Solid Queue
# scheduler required. Crontab slot 03:55, tag purge-deleted-users.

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
[ -n "$RUBY" ] || { echo "purge-deleted-users: no runnable Ruby found" >&2; exit 1; }

CEILING=${PURGE_DELETED_USERS_LOAD_CEILING:-3.0}
WAIT_TICKS=${PURGE_DELETED_USERS_WAIT_TICKS:-15}
TICK_SECONDS=${PURGE_DELETED_USERS_TICK_SECONDS:-120}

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

# scan: intentional - STRICT_SHELL: this wrapper captures the runner's exit
# status (status=$?) and greps its output to drive the explicit failure report
# below; strict mode would abort at the first non-zero capture and skip the
# logger alert.
out=$(su -m amber -c "cd /home/amber/app && set -a && . /etc/amber.env && set +a && HOME=/home/amber RAILS_ENV=production $RUBY bin/rails runner /usr/local/bin/purge_deleted_users.rb" 2>&1)
status=$?

result=$(printf '%s\n' "$out" | grep '^purged_due=')

if [ "$status" -ne 0 ] || [ -z "$result" ]; then
  echo "$(stamp) amber FAILED (exit $status)"
  printf '%s\n' "$out"
  logger -t purge-deleted-users "amber GDPR erasure failed - see /var/log/purge-deleted-users.log"
  exit 1
fi

echo "$(stamp) amber $result"
