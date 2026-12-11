#!/bin/ksh
# Shed optional Rails services when vm23 is under pressure; restore them when
# pressure clears. Install: doas cp .../resource_guard.sh /usr/local/bin/ &&
# doas chmod 755 /usr/local/bin/resource_guard.sh
# Cron (root): */5 * * * * /usr/local/bin/resource_guard.sh

set -e

case ${1:-} in
-h|--help)
  echo "usage: /usr/local/bin/resource_guard.sh"
  echo "  shed bsdports, then amber, after GUARD_SHED_STRIKES (2) breaching ticks; restore when pressure clears"
  exit 0
  ;;
esac

# Runs from root's cron, and everything it starts (rcctl -> rc.d scripts,
# emergency_cpu.sh) inherits this PATH. Cron's own PATH has no /usr/local/bin,
# which is where curl, bundle34 and ruby34 live — see rc.d/master for what that
# cost. The rc.d scripts set their own PATH now; this makes the whole chain
# independent of who invoked it.
export PATH=/usr/local/bin:/usr/local/sbin:/usr/bin:/usr/sbin:/bin:/sbin

ALL_APPS_FLAG=/var/db/pub5_all_apps
SHED_STATE=/var/db/resource_guard_shed
# Consecutive breaching ticks required before anything is shed.
#
# Shedding used to fire on a single sample. vm23 is fine at rest — measured
# 2026-08-01 at 98% idle with zero paging (vmstat pi/po/fr all 0) — and only
# breaches transiently, when a deploy precompiles assets or an app cold-boots.
# One 5-minute sample landing inside that window took amber and bsdports down
# on essentially every deploy, and each restore then cost another tick apiece.
# Two consecutive breaches means a spike has to last past five minutes to count,
# which is the difference between "a deploy is running" and "the box is actually
# out of memory". The LOAD_CRIT path below is untouched and still acts on the
# first sample, because a genuine crisis should not wait.
SHED_STRIKES=${GUARD_SHED_STRIKES:-2}
STRIKE_STATE=/var/db/resource_guard_strikes
CPU_PRESSURE_FILE=/var/db/pub5/cpu-pressure
CPU_PRESSURE_MAX_AGE=420
CORE="master brgen"
# Ordered cheapest-to-lose first, because shedding now takes one per tick.
# bsdports is a low-traffic ports index and leads. amber is a real app with real
# users and goes last. Every entry here is a service someone loses, so the first
# shed already costs a site — there is no free step to spend before amber.
OPTIONAL="bsdports amber"
# vm23 is 1 vCPU (hw.ncpu=1) — load=1.0 just means the single core is fully
# busy, which is routine, not an emergency. Calm baseline ~0.5-1.4,
# restart-storm transient ~3-7, genuine OOM crisis ~4.6 sustained.
LOAD_WARN=2.5
LOAD_CRIT=5.0
# Deploy markers protect deploy-owned processes from stale-CI cleanup only.
# They never relax load, memory or CPU-pressure protection.
EMERGENCY=/usr/local/bin/emergency_cpu.sh
DEPLOY_FLAGS="/var/run/pub6-deploying-* /home/dev/pub5/.deploying*"
APPLY_LOCK=/var/run/pub6-apply.lock
# Recalibrated 2026-07-29 from the 916 ticks the history log had accumulated
# (2026-07-25..29), which is the dataset the note further down asked for.
# Observed: load p50=1.01 p75=1.69 p90=2.57; mem_avail p50=13 p75=24 p90=28.
# LOAD_RESTORE was 1.5, below the p50-p75 band, so restore needed the box to be
# quieter than it usually is. 2.0 sits between p50 and p75 and still stays well
# under LOAD_WARN, so shed and restore cannot chase each other.
LOAD_RESTORE=2.0
# Percent of physical RAM that must be AVAILABLE (free + buffer cache).
# History (2026-07-11): the guard originally measured vmstat's "pages free"
# alone, which excludes the OpenBSD buffer cache (~20% of RAM, reclaimable
# on demand). Any file I/O warming the cache dropped "free" below 12% while
# real available memory was fine, so the guard shed amber/bsdports
# on nearly every tick — a measurement artifact, not memory pressure. Free +
# Cache from top(1) is the honest availability signal. MEM_RESTORE > MEM_WARN
# gives hysteresis so shed/restore can't oscillate around one threshold.
#
# Recalibrated 2026-07-29 from the same 916-tick dataset. The hysteresis window
# was correct in shape but sat outside this box's operating range: median
# availability is 13%, one point above MEM_WARN, and MEM_RESTORE=20 was above
# the median entirely. Memory alone caused 334 of the 436 shed events, and the
# combined restore check opened on 19% of ticks against shedding on 48% — so the
# drift was one-way and amber/bsdports stayed down for days rather than
# self-recovering, which is not what OPENBSD/CLAUDE.md claims. 8/14 keeps the
# same 6-point hysteresis gap, straddling p50 instead of sitting above it.
# Cost: more paging for the two optional apps. Swap is 1264M and was at 365M.
#
# Recalibrated again 2026-08-14, MEM_RESTORE 14 -> 10, from 1550 ticks
# (~5.4 days). The 2026-07-29 pass above was right for its dataset and the
# dataset moved: it measured mem_avail p50=13 p75=24 and set 14 to straddle the
# median. Today the same log reads **p50=9, p75=10, p90=16** — the box carries
# more than it did — so 14 had drifted back above p75, which is the exact
# condition that pass was fixing. Second occurrence of one failure.
#
# Measured against the real check, not guessed: it opened on 7% of ticks, and
# memory alone blocked 89% of the non-shed ones. Sweeping the floor: 14 -> 7%,
# 12 -> 9%, 10 -> 23%, 9 -> 67%, 8 -> 83%. 10 is p75 and buys a restore
# opportunity roughly every 20 minutes instead of every 70.
#
# Why not 9, which opens the check on two thirds of ticks: it leaves one point of
# hysteresis above MEM_WARN, so a shed at 7% would restore at 9% and shed again.
# 10 keeps a 2-point band. It is narrower than the 6 points this file has
# defended twice, and that is the deliberate trade — a wide band on a box whose
# whole operating range is 8-16% is a band with no room to sit in.
#
# To be exact about the symptom, because the first draft of this note overstated
# it: restore is not dead, it is slow. Both apps were shed at 05:55 on 2026-08-14
# and the shed list had cleared itself by 08:55 — three hours, spent waiting for
# availability to climb past 14 on a box that sits at 9. At 10 that wait is the
# 23%-of-ticks case, well under an hour.
#
# What made it recur is that nothing watched the window at all. health_check.rb
# now fails while anything the guard shed is still down, which is the outage
# rather than a theory about thresholds — an earlier version of that check did
# reason from this log about whether the check was reachable, and measured against
# the real 1550 ticks it stayed silent through the very incident it was written
# for.
MEM_WARN=8
MEM_RESTORE=10

