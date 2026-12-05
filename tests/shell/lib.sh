# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Helpers for tests/shell/test_*.sh. Every test runs in a throwaway sandbox:
# temp HOME, XDG dirs and runtime dir; systemd and dconf are never touched.

T_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
T_FAILS=0
T_PASSES=0

t_sandbox() {
  T_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/dxbh-shell-test.XXXXXX")"
  trap 't_cleanup' EXIT
  mkdir -p "$T_ROOT"/{home,config,data,cache,state,runtime,plugins}
  chmod 0700 "$T_ROOT/runtime"
  export HOME="$T_ROOT/home"
  export XDG_CONFIG_HOME="$T_ROOT/config"
  export XDG_DATA_HOME="$T_ROOT/data"
  export XDG_CACHE_HOME="$T_ROOT/cache"
  export XDG_STATE_HOME="$T_ROOT/state"
  export XDG_RUNTIME_DIR="$T_ROOT/runtime"
  export DXBH_EVOLUTION_MAIL_STATE_DIR="$XDG_RUNTIME_DIR/dxbh-evolution-mail-test-$$"
  export DXBH_EVOLUTION_MAIL_NO_SYSTEMD=1
  export DXBH_EVOLUTION_MAIL_NO_DCONF=1
  export DXBH_EVOLUTION_MAIL_REAP_DEBOUNCE=0.2
  unset DXBH_EVOLUTION_MAIL_LOCK_FILE DXBH_EVOLUTION_MAIL_PATCHES_DIR \
        DXBH_EVOLUTION_MAIL_MODULES_DIR DXBH_EVOLUTION_MAIL_TARBALL_DIR \
        DXBH_EVOLUTION_MAIL_RUNTIME_UNIT_DIR DXBH_EVOLUTION_MAIL_DEV
}

t_cleanup() {
  [[ -n "${T_ROOT:-}" && "$T_ROOT" == "${TMPDIR:-/tmp}"/dxbh-shell-test.* ]] && rm -rf -- "$T_ROOT"
  return 0
}

# Copy the plugin files into $T_ROOT/plugins/io.github.dxbh0517.evolution-mail so tests can
# delete or rename "the plugin folder" freely. Prints the copy's path.
t_plugin_copy() {
  local dest="$T_ROOT/plugins/io.github.dxbh0517.evolution-mail" d
  mkdir -p "$dest"
  for d in bin lib data upstream manifest.json; do
    [[ -e "$T_REPO/$d" ]] && cp -a "$T_REPO/$d" "$dest/"
  done
  printf '%s' "$dest"
}

# t_fake_prefix PLUGIN_DIR — a "completed build" for the current lockhash.
t_fake_prefix() {
  local plugin="$1" hash prefix
  hash="$(DXBH_EVOLUTION_MAIL_DEV=1 "$plugin/bin/evolution-mail-ctl" dev lockhash)"
  prefix="$HOME/.local/opt/dxbh-evolution-mail/$hash"
  mkdir -p "$prefix"/{bin,lib/systemd/user,share/dbus-1/services,share/glib-2.0/schemas}
  printf '#!/bin/sh\necho fake-evolution "$@"\n' >"$prefix/bin/evolution"
  chmod +x "$prefix/bin/evolution"
  printf '[Unit]\nDescription=fake EDS registry\n[Service]\nExecStart=%s/libexec/evolution-source-registry\n' "$prefix" \
    >"$prefix/lib/systemd/user/evolution-source-registry.service"
  printf '[D-BUS Service]\nName=org.gnome.evolution.dataserver.Sources5\nExec=%s/libexec/evolution-source-registry\n' "$prefix" \
    >"$prefix/share/dbus-1/services/org.gnome.evolution.dataserver.Sources5.service"
  printf 'evolution-data-server 3.62.2\nevolution 3.62.2\nevolution-ews 3.62.2\n' >"$prefix/.dxbh-versions"
  printf 'dxbh-src/2 sha256-verified-extract\n' >"$prefix/.dxbh-provenance"
  printf '%s\n' "$hash" >"$prefix/.dxbh-complete"
  printf '%s' "$hash"
}

t_ok()   { T_PASSES=$((T_PASSES + 1)); printf '  ok   %s\n' "$1"; }
t_fail() { T_FAILS=$((T_FAILS + 1)); printf '  FAIL %s\n' "$1"; }

t_check() {
  # t_check DESCRIPTION COMMAND... — pass when COMMAND succeeds.
  local d="$1"
  shift
  if "$@"; then t_ok "$d"; else t_fail "$d"; fi
}

t_eq() {
  if [[ "$2" == "$3" ]]; then t_ok "$1"; else t_fail "$1 (expected '$3', got '$2')"; fi
}

# t_rc DESCRIPTION EXPECTED COMMAND... — exit status must equal EXPECTED.
t_rc() {
  local d="$1" want="$2" got=0
  shift 2
  "$@" >/dev/null 2>&1 || got=$?
  t_eq "$d" "$got" "$want"
}

t_not() { ! "$@"; }

t_gone() { [[ ! -e "$1" && ! -L "$1" ]]; }

t_done() {
  printf '  %d passed, %d failed\n' "$T_PASSES" "$T_FAILS"
  ((T_FAILS == 0))
}
