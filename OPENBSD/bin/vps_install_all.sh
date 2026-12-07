#!/bin/sh
# Retain the retired entrypoint so old automation fails closed.
printf '%s\n' 'REFUSING: on-host builds are retired; use a verified off-host release.' >&2
exit 69
