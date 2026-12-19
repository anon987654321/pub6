#!/bin/sh
# Run bsdports' nightly ports-tree import once the box is quiet.
#
# PortsImportJob's only trigger is its recurring schedule, and bsdports holds
# no resident Solid Queue worker, so drain-jobs.sh can never start the worker
# it needs. This entry runs ports_import.rb directly, load-gated, no Solid
# Queue scheduler required. Crontab slot 03:00, tag ports-import.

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
[ -n "$RUBY" ] || { echo "ports-import: no runnable Ruby found" >&2; exit 1; }

CEILING=${PORTS_IMPORT_LOAD_CEILING:-3.0}
WAIT_TICKS=${PORTS_IMPORT_WAIT_TICKS:-15}
TICK_SECONDS=${PORTS_IMPORT_TICK_SECONDS:-120}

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
out=$(su -m bsdports -c "cd /home/bsdports/app && set -a && . /etc/bsdports.env && set +a && HOME=/home/bsdports RAILS_ENV=production $RUBY bin/rails runner /usr/local/bin/ports_import.rb" 2>&1)
status=$?

result=$(printf '%s\n' "$out" | grep '^platform=')

if [ "$status" -ne 0 ] || [ -z "$result" ]; then
  echo "$(stamp) bsdports FAILED (exit $status)"
  printf '%s\n' "$out"
  logger -t ports-import "bsdports ports import failed - see /var/log/ports-import.log"
  exit 1
fi

echo "$(stamp) bsdports $result"
