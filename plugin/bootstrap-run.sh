#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Runs `evolution-mail-ctl bootstrap` for the panel's Set up button, inside the
# Omarchy floating terminal (sudo may prompt). It leaves three files the
# Service watches in the runtime dir:
#   bootstrap.lock  held (flock) for the whole run → bar state "building"
#   bootstrap.log   the output; the panel shows the last "==> step" line
#   bootstrap.rc    the exit code, written last → "idle"/"error"
#
# usage: bootstrap-run.sh CTL RUNTIME_DIR [bootstrap args...]
set -uo pipefail

ctl="${1:?usage: bootstrap-run.sh CTL RUNTIME_DIR [args...]}"
dir="${2:?usage: bootstrap-run.sh CTL RUNTIME_DIR [args...]}"
shift 2

mkdir -p -- "$dir"
chmod 700 -- "$dir"
exec 8>"$dir/bootstrap.lock"
if ! flock -n 8; then
  echo "Mail setup is already running in another window."
  exit 1
fi

rm -f -- "$dir/bootstrap.rc"
: >"$dir/bootstrap.log"
"$ctl" bootstrap "$@" 2>&1 | tee -a "$dir/bootstrap.log"
rc=${PIPESTATUS[0]}
printf '%s\n' "$rc" >"$dir/bootstrap.rc.tmp"
mv -f -- "$dir/bootstrap.rc.tmp" "$dir/bootstrap.rc"
exit "$rc"
