#!/usr/bin/env sh
# Weekly vm23 public health only. Repository integrity runs off-host. OPERATOR.sh
# installs it to /usr/local/bin and OPENBSD/data/root.crontab runs it Sunday 03:30 as root.
set -eu

ROOT="${PUB6_ROOT:-/home/dev/pub6}"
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
  exec su "$RUNAS" -c "PUB6_ROOT='$ROOT' '$0'" >>"$LOG" 2>&1
fi

# The public check runs as the unprivileged operator. No release lock or builds.
cd "$ROOT"
for ruby in /usr/local/bin/ruby /usr/local/bin/ruby[0-9]*; do
  [ -x "$ruby" ] || continue
  exec "$ruby" MASTER/tools/openbsd/weekly_health.rb
done
echo "weekly health: no Ruby interpreter" >&2
exit 3
