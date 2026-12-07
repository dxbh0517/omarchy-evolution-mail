#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Open message (PLAN §4): a fixture message is injected into the local
# "dxbh-test" folder, announced like new mail, and opened through the
# open-message app action.
#   Bridge.InjectLocalMessage(new-1.eml)          -> (folderUri, uid)
#   Bridge.LastNotification default-action        == app.open-message((folderUri, uid))
#   state.json (0600) lists it in recent, unreadTotal >= 1
#   gapplication action … open-message (f, uid)   -> Bridge.SelectedMessage == (f, uid)
#   Bridge.OpenMessage on a second message         -> selected too
#
# Run: scripts/test-session tests/integration/open_message.sh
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

fixtures="$I_REPO/tests/fixtures/eml"
s3_parse_ss "$(s3_bridge InjectLocalMessage "$fixtures/new-1.eml")"
folder="$S3_FOLDER" uid="$S3_UID"
[[ "$folder" == folder://local/dxbh-test ]] || i_fail "unexpected folder: $folder"
i_ok "InjectLocalMessage -> $folder $uid"

last="$(s3_bridge LastNotification)"
want="app.open-message(('$folder', '$uid'))"
# Compare with blanks removed: GLib prints "('a', 'b')", the contract writes "('a','b')".
[[ "${last// /}" == *"'default-action':<\"${want// /}\">"* || "${last// /}" == *"'default-action':<'${want// /}'>"* ]] \
  || i_fail "LastNotification default action: $last (want $want)"
i_ok "notification default action == $want"

state="$DXBH_EVOLUTION_MAIL_STATE_DIR/state.json"
state_has_uid() {
  [[ -f "$state" ]] && python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
assert d["schema"] == 1 and d["running"] is True and d["unreadTotal"] >= 1, d
assert any(r["uid"] == sys.argv[2] and r["folderUri"] == sys.argv[3] for r in d["recent"]), d["recent"]
' "$state" "$uid" "$folder" 2>/dev/null
}
s3_wait_for 5 state_has_uid || i_fail "state.json does not list the message (see $state)"
[[ "$(stat -c %a "$state")" == 600 ]] || i_fail "state.json mode is $(stat -c %a "$state"), want 600"
i_ok "state.json lists it, mode 600"

gapplication action "$S3_BUS" open-message "('$folder', '$uid')"
selected_is() { [[ "$(s3_bridge SelectedMessage)" == "('$1', '$2')" ]]; }
s3_wait_for 20 selected_is "$folder" "$uid" || i_fail "SelectedMessage=$(s3_bridge SelectedMessage), want ($folder, $uid)"
i_ok "gapplication action open-message -> reader shows uid $uid"

s3_parse_ss "$(s3_bridge InjectLocalMessage "$fixtures/new-2.eml")"
uid2="$S3_UID"
[[ "$uid2" != "$uid" ]] || i_fail "second message reused uid $uid"
s3_bridge OpenMessage "$folder" "$uid2" >/dev/null
s3_wait_for 20 selected_is "$folder" "$uid2" || i_fail "Bridge.OpenMessage: SelectedMessage=$(s3_bridge SelectedMessage)"
i_ok "Bridge.OpenMessage -> reader shows uid $uid2"

# bar-show-preview off: no sender/subject in state.json.
gsettings set org.dxbh.EvolutionMail bar-show-preview false
no_recent() { python3 -I -c 'import json,sys; assert json.load(open(sys.argv[1]))["recent"] == []' "$state" 2>/dev/null; }
s3_wait_for 5 no_recent || i_fail "bar-show-preview=false still writes recent[]"
i_ok "bar-show-preview=false -> recent []"
