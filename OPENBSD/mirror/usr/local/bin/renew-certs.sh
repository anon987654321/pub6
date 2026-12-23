#!/usr/bin/env zsh
# Renew TLS certs via acme-client; relayd reload only.
# DNSSEC signing is separate: usr/local/bin/nsd-resign (daily.local).
# TLSA records require coordinated key rollover; renewal never edits DNS.
set -euo pipefail

if [[ ${1:-} == -h || ${1:-} == --help ]]; then
  print "usage: doas /usr/local/bin/renew-certs.sh"
  print "  renew each held certificate acme-client.conf names; restart relayd only when one changed"
  exit 0
fi

# Serialize with mirror installation and DNSSEC renewal, including relayd restart.
# This job runs once a week, so a lock held for a moment must not cost the week.
LOCK_DIR=${OPENBSD_APPLY_LOCK_DIR:-/var/run/pub6-apply.lock}
typeset -i lock_wait=${RENEW_CERTS_LOCK_WAIT:-600} waited=0
until mkdir -m 700 "$LOCK_DIR" 2>/dev/null; do
  if (( waited >= lock_wait )); then
    print -ru2 -- "renew-certs: shared apply lock unavailable after ${waited}s: $LOCK_DIR"
    exit 75
  fi
  sleep 5
  waited+=5
done
release_apply_lock() {
  rm -f "$LOCK_DIR/owner"
  rmdir "$LOCK_DIR" || print -ru2 -- "renew-certs: stale lock remains: $LOCK_DIR"
}
trap release_apply_lock EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
print -r -- "pid=$$ started=$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$LOCK_DIR/owner"

# Overridable so the intersection below can be run against a fixture.
ACME_CONF=${RENEW_CERTS_ACME_CONF:-/etc/acme-client.conf}
SSL_DIR=${RENEW_CERTS_SSL_DIR:-/etc/ssl}

# Renew what we hold, not what we hope for.
#
# This was a hardcoded list of all 53 domains in acme-client.conf. Only nine of
# them have ever been issued a certificate; the other 44 are NXDOMAIN at their
# registrar, so every weekly run asked Let's Encrypt to validate 44 hostnames
# that do not resolve. That never actually happened, because the script's
# `#!/usr/bin/env zsh` shebang could not find zsh under cron's PATH and the job
# had never once run (see etc/crontab.vm23). Fixing the PATH armed it: the next
# Monday would have been the first real run, and it would have spent 44 failed
# authorizations against the account rate limit to renew nine certificates.
#
# The list is now an intersection of two facts on disk, both of which acme-client
# itself maintains:
#
#   /etc/ssl/<name>.crt        we hold a certificate for this name, and it is the
#                              exact file relayd loads
#   domain "<name>" { ... }    acme-client knows how to renew it
#
# Held-but-unconfigured names are excluded rather than attempted. There is one,
# ai.brgen.no, which is a SAN of brgen.no rather than a domain acme-client knows
# how to renew on its own — passing it in fails on a config lookup before a
# single packet leaves the box. Renewal covers exactly what is deployed, and
# first issuance stays a deliberate act.
typeset -a CONFIGURED HELD DOMAINS

CONFIGURED=()
while IFS= read -r line; do
  [[ $line == domain\ \"*\"* ]] || continue
  line=${line#domain \"}
  CONFIGURED+=(${line%%\"*})
done < $ACME_CONF

# (N) nullglob, :t basename, :r strip the final extension -- "amber.nu.crt"
# becomes "amber.nu". smtp.crt is smtpd's own self-signed certificate and
# is not ACME's to renew; cert.pem is the trust store.
HELD=($SSL_DIR/*.crt(N:t:r))
HELD=(${HELD:#smtp})

DOMAINS=(${HELD:*CONFIGURED})

if (( ${#DOMAINS} == 0 )); then
  print -ru2 -- "renew-certs: no held certificate matches a domain in $ACME_CONF - refusing to run"
  exit 1
fi

typeset -a skipped
skipped=(${HELD:|DOMAINS})
(( ${#skipped} )) && print -r -- "renew-certs: held but not in $ACME_CONF, skipping: ${skipped}"

# http-01 needs a listener on port 80, and relayd is not it: relayd.conf declares
# exactly one relay, `listen on 0.0.0.0 port 443 tls`. httpd serves /var/www/acme
# and nothing else. It was down on 2026-08-12 -- daily.out had been saying so under
# "Services that should be running but aren't" -- and the only visible symptom was
# bsdports.org failing to renew with 7 days left on its certificate while the other
# eight succeeded, because their authorizations were still cached at Let's Encrypt
# and did not need a challenge. Cached authorizations expire; this is the renewal
# that quietly stops working months before anyone notices.
if ! /usr/sbin/rcctl check httpd >/dev/null 2>&1; then
  print -ru2 -- "renew-certs: httpd is down - starting it, http-01 challenges need port 80"
  /usr/sbin/rcctl start httpd || print -ru2 -- "renew-certs: httpd would not start; renewals needing a challenge will fail"
fi

print -r -- "renew-certs: renewing ${#DOMAINS} of ${#HELD} held certificate(s): ${DOMAINS}"

# acme-client(1), OpenBSD 7.8: 0 means changed, 2 means up to date,
# 1 means failure. Count actual renewals without relying on mtime resolution.
# A needless relayd restart temporarily empties its health-checked tables.
typeset renewed=0 failed=0
for domain in $DOMAINS; do
  if acme-client -v -f "$ACME_CONF" "$domain"; then
    print -r -- "renew-certs: renewed $domain"
    (( renewed += 1 ))
  else
    rc=$?
    if (( rc == 2 )); then
      print -r -- "renew-certs: unchanged $domain"
    else
      print -ru2 -- "renew-certs: failed $domain (exit $rc)"
      (( failed += 1 ))
    fi
  fi
done

print -r -- "renew-certs: $renewed renewed, $failed failed of ${#DOMAINS}"

# restart, not reload. `rcctl reload relayd` sends SIGHUP, and relayd loads its
# tls keypairs in the parent before chroot -- a SIGHUP after the certificate files
# have been replaced leaves it accepting connections on 443 and answering none of
# them. Measured 2026-08-12: seven certificates renewed, one reload, and every host
# on the box returned curl (52) Empty reply from server until relayd was restarted.
# rcctl check reported relayd(ok) throughout, so nothing on the box disagreed.
#
# Only when something changed. A restart is a real interruption, and the common
# case is that nothing was renewed at all.
if (( renewed > 0 )); then
  print -r -- "renew-certs: restarting relayd to load $renewed replaced certificate(s)"
  /usr/sbin/rcctl restart relayd
else
  print -r -- "renew-certs: nothing renewed, leaving relayd alone"
fi

# Activate successful renewals even when another domain failed, but never
# report a completely successful maintenance run in that case.
(( failed == 0 )) || exit 1
