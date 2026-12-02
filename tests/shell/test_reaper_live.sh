#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# The reaper bundle (PLAN §8.A): runs from ~/.local/state/.../reaper/ with
# the plugin folder gone, covering rm -rf (git-managed remove), rename to
# .<id>.bak.* (non-git remove), debounce on a fast re-add, and no-op while
# the plugin is present.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

setup_case() {
  t_sandbox
  PLUGIN="$(t_plugin_copy)"
  t_fake_prefix "$PLUGIN" >/dev/null
  "$PLUGIN/bin/evolution-mail-ctl" activate >/dev/null 2>&1
  REAP="$XDG_STATE_HOME/dxbh-evolution-mail/reaper/reap"
  cp "$XDG_STATE_HOME/dxbh-evolution-mail/install.json" "$T_ROOT/install.copy"
}

assert_torn_down() {
  local label="$1"
  t_check "$label: wrapper gone" t_gone "$HOME/.local/bin/evolution-mail"
  t_check "$label: prefix gone" t_gone "$HOME/.local/opt/dxbh-evolution-mail"
  t_check "$label: units gone" t_gone "$XDG_CONFIG_HOME/systemd/user/dxbh-evolution-mail.service"
  t_check "$label: reaper bundle gone (last)" t_gone "$XDG_STATE_HOME/dxbh-evolution-mail"
  t_rc "$label: assert-clean" 0 bash "$T_REPO/tests/shell/dxbh-assert-clean.sh" "$T_ROOT/install.copy"
}

echo "  case: plugin present"
( setup_case
  out="$("$REAP" 2>&1)"
  t_check "present: no-op" grep -q 'nothing to do' <<<"$out"
  t_check "present: wrapper kept" test -x "$HOME/.local/bin/evolution-mail"
  t_done ) || exit 1

echo "  case: rm -rf (git-managed remove)"
( setup_case
  rm -rf "$PLUGIN"
  "$REAP" >/dev/null 2>&1
  assert_torn_down rm-rf
  t_done ) || exit 1

echo "  case: rename to .<id>.bak.* (non-git remove)"
( setup_case
  mv "$PLUGIN" "$T_ROOT/plugins/.io.github.dxbh0517.evolution-mail.bak.$(date +%s)"
  "$REAP" >/dev/null 2>&1
  assert_torn_down bak-rename
  t_check "bak folder itself left alone" test -d "$(echo "$T_ROOT"/plugins/.io.github.dxbh0517.evolution-mail.bak.*)"
  t_done ) || exit 1

echo "  case: fast re-add inside the debounce window"
( setup_case
  export DXBH_EVOLUTION_MAIL_REAP_DEBOUNCE=1.5
  mv "$PLUGIN" "$T_ROOT/moved-away"
  "$REAP" >"$T_ROOT/reap.out" 2>&1 &
  pid=$!
  sleep 0.4
  mv "$T_ROOT/moved-away" "$PLUGIN"
  wait "$pid"
  t_check "re-add: reported came back" grep -q 'came back' "$T_ROOT/reap.out"
  t_check "re-add: wrapper kept" test -x "$HOME/.local/bin/evolution-mail"
  t_check "re-add: prefix kept" test -L "$HOME/.local/opt/dxbh-evolution-mail/current"
  t_done ) || exit 1

echo "  case: wrapper launch-time check"
( setup_case
  rm -rf "$PLUGIN"
  "$HOME/.local/bin/evolution-mail" >/dev/null 2>&1 || true
  t_check "wrapper ran the reaper" t_gone "$HOME/.local/opt/dxbh-evolution-mail"
  t_done ) || exit 1
