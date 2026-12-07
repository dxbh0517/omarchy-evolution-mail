#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# My Day with a local calendar (PLAN §8.I): an event seeded into the local
# "Personal" calendar for later today is served by our EDS for today's range
# (the query the My Day column runs), and the running app opened that
# calendar for the My Day column (patch 0010, key to-do-bar-my-day).
#   seed $XDG_DATA_HOME/evolution/calendar/system/calendar.ics
#   CalendarFactory.OpenCalendar(system-calendar) + GetObjectList(today) lists it
#   the app (My Day) activates our calendar factory on its own
#   screenshot for the S7 visual check when grim is available
#
# Run: scripts/test-session tests/integration/myday_local_cal.sh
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

# Today, one to two hours from now, in UTC; skip close to midnight.
now=$(date -u +%s)
start=$((now + 3600)) end=$((now + 7200))
[[ "$(date -u -d "@$end" +%F)" == "$(date -u +%F)" ]] || i_skip "too close to midnight UTC for a same-day event"
day="$(date -u +%Y%m%d)"
uid="dxbh-myday-$$@example.invalid"
summary="dxbh My Day check $$"

cal_dir="${XDG_DATA_HOME:-$HOME/.local/share}/evolution/calendar/system"
mkdir -p "$cal_dir"
cat >"$cal_dir/calendar.ics" <<ICS
BEGIN:VCALENDAR
CALSCALE:GREGORIAN
PRODID:-//dxbh//evolution-mail tests//EN
VERSION:2.0
BEGIN:VEVENT
UID:$uid
DTSTAMP:$(date -u +%Y%m%dT%H%M%SZ)
DTSTART:$(date -u -d "@$start" +%Y%m%dT%H%M%SZ)
DTEND:$(date -u -d "@$end" +%Y%m%dT%H%M%SZ)
SUMMARY:$summary
END:VEVENT
END:VCALENDAR
ICS
i_ok "seeded \"$summary\" for today"

gsettings set org.gnome.evolution.mail to-do-bar-my-day true 2>/dev/null || true
gsettings set org.gnome.evolution.mail show-to-do-bar true 2>/dev/null || true

trap s3_stop_app EXIT
s3_start_app
gapplication action "$S3_BUS" create-from-remote "'mail'"

names() {
  gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.ListNames
}
cal_factory_active() { grep -Eq "'org\.gnome\.evolution\.dataserver\.Calendar[0-9]+'" < <(names); }
s3_wait_for 20 cal_factory_active || i_fail "the mail window (My Day) never opened a calendar"
i_ok "My Day opened our calendar factory"

factory="$(names | grep -Eo "org\.gnome\.evolution\.dataserver\.Calendar[0-9]+" | head -1)"
reply="$(gdbus call --session --dest "$factory" --object-path /org/gnome/evolution/dataserver/CalendarFactory \
  --method org.gnome.evolution.dataserver.CalendarFactory.OpenCalendar system-calendar)"
path="$(sed -E "s/^\('([^']*)', '([^']*)'\)$/\1/" <<<"$reply")"
bus="$(sed -E "s/^\('([^']*)', '([^']*)'\)$/\2/" <<<"$reply")"
[[ -n "$path" && "$path" != "$reply" ]] || i_fail "OpenCalendar: $reply"
gdbus call --session --dest "$bus" --object-path "$path" --method org.gnome.evolution.dataserver.Calendar.Open >/dev/null
query="(occur-in-time-range? (make-time \"${day}T000000Z\") (make-time \"${day}T235959Z\"))"
objects="$(gdbus call --session --dest "$bus" --object-path "$path" \
  --method org.gnome.evolution.dataserver.Calendar.GetObjectList "$query")"
grep -q "$uid" <<<"$objects" || i_fail "today's range does not list the seeded event: $objects"
i_ok "today's range lists the seeded event"

if command -v grim >/dev/null && command -v hyprctl >/dev/null && command -v jq >/dev/null; then
  out="${DXBH_EVOLUTION_MAIL_ARTIFACTS:-$HOME}/myday-$(date +%Y%m%d-%H%M%S).png"
  geom="$(hyprctl clients -j | jq -r --argjson pid "$S3_APP_PID" \
    'first(.[] | select(.pid == $pid)) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' 2>/dev/null || true)"
  if [[ -n "$geom" && "$geom" != null* ]]; then
    sleep 2
    grim -g "$geom" "$out" && echo "note My Day screenshot for S7: $out"
  fi
else
  echo "note no screenshot (grim/hyprctl/jq missing); S7 checks the column by hand"
fi