# All decimal comparisons and field reads below are pure ksh: the same
# hundredths-scaling arithmetic the retired minute CPU sampler used for its
# thresholds.
# No awk, no sed, no head, no tail (SHELL_DISCIPLINE), and one fewer fork per
# comparison on a box that runs this from cron every five minutes.
hundredths() {
  typeset v=$1 ip fp
  ip=${v%%.*}
  case $v in
  *.*) fp=${v#*.} ;;
  *) fp=0 ;;
  esac
  case $ip in
  '' | *[!0-9]*) print -r -- "" ; return 0 ;;
  esac
  case $fp in
  *[!0-9]*) print -r -- "" ; return 0 ;;
  esac
  while (( ${#fp} > 2 )); do fp=${fp%?}; done
  case $fp in
  '') fp=0 ;;
  ?) fp=${fp}0 ;;
  esac
  print -r -- $(( ip * 100 + 10#$fp ))
}

# at_least a b: zero when decimal a >= decimal b. Unreadable input is a
# non-zero status, so every caller keeps the fail-safe direction it had.
at_least() {
  typeset a b
  a=$(hundredths "$1")
  b=$(hundredths "$2")
  [[ -n $a && -n $b ]] || return 1
  (( a >= b ))
}

# mb_of "383M" -> 383; reads the K/M/G shapes top(1) prints and floors, the
# way the awk printf "%d" it replaced did.
mb_of() {
  typeset v=$1 num h
  num=${v%%[KMG]*}
  h=$(hundredths "$num")
  case $h in
  '' | *[!0-9]*) print -r -- 0 ; return 0 ;;
  esac
  case $v in
  *G*) print -r -- $(( h * 1024 / 100 )) ;;
  *K*) print -r -- $(( h / 102400 )) ;;
  *) print -r -- $(( h / 100 )) ;;
  esac
}

# The vmstat floor, one counter each: the first line ending in the phrase,
# first field, exactly what the anchored awk matches read.
vmstat_pages() {
  vmstat -s | while IFS= read -r l; do
    case $l in
    *" pages managed") set -- $l ; print -r -- "${1:-}" ; break ;;
    esac
  done
}

