#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Theme switch (PLAN §4, DESIGN B1/B5): both writers reach the running app.
#   evolution-mail-ctl prefs set theme nightfall  -> Bridge.ActiveTheme == nightfall
#   gsettings set … theme graphite                -> graphite
#   theme auto + omarchy-color-scheme prefer-dark -> nightfall, default -> daylight
#   PropertiesChanged is emitted for ActiveTheme
#
# Run: scripts/test-session tests/integration/theme_switch.sh
# Skips (exit 0, "SKIP") until the patched stack and module are in the prefix.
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
  find "$I_PREFIX/lib" -name 'module-dxbh-omarchy.so' -print -quit | grep -q . \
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
    if gdbus introspect --session --dest "$S3_BUS" --object-path "$S3_PATH" 2>/dev/null | grep -q "$S3_IFACE"; then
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
s3_link_prefix
s3_start_app

theme_is() { [[ "$(s3_prop ActiveTheme)" == "$1" ]]; }

s3_wait_for 5 theme_is daylight || i_fail "default theme: ActiveTheme=$(s3_prop ActiveTheme), want daylight"
i_ok "default (auto, color-scheme default) -> daylight"

signals="$HOME/theme-signals.log"
gdbus monitor --session --dest "$S3_BUS" --object-path "$S3_PATH" >"$signals" 2>&1 &
mon=$!
sleep 0.5

"$I_REPO/bin/evolution-mail-ctl" prefs set theme nightfall
s3_wait_for 5 theme_is nightfall || i_fail "ctl prefs set theme nightfall: ActiveTheme=$(s3_prop ActiveTheme)"
i_ok "evolution-mail-ctl prefs set theme nightfall -> nightfall"

gsettings set org.dxbh.EvolutionMail theme graphite
s3_wait_for 5 theme_is graphite || i_fail "gsettings set theme graphite: ActiveTheme=$(s3_prop ActiveTheme)"
i_ok "gsettings set theme graphite -> graphite"

gsettings set org.dxbh.EvolutionMail theme sandstone
s3_wait_for 5 theme_is sandstone || i_fail "sandstone: ActiveTheme=$(s3_prop ActiveTheme)"
i_ok "sandstone"

gsettings set org.dxbh.EvolutionMail theme auto
gsettings set org.dxbh.EvolutionMail omarchy-color-scheme prefer-dark
s3_wait_for 5 theme_is nightfall || i_fail "auto + prefer-dark: ActiveTheme=$(s3_prop ActiveTheme)"
i_ok "auto + prefer-dark -> nightfall"
gsettings set org.dxbh.EvolutionMail omarchy-color-scheme default
s3_wait_for 5 theme_is daylight || i_fail "auto + default: ActiveTheme=$(s3_prop ActiveTheme)"
i_ok "auto + default -> daylight"

# Accent and density changes must not disturb the theme or crash the app.
gsettings set org.dxbh.EvolutionMail accent-source custom
gsettings set org.dxbh.EvolutionMail accent-custom '#f5f5f5'
gsettings set org.dxbh.EvolutionMail density compact
sleep 0.5
kill -0 "$S3_APP_PID" || i_fail "app died after accent/density change (see $HOME/evolution.log)"
theme_is daylight || i_fail "accent change moved the theme"
i_ok "accent + density changes applied live"

kill "$mon" 2>/dev/null || true
wait "$mon" 2>/dev/null || true
grep -q "ActiveTheme" "$signals" || i_fail "no PropertiesChanged for ActiveTheme (see $signals)"
i_ok "PropertiesChanged(ActiveTheme) emitted"
