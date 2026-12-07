#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Contacts open (PLAN §8.I): the Contacts view opens in our instance and
# reads the local address book from our EDS.
#   gapplication action org.dxbh.EvolutionMail create-from-remote 'addressbook'
#   -> our EDS AddressBook factory is activated on the private bus
#   -> (Hyprland) a window of class org.dxbh.EvolutionMail titled "…Contacts…"
#   -> still a single org.dxbh.EvolutionMail owner
#
# Run: scripts/test-session tests/integration/contacts_open.sh
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
i_require_session

# ---- S3 app helpers (kept inline: lib.sh belongs to S1) ----
S3_BUS=org.dxbh.EvolutionMail
S3_PATH=/org/dxbh/EvolutionMail/Bridge
S3_IFACE=org.dxbh.EvolutionMail.Bridge
S3_APP_PID=""

s3_require_app() {
  [[ -x "$I_PREFIX/bin/evolution" ]] || i_skip "Evolution not built in $I_PREFIX (milestone M2)"
  grep -q . < <(find "$I_PREFIX/lib" -name 'module-dxbh-omarchy.so' -print -quit) \
    || i_skip "module-dxbh-omarchy not built in $I_PREFIX (milestone M2)"
  [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || i_skip "no display (skipped-no-display)"
}

# Point ctl at the prefix from inside the temp HOME.
s3_link_prefix() {
  mkdir -p "$HOME/.local/opt/dxbh-evolution-mail"
  ln -sfn "$I_PREFIX" "$HOME/.local/opt/dxbh-evolution-mail/current"
}

s3_start_app() {
  export DXBH_EVOLUTION_MAIL_DEBUG=1 DXBH_EVOLUTION_MAIL_NO_SOUND=1
  "$I_PREFIX/bin/evolution" --background >>"$HOME/evolution.log" 2>&1 &
  S3_APP_PID=$!
  local n
  for n in $(seq 1 150); do
    if grep -q "$S3_IFACE" < <(gdbus introspect --session --dest "$S3_BUS" --object-path "$S3_PATH" 2>/dev/null); then
      return 0
    fi
    kill -0 "$S3_APP_PID" 2>/dev/null || i_fail "evolution exited early (see $HOME/evolution.log)"
    sleep 0.2
  done
  i_fail "Bridge did not appear after $n tries (see $HOME/evolution.log)"
}

s3_stop_app() {
  [[ -n "$S3_APP_PID" ]] || return 0
  gdbus call --session --dest "$S3_BUS" --object-path /org/dxbh/EvolutionMail \
    --method org.freedesktop.Application.ActivateAction quit '[]' '{}' >/dev/null 2>&1 || true
  local n
  for n in $(seq 1 50); do kill -0 "$S3_APP_PID" 2>/dev/null || break; sleep 0.2; done
  kill "$S3_APP_PID" 2>/dev/null || true
  wait "$S3_APP_PID" 2>/dev/null || true
  S3_APP_PID=""
}

s3_bridge() {
  local method="$1"
  shift
  gdbus call --session --dest "$S3_BUS" --object-path "$S3_PATH" --method "$S3_IFACE.$method" "$@"
}

s3_prop() {
  gdbus call --session --dest "$S3_BUS" --object-path "$S3_PATH" \
    --method org.freedesktop.DBus.Properties.Get "$S3_IFACE" "$1" | sed -E "s/^\(<'(.*)'>,\)$/\1/"
}

# s3_wait_for TIMEOUT_S CMD... : retry until CMD succeeds.
s3_wait_for() {
  local timeout="$1" n
  shift
  for n in $(seq 1 $((timeout * 5))); do
    "$@" && return 0
    sleep 0.2
  done
  return 1
}

# "('folder://local/dxbh-test', '3')" -> sets S3_FOLDER and S3_UID
s3_parse_ss() {
  S3_FOLDER="$(sed -E "s/^\('([^']*)', '([^']*)'\)$/\1/" <<<"$1")"
  S3_UID="$(sed -E "s/^\('([^']*)', '([^']*)'\)$/\2/" <<<"$1")"
  [[ -n "$S3_FOLDER" && -n "$S3_UID" && "$S3_FOLDER" != "$1" ]] || i_fail "unexpected reply: $1"
}
# ---- end S3 app helpers ----

s3_require_app
trap s3_stop_app EXIT
s3_start_app

names() {
  gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
    --method org.freedesktop.DBus.ListNames
}
book_active() { grep -Eq "'org\.gnome\.evolution\.dataserver\.AddressBook[0-9]+'" < <(names); }

gapplication action "$S3_BUS" create-from-remote "'addressbook'"
s3_wait_for 20 book_active || i_fail "AddressBook factory never started (Contacts view did not load a book)"
i_ok "Contacts view opened; our AddressBook factory is active"

if command -v hyprctl >/dev/null && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v jq >/dev/null; then
  contacts_window() {
    hyprctl clients -j 2>/dev/null | jq -e --argjson pid "$S3_APP_PID" \
      '[.[] | select(.pid == $pid and (.class == "org.dxbh.EvolutionMail") and (.title | test("contacts"; "i")))] | length > 0' \
      >/dev/null
  }
  s3_wait_for 10 contacts_window || i_fail "no org.dxbh.EvolutionMail window titled Contacts"
  i_ok "window class org.dxbh.EvolutionMail shows Contacts"
else
  echo "note window title not checked (no Hyprland/hyprctl/jq in this session)"
fi

owners="$(names | grep -o "'$S3_BUS'" | wc -l)"
[[ "$owners" == 1 ]] || i_fail "expected one $S3_BUS, found $owners"
kill -0 "$S3_APP_PID" || i_fail "app exited"
i_ok "single instance"