vmstat_free() {
  vmstat -s | while IFS= read -r l; do
    case $l in
    *" pages free") set -- $l ; print -r -- "${1:-}" ; break ;;
    esac
  done
}

# Kilobytes of resident memory one daemon user owns; 0 when ps finds none.
sum_rss() {
  # Capture first so a missing (shed) service user cannot trip pipefail and
  # prevent the guard from recording the rest of the fleet.
  ps_out=$(ps -o rss= -U "$1" 2>/dev/null) || ps_out=""
  print -r -- "$ps_out" | {
    typeset s=0 count=0 tok
    while read -r tok; do
      case $tok in
      '' | *[!0-9]*) continue ;;
      esac
      s=$(( s + tok ))
      count=$(( count + 1 ))
    done
    print -r -- "$s $count"
  }
}

# Read top(1)'s Memory line the way the awk block did: Free + Cache in MB.
# No Memory line at all prints empty, which sends the caller to the vmstat
# floor; a Memory line that changed shape prints 0, which sheds, as before.
#
# OpenBSD ksh will not parse a case/esac inside a $( ) group, so every case
# below lives in a named function body and the substitutions only call them.
memory_line() {
  top -b -n 1 2>/dev/null | while IFS= read -r l; do
    case $l in
    Memory:*) print -r -- "$l" ; break ;;
    esac
  done
}

top_avail_mb() {
  typeset mem_line tok prev f="" c=""
  mem_line=$(memory_line)
  [[ -n $mem_line ]] || { print -r -- "" ; return 0; }
  set -f
  set -- $mem_line
  set +f
  prev=""
  for tok in "$@"; do
    case $prev in
    Free:) f=$tok ;;
    Cache:) c=$tok ;;
    esac
    prev=$tok
  done
  print -r -- $(( $(mb_of "${f:-0M}") + $(mb_of "${c:-0M}") ))
}

# Field 2 is the 5-minute average. Shedding a site is expensive and reversible
# only on the next tick, so this guard reads the smoothed figure and not the
# 1-minute one core-reclaim.sh reads for its own, opposite question. The two
# have to disagree, so the scripts that read the load share no library; a shared
# file also means one more root-owned install target, since root sources only
# root-owned absolute paths.
set -- $(sysctl -n vm.loadavg 2>/dev/null)
load=${2:-}
# Failing toward 9.9 sheds. A guard that cannot read the load must assume the
# worst; assuming the best would disarm it exactly when sysctl is the thing
# struggling.
load=${load:-9.9}

# Available memory percent = (Free + Cache) / physmem.
# top's Memory line: "Memory: Real: 273M/578M act/tot Free: 383M Cache: 192M Swap: 562M/1264M"
mem_avail_pct=100
total_mb=$(( $(sysctl -n hw.physmem 2>/dev/null || echo 0) / 1048576 ))
avail_mb=$(top_avail_mb)
if [[ -n $avail_mb && $total_mb -gt 0 ]]; then
  mem_avail_pct=$(( avail_mb * 100 / total_mb ))
else
  # Fallback if top output changes shape: vmstat free pages (undercounts by
  # the buffer cache, so only trust it as a floor, never for restore).
  pages=$(vmstat_pages)
  free=$(vmstat_free)
  if [[ -n $pages && -n $free && $pages -gt 0 ]]; then
    mem_avail_pct=$(( free * 100 / pages ))
  else
    # Both measurements gone. The load arm above fails to 9.9 for exactly this
    # reason, and the memory arm used to fail the other way: it kept its 100%
    # initialiser, so `mem_avail_pct -lt MEM_WARN` was never true and the guard
    # went quietly deaf to memory-only pressure. 0 sheds on the next strike and
    # refuses to restore, which is a state a human sees. 100 was silence.
    mem_avail_pct=0
    logger -t resource-guard "memory unmeasurable - top and vmstat both failed, treating as 0%"
  fi
fi

