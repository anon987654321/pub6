#!/usr/bin/env zsh
set -euo pipefail
# Shared SSH helper for vm23 (dev@brgen.no).
#
# Source from deploy scripts:
#   source OPENBSD/lib/ssh_vm23.sh
#   vm23_ssh 'uname -a'
#   vm23_tmux deploy "doas zsh OPENBSD/OPERATOR.sh 2>&1 | tee /tmp/deploy.log"
#
# Direct invocation:
#   zsh OPENBSD/lib/ssh_vm23.sh 'cd /home/dev/pub5 && git pull'
#   zsh OPENBSD/lib/ssh_vm23.sh tmux deploy 'doas zsh OPENBSD/OPERATOR.sh'
#
# Env: SSH_USER SSH_HOST SSH_KEY REMOTE_PUB4
#
# SSH_HOST here is the host ALONE — the login is SSH_USER, and they are joined as
# ${SSH_USER}@${SSH_HOST} below. config_drift_check.rb and bin/deploy-diff.sh give
# the same variable the opposite meaning, login@host in one string, so exporting
# one file's SSH_HOST into another's yields dev@dev@brgen.no and every ssh fails.

: "${SSH_USER:=dev}"
: "${SSH_HOST:=brgen.no}"
: "${SSH_KEY:=${HOME}/.ssh/id_ed25519_brgen}"
: "${REMOTE_PUB4:=/home/dev/pub5}"

# Resolve the checkout without relying on the caller's working directory.
# %N at source time names this file, including when another script sources it.
typeset -g SSH_VM23_SOURCE=${${(%):-%N}:A}
typeset -g SSH_VM23_REPO_ROOT=${SSH_VM23_SOURCE:h:h:h}
typeset -g SSH_VM23_OPERATOR=${SSH_VM23_REPO_ROOT}/MASTER/bin/operator

vm23_rtfm() {
  [[ -x $SSH_VM23_OPERATOR ]] || {
    print -u2 "ssh_vm23: BLOCKED - local MASTER/bin/operator is unavailable; no SSH was opened"
    return 78
  }
  "$SSH_VM23_OPERATOR" rtfm --host "${SSH_USER}@${SSH_HOST}" --key "$SSH_KEY" \
    --source "$SSH_VM23_REPO_ROOT/OPENBSD/lib/ssh_vm23.sh" -- "$*"
}

# One copy of the usage, above the functions rather than in the dispatch at the
# foot of the file, and reachable as -h so an operator does not have to run the
# script with no argument to be told what it takes.
ssh_vm23_usage() {
  print -r -- "usage: ssh_vm23.sh <remote-command>
       ssh_vm23.sh exec <remote-command>
       ssh_vm23.sh tmux <session> <remote-command>

Env: SSH_USER SSH_HOST SSH_KEY REMOTE_PUB4"
}

typeset -ga VM23_SSH_OPTS=(
  -o BatchMode=yes
  -o StrictHostKeyChecking=yes
  -o IdentitiesOnly=yes
  -o ConnectTimeout=15
  # A deploy holds one session for an hour or more while vm23 swaps; without
  # keepalives the laptop's idle-timeout dropped it mid brgen rails_test.
  -o ServerAliveInterval=15
  -o ServerAliveCountMax=8
)
vm23_ssh() {
  [[ -f $SSH_KEY && -r $SSH_KEY ]] || { print -u2 "ssh_vm23: configured private key unavailable"; return 78; }
  vm23_rtfm "$*" || return $?
  ssh "${VM23_SSH_OPTS[@]}" -i "$SSH_KEY" "${SSH_USER}@${SSH_HOST}" "$@"
}

vm23_tmux() {
  typeset session=$1
  shift
  typeset cmd=$*
  typeset quoted_session=${(q)session}
  vm23_ssh \
    "if tmux has-session -t ${quoted_session} 2>/dev/null; then exit 75; fi; \
     tmux new-session -d -s ${quoted_session} ${(q)cmd}"
}

if [[ $ZSH_EVAL_CONTEXT == toplevel ]]; then
  case "${1:-}" in
    -h|--help)
      ssh_vm23_usage
      exit 0
      ;;
    tmux)
      shift
      vm23_tmux "$@"
      ;;
    exec)
      shift
      vm23_ssh "$@"
      ;;
    "")
      ssh_vm23_usage >&2
      exit 2
      ;;
    *)
      vm23_ssh "$@"
      ;;
  esac
fi
