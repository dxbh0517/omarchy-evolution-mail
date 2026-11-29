# shellcheck shell=bash disable=SC2034
# (I_REPO is used by the tests that source this file)
# SPDX-License-Identifier: MIT
#
# Shared helpers for tests/integration/*.sh. Run each test through
# scripts/test-session so HOME/XDG dirs are temporary and the bus is private.

I_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
I_PREFIX="${DXBH_EVOLUTION_MAIL_TEST_PREFIX:-$HOME/.local/opt/dxbh-evolution-mail/current}"

i_skip() { printf 'SKIP %s\n' "$*"; exit 0; }
i_fail() { printf 'FAIL %s\n' "$*"; exit 1; }
i_ok()   { printf 'ok   %s\n' "$*"; }

i_require_session() {
  [[ "${DXBH_EVOLUTION_MAIL_NO_SYSTEMD:-0}" == 1 && "$HOME" == "${TMPDIR:-/tmp}"/* ]] \
    || i_fail "run me through scripts/test-session"
}

# Path of an EDS helper binary inside the prefix (libexec layout varies).
i_eds_bin() {
  local d
  for d in "$I_PREFIX/libexec" "$I_PREFIX/libexec/evolution-data-server" "$I_PREFIX/lib/evolution-data-server"; do
    [[ -x "$d/$1" ]] && { printf '%s' "$d/$1"; return 0; }
  done
  return 1
}

# Start the source registry from our prefix on the private bus; wait for
# its name. Sets I_REGISTRY_PID.
i_start_registry() {
  local bin n
  bin="$(i_eds_bin evolution-source-registry)" || i_skip "EDS not built in $I_PREFIX (S1 milestone M1)"
  "$bin" >"$HOME/registry.log" 2>&1 &
  I_REGISTRY_PID=$!
  for n in $(seq 1 50); do
    if gdbus introspect --session --dest "$(i_sources_name)" \
         --object-path /org/gnome/evolution/dataserver/SourceManager >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.2
  done
  i_fail "registry did not claim $(i_sources_name) (see $HOME/registry.log, tried $n times)"
}

i_stop_registry() {
  [[ -n "${I_REGISTRY_PID:-}" ]] && kill "$I_REGISTRY_PID" 2>/dev/null
  return 0
}

# Bus name of the registry; EDS 3.62 uses Sources5.
i_sources_name() { printf 'org.gnome.evolution.dataserver.Sources5'; }
