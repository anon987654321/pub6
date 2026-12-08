#!/usr/bin/env zsh
# Compatibility entrypoint: read-only release admission, never remote execution.
set -euo pipefail

case $# in
  0) app=brgen ;;
  1) app=$1 ;;
  *) print -u2 "usage: zsh RAILS/deploy.sh [TARGET]"; exit 3 ;;
esac

if [[ $app == --help || $app == -h ]]; then
  print -r -- "usage: zsh RAILS/deploy.sh [TARGET] (plan only)"
  exit 0
fi

print -r -- "deploy0: live deployment unavailable; local plan only"
exec ruby "${0:a:h:h}/MASTER/bin/master" deploy "$app" --plan