# This script runs as root from cron every 5 minutes (etc/crontab.vm23).
# It used to dot-source validate_doas.ksh and stale_ci_cleanup.ksh out of
# ${GUARD_REPO:-/home/dev/pub5} — a dev-owned git checkout — which meant write
# access to either file was root code execution within 5 minutes, entirely
# independent of doas. It also called install_doas_conf_from_repo, so the repo's
# doas.conf was copied over /etc/doas.conf on every tick and any hand-hardening
# of the live file was reverted.
#
# Root now sources only root-owned absolute paths, installed at deploy time.
# Nothing here reads from a user-writable tree.
# Hardcoded, not ${GUARD_LIBEXEC:-...}: an environment-overridable path to a
# file root dot-sources is the exact shape of the hole this replaced. Ships from
# OPENBSD/mirror/usr/local/libexec/ via OPERATOR.sh install_root_configs.
GUARD_HELPER=/usr/local/libexec/stale_ci_cleanup.ksh
helper_loaded=0
if [[ -f $GUARD_HELPER && ! -L $GUARD_HELPER ]]; then
  . "$GUARD_HELPER"
  helper_loaded=1
else
  # Loud, not silent: the previous revision skipped quietly when the helper was
  # absent, so load-shedding cleanup could stop running unnoticed.
  logger -t resource-guard "trusted stale_ci_cleanup helper missing or symlinked at $GUARD_HELPER - cleanup skipped"
fi

shed=0
if at_least "$load" "$LOAD_WARN"; then shed=1; fi
if [[ $mem_avail_pct -lt $MEM_WARN ]]; then shed=1; fi

# A deploy is load this box was told to make. rc.d/{master,amber,brgen,bsdports}
# rc.d writes root-controlled /var/run/pub6-deploying-* until /up is ready.
# Read old markers during migration only, for launchers still using that path.
# These markers cover precompile,
# migrate, cold boot — which is exactly the transient breach SHED_STRIKES above
# describes, and exactly when this guard used to take amber and bsdports down.
# Restore then crawls back one service per 5-minute tick, so a deploy cost those
# two apps ten minutes of downtime that TLS hid, on every deploy.
#
# The locks have been written since the rc.d scripts were introduced and nothing
# has ever read them. Reading one is the whole fix: shedding in response to the
# operator's own deploy is the guard fighting the thing that asked for the work.
#
# Ahead of both the history log and the strike counter, so the log records the
# decision actually taken and a deploy tick is not counted as a strike that
# fires the moment the deploy ends.
#
# Only the shed side. Restore still waits for pressure to clear on its own
# terms — a deploy ending does not mean memory is free, and the one-per-tick
# stagger below exists because simultaneous cold boots re-trigger this guard.
#
# The flag comes off after the rc.d /up wait, so an rc.d run killed mid-wait
# leaves it behind. A flag older than DEPLOY_FLAG_MAX_AGE seconds (default 30
# minutes, well past the longest measured start) is treated as stale, or one
# interrupted restart would disable shedding for good.
DEPLOY_FLAG_MAX_AGE=${GUARD_DEPLOY_FLAG_MAX_AGE:-1800}
deploying=0
# The root-owned apply lease also covers admission and detached transactions.
[[ -e "$APPLY_LOCK" || -L "$APPLY_LOCK" ]] && deploying=1
_now=$(date +%s)
for _flag in $DEPLOY_FLAGS; do
  [ -e "$_flag" ] || continue
  _mtime=$(stat -f %m "$_flag" 2>/dev/null || echo 0)
  if [ $((_now - _mtime)) -le "$DEPLOY_FLAG_MAX_AGE" ]; then
    deploying=1
  else
    logger -t resource-guard "ignoring stale deploy flag $_flag"
  fi
done
# The stale-CI sweep runs after the flag is read, never before it. Its patterns
# are the deploy's own bin/ci and test run, so a sweep that ignored the flag
# killed the CI the deploy was waiting on: on 2026-10-27 it pkilled
# `bundle34 exec bin/ci` on three ticks of a brgen deploy whose flag the same
# ticks honoured by not shedding. A fresh flag means the CI is the
# work, not an orphan; a flag past DEPLOY_FLAG_MAX_AGE means it may be one.
if [[ $helper_loaded -eq 1 ]]; then
  if [[ $deploying -eq 1 ]]; then
    at_least "$load" "4.0" \
      && logger -t resource-guard "stale-ci cleanup skipped: deploy in progress (load=$load)"
  else
    (
      # Do not race a release that begins after the earlier observation.
      mkdir -m 700 "$APPLY_LOCK" 2>/dev/null || exit 0
      trap 'rmdir "$APPLY_LOCK"' EXIT
      trap 'exit 129' HUP
      trap 'exit 130' INT
      trap 'exit 143' TERM
      stale_ci_cleanup "$load" "$mem_avail_pct"
    )
  fi
fi

