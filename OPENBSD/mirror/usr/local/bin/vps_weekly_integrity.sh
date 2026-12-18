#!/usr/bin/env sh
# Weekly vm23 public health only. Repository integrity runs off-host. OPERATOR.sh
# installs it to /usr/local/bin and etc/crontab.vm23 runs it Sunday 03:30 as root.
set -eu

ROOT="${PUB5_ROOT:-/home/dev/pub5}"
RUNAS="${PUB4_WEEKLY_USER:-dev}"
LOG=/var/log/pub4/weekly_integrity.log

# root owns the schedule; root reads not one line of the checkout. Everything
# under $ROOT is dev-writable, so sourcing lib/ci_lock.sh or running
# integrity_check.rb as root hands root to whoever wrote there last — the same
# escalation OPERATOR.sh refuses for config_drift_check, crontab.vm23 refuses for
# uptime-check, and resource_guard.sh:135 records as having been reachable within
# five minutes. root therefore does three things, all outside the checkout: makes
# the log directory, opens the log, and drops privilege. $0 is the installed
# root-owned copy, so the re-exec runs root's file as dev rather than dev's file
# as root, and the inherited descriptor keeps the log root:wheel 640, which is
# what etc/newsyslog.conf rotates it as. Every check below only measures, so dev
# is enough to run them; dev is also the account bin/vps-deploy already runs as.
INSTALLED=/usr/local/bin/vps_weekly_integrity.sh
if [ "$(id -u)" -eq 0 ]; then
  # Only the root-owned copy may run as root. Invoked from the checkout, root
  # would already be executing a dev-writable file by the time it reached the
  # privilege drop below.
  if [ "$0" != "$INSTALLED" ]; then
    echo "vps_weekly_integrity: as root, run $INSTALLED, not $0" >&2
    exit 2
  fi
  mkdir -p /var/log/pub4
  chmod 755 /var/log/pub4
  exec su "$RUNAS" -c "PUB5_ROOT='$ROOT' '$0'" >>"$LOG" 2>&1
fi

# One definition of the lock path; it moved out of world-writable /var/tmp.
# The checks this job was written to run were removed from the tree at f1ef8602
# (OPENBSD/TODO.md, "Open weekly-health repair"); a missing dependency must exit
# named into the weekly log, not as sh's bare "not found" under set -eu. The
# admission decision — replacement health-only contract or retiring the schedule
# — stays open in OPENBSD/TODO.md until the installed preimage is verified.
for _dep in lib/ci_lock.sh lib/ruby_select.sh checks/health_check.rb; do
  if [ ! -f "${ROOT}/OPENBSD/${_dep}" ]; then
    echo "$(date -u +%FT%TZ) degraded: OPENBSD/${_dep} is absent from the tree; the weekly health check cannot run. Admission decision open in OPENBSD/TODO.md"
    exit 3
  fi
done
. "${ROOT}/OPENBSD/lib/ci_lock.sh"
. "${ROOT}/OPENBSD/lib/ruby_select.sh"
LOCK=$(pub5_ci_lock_path)

# Probe the flock with-ci-lock and CiGuard take, rather than asking fuser(1):
# where fuser is missing the old test was simply false, and the run went ahead
# racing CI. ruby exits 0 only when the lock is held by someone else.
if [ -f "$LOCK" ] && "$RUBY" -e 'exit(File.open(ARGV[0]).flock(File::LOCK_EX | File::LOCK_NB) ? 1 : 0)' "$LOCK" 2>/dev/null; then
  echo "$(date -u +%FT%TZ) skip: pub4 CI lock held"
  exit 0
fi

echo "== $(date -u +%FT%TZ) weekly health start"
cd "$ROOT"
status=0
"$RUBY" OPENBSD/checks/health_check.rb --public --all-ready-apps --json || status=1
echo "== $(date -u +%FT%TZ) weekly health end status=$status"
exit "$status"
