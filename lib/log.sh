# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Logging helpers and the CONTRACT exit codes. Sourced, never executed.

# CONTRACT exit codes.
# shellcheck disable=SC2034
{
  DX_EXIT_OK=0
  DX_EXIT_ERROR=1
  DX_EXIT_DEPS=2
  DX_EXIT_BUILD=3
  DX_EXIT_SKEW=4
  DX_EXIT_MASKED=5
  DX_EXIT_CONFLICT=6
  DX_EXIT_NO_DISPLAY=7
}

dx_log()  { printf '%s\n' "$*" >&2; }
dx_info() { printf '==> %s\n' "$*" >&2; }
dx_warn() { printf 'warning: %s\n' "$*" >&2; }

# dx_die CODE MESSAGE... — print and exit with a CONTRACT code.
dx_die() {
  local code="$1"
  shift
  printf 'evolution-mail-ctl: %s\n' "$*" >&2
  exit "$code"
}

dx_have() { command -v "$1" >/dev/null 2>&1; }

# True when we must not talk to the user's systemd manager (tests, hermetic
# sessions, or systemctl missing).
dx_no_systemd() {
  [[ "${DXBH_EVOLUTION_MAIL_NO_SYSTEMD:-0}" == 1 ]] || ! dx_have systemctl
}

dx_no_dconf() {
  [[ "${DXBH_EVOLUTION_MAIL_NO_DCONF:-0}" == 1 ]] || ! dx_have dconf
}

dx_sha256() { sha256sum "$1" | cut -d' ' -f1; }

dx_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
