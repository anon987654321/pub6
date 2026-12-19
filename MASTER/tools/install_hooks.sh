#!/bin/sh
# Point this clone at the repository's hooks. The hooks are the gate the lanes
# kept skipping: pre-commit refuses a cross-tree commit without consent,
# pre-push runs the boot smoke, refuses a patch recorded twice and runs
# `master check` over the trees the push touches.
#
#   MASTER/tools/install_hooks.sh [repo]
#
# Unset is the failure mode that matters: with no core.hooksPath, git runs the
# sample hooks and every guard above is advisory prose.
set -eu

repo="${1:-$(git rev-parse --show-toplevel)}"
git -C "$repo" config core.hooksPath .githooks
printf 'install_hooks: core.hooksPath = %s (%s)\n' "$(git -C "$repo" config --get core.hooksPath)" "$repo"