# CPU shedding is enabled only by the monitor's sustained-pressure state. The
# monitor requires several minute samples before writing this signal, so the
# guard may act on its first five-minute tick without another long delay.
cpu_pressure=0
if [[ -f $CPU_PRESSURE_FILE ]]; then
  read cpu_stamp cpu_busy < "$CPU_PRESSURE_FILE" || cpu_stamp=0
  case $cpu_stamp in *[!0-9]*|'') cpu_stamp=0 ;; esac
  case $cpu_busy in *[!0-9]*|'') cpu_busy=0 ;; esac
  cpu_age=$((_now - cpu_stamp))
  if (( cpu_stamp > 0 && cpu_age >= 0 && cpu_age <= CPU_PRESSURE_MAX_AGE && cpu_busy >= 80 )); then
    cpu_pressure=1
    shed=1
  fi
fi

# Load-history log: LOAD_WARN/LOAD_CRIT above were set from a single evening's
# observation (itself skewed high by concurrent deploys/agent activity, not a
# calm baseline) -- recalibrating them again by guesswork would repeat the
# same mistake. This gives a real dataset (`awk '{print $4}' | sort -n` etc.)
# to recalibrate from once enough ticks have accumulated. One line/5min ==
# ~2000 lines/week; rotated weekly via newsyslog (OPENBSD/mirror/etc/newsyslog.conf).
#
# The box-wide figures say pressure exists, not who made it, so each daemon
# user's resident memory follows them: every app runs as its own daemon_user,
# and summing by user counts the job worker and every Falcon fork with it. The
# fields go last so the positions a recalibration reads stay where they are.
rss=""
for app in $CORE $OPTIONAL; do
  # A shed app has no processes and ps exits 1; that is 0M, not a reason to end the tick.
  stats=$(sum_rss "$app") || stats="0 0"
  kb=${stats%% *}
  procs=${stats#* }
  rss="$rss rss_$app=$(( ${kb:-0} / 1024 ))M procs_$app=${procs:-0}"
done
# The tick's line is written once the tick has decided, not before. It used to
# be written here, ahead of the strike counter, with shed= carrying the raw
# breach: a first-strike tick that shed nothing read shed=1, and so did a tick
# with nothing left to shed. That is what the history log's shed counts, and
# what each recalibration above was measured from, so a holding tick looked
# like an outage. shed=1 now means a service was stopped on this tick; breach=
# and strikes= carry the pressure, appended so the earlier positions hold.
breach=$shed
strikes=0
shed_svc=""
log_tick() {
  _shed_now=0
  [[ -n $shed_svc ]] && _shed_now=1
  _tick="load=$load mem_avail=${mem_avail_pct}% shed=$_shed_now deploy=$deploying$rss cpu_pressure=$cpu_pressure"
  echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $_tick breach=$breach strikes=$strikes" \
    >> /var/log/resource_guard_history.log 2>/dev/null || true
}

# The all-apps pin protects ordinary operation, not a measured emergency.
# Confirmed CPU saturation, critical load or dangerously low available memory
# may still shed optional services. Deploy markers suppress stale-CI cleanup
# only; they never disable load shedding. Core services are never restarted.
all_apps_pinned=0
pin_override=0
[[ -f $ALL_APPS_FLAG ]] && all_apps_pinned=1
if [[ $all_apps_pinned -eq 1 ]]; then
  if [[ $cpu_pressure -eq 1 ]] || at_least "$load" "$LOAD_CRIT" || (( mem_avail_pct < 6 )); then
    pin_override=1
    logger -t resource-guard "overriding all-apps pin under critical pressure (load=$load mem_avail=${mem_avail_pct}% cpu_pressure=$cpu_pressure)"
  else
    log_tick
    exit 0
  fi
fi

# Consecutive-breach counter. Reset the moment a tick comes back clean, so
# strikes only accumulate for sustained pressure, never across unrelated spikes
# hours apart.
strikes=0
confirmed_pressure=0
if [[ $cpu_pressure -eq 1 || $pin_override -eq 1 ]]; then confirmed_pressure=1; fi
if [[ $confirmed_pressure -eq 1 ]]; then
  # CPU sampling or the all-apps emergency override already proved pressure;
  # do not add another five-minute strike before shedding.
  strikes=$SHED_STRIKES
else
  if [[ -f $STRIKE_STATE ]]; then
    strikes=$(cat "$STRIKE_STATE" 2>/dev/null || echo 0)
    [[ $strikes == +([0-9]) ]] || strikes=0
  fi
  if [[ $shed -eq 1 ]]; then
    strikes=$((strikes + 1))
  else
    strikes=0
  fi
fi
echo "$strikes" > "$STRIKE_STATE" 2>/dev/null || true

if [[ $shed -eq 1 && $strikes -lt $SHED_STRIKES ]]; then
  logger -t resource-guard \
    "pressure $strikes/$SHED_STRIKES (load=$load mem_avail=${mem_avail_pct}%) - holding"
  shed=0
fi

if [[ $shed -eq 1 ]]; then
  # One service per tick, the same way restore releases one per tick. Shedding
  # the whole OPTIONAL list on one breach gave up more than the pressure asked
  # for and then took three ticks to undo. The list is ordered cheapest-to-lose
  # first, so a mild breach costs bsdports and leaves amber up.
  for svc in $OPTIONAL; do
    if rcctl check "$svc" 2>/dev/null | grep -q '(ok)'; then
      logger -t resource-guard "shed $svc (load=$load mem_avail=${mem_avail_pct}% strikes=$strikes)"
      rcctl stop "$svc" 2>/dev/null || true
      shed_svc=$svc
      if ! grep -qx "$svc" "$SHED_STATE" 2>/dev/null; then
        echo "$svc" >> "$SHED_STATE"
      fi
      break
    fi
  done
  # tts-worker daemons are deliberately not killed here, though amber and
  # bsdports shed at this LOAD_WARN tier. On this box, load sits at LOAD_WARN or
  # above almost continuously (observed 3.3-6.4 over a full session, never
  # below 2.5) -- so the warm TTS socket pool was being reaped on nearly
  # every 5-minute tick, forcing every synthesis onto the slow cold-boot
  # oneshot path (fresh Ruby+Bundler+EventMachine+TLS handshake per request)
  # instead of a warm socket. TTS is core (see master's /health "tts is
  # mandatory per operator"), not optional like amber/bsdports. Core recovery
  # is deliberately manual; the periodic guard never restarts MASTER or Brgen.
fi

log_tick

# Restore path: undo our own shedding once pressure has genuinely cleared.
# One service per tick — the 5-minute cron interval staggers cold boots for
# free, avoiding the simultaneous-restart memory spike that re-triggers the
# guard. Only services this script shed (tracked in SHED_STATE) and that are
# still enabled in rc.d are restored, so deliberately disabled services
# (e.g. decommissioned services) stay down.
if [[ $shed -eq 0 && -s $SHED_STATE && $mem_avail_pct -ge $MEM_RESTORE ]]; then
  if ! at_least "$load" "$LOAD_RESTORE"; then
    (
      # Recovery may cold-boot an app; never compete with an admitted release.
      mkdir -m 700 "$APPLY_LOCK" 2>/dev/null || exit 0
      trap 'rmdir "$APPLY_LOCK"' EXIT
      trap 'exit 129' HUP
      trap 'exit 130' INT
      trap 'exit 143' TERM
      restored=""
      for svc in $(cat "$SHED_STATE"); do
        if ! rcctl get "$svc" status >/dev/null 2>&1; then
          # No longer enabled — drop from state without starting it.
          restored=$svc
          break
        fi
        if rcctl check "$svc" 2>/dev/null | grep -q '(ok)'; then
          restored=$svc
          break
        fi
        logger -t resource-guard "restore $svc (load=$load mem_avail=${mem_avail_pct}%)"
        if rcctl start "$svc" 2>/dev/null; then
          restored=$svc
        else
          # Keep the shed ledger entry: the next guard tick must retry rather than
          # forget a service whose start command failed.
          logger -t resource-guard "restore $svc failed; retaining shed state for retry"
          break
        fi
        break
      done
      if [[ -n $restored ]]; then
        grep -vx "$restored" "$SHED_STATE" > "${SHED_STATE}.tmp" 2>/dev/null || true
        mv "${SHED_STATE}.tmp" "$SHED_STATE"
      fi
    )
  fi
fi

crit=$LOAD_CRIT
if at_least "$load" "$crit"; then
  # Never auto-restart core production services from a periodic CPU guard.
  # emergency_cpu restarted MASTER and Brgen; MASTER rc_pre can precompile
  # assets for minutes on this single vCPU. A 5-minute cron tick could then
  # interrupt that work, launch another precompile, and repeat indefinitely.
  # Keep the guard's optional-service shedding above, but make core recovery
  # an explicit human decision after inspecting top(1) and the service logs.
  logger -t resource-guard "CRITICAL load=$load (threshold=$crit) - automatic core restart disabled; inspect processes and logs"
fi

exit 0
