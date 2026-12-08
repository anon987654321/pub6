#!/usr/bin/env zsh
# App entrypoint delegates to MASTER. The legacy mutation pipeline is not admitted.
set -euo pipefail

(( $# == 0 )) || { print -u2 "usage: zsh RAILS/bsdports/bsdports.sh (plan only)"; exit 3; }
exec zsh "${0:a:h:h}/deploy.sh" bsdports
