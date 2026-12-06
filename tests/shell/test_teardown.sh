#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# activate writes every integration file into the inventory; teardown dry
# run lists them; teardown --yes removes them and keeps mail data.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
ctl="$plugin/bin/evolution-mail-ctl"

t_rc "activate without a build exits 3" 3 "$ctl" activate
hash="$(t_fake_prefix "$plugin")"
t_rc "activate succeeds with a completed prefix" 0 "$ctl" activate

opt="$HOME/.local/opt/dxbh-evolution-mail"
units="$XDG_CONFIG_HOME/systemd/user"
apps="$XDG_DATA_HOME/applications"
dbus="$XDG_DATA_HOME/dbus-1/services"
state="$XDG_STATE_HOME/dxbh-evolution-mail"
t_eq "current points at lockhash" "$(readlink "$opt/current")" "$hash"
t_check "wrapper installed" test -x "$HOME/.local/bin/evolution-mail"
t_eq "wrapper runs the prefix binary" "$("$HOME/.local/bin/evolution-mail" --x)" "fake-evolution --x"
for f in "$apps/org.dxbh.EvolutionMail.desktop" "$apps/org.gnome.Evolution.desktop" \
         "$dbus/org.dxbh.EvolutionMail.service" "$dbus/org.gnome.evolution.dataserver.Sources5.service" \
         "$units/dxbh-evolution-mail.service" "$units/dxbh-evolution-mail-reaper.path" \
         "$units/dxbh-evolution-mail-reaper.service" "$units/evolution-source-registry.service" \
         "$units/evolution-source-registry.service.d/dxbh-evolution-mail.conf"; do
  t_check "installed $(basename "$f")" test -f "$f"
done
t_check "no @VAR@ left in rendered files" bash -c "! grep -l '@[A-Z_]*@' '$apps'/*.desktop '$dbus'/*.service '$units'/*.service '$units'/*.path"
t_check "D-Bus file names SystemdService" grep -qx 'SystemdService=dxbh-evolution-mail.service' "$dbus/org.dxbh.EvolutionMail.service"
t_check "desktop file is DBusActivatable, not SystemdService" bash -c \
  "grep -qx 'DBusActivatable=true' '$apps/org.dxbh.EvolutionMail.desktop' && ! grep -q SystemdService '$apps/org.dxbh.EvolutionMail.desktop'"
t_check "desktop Exec per CONTRACT" grep -qx 'Exec=evolution-mail %U' "$apps/org.dxbh.EvolutionMail.desktop"
t_check "unit is Type=dbus with BusName" bash -c "grep -qx 'Type=dbus' '$units/dxbh-evolution-mail.service' && grep -qx 'BusName=org.dxbh.EvolutionMail' '$units/dxbh-evolution-mail.service'"
t_check "unit WantedBy graphical-session" grep -qx 'WantedBy=graphical-session.target' "$units/dxbh-evolution-mail.service"
t_check "unit PassEnvironment display vars" grep -qx 'PassEnvironment=WAYLAND_DISPLAY DISPLAY XDG_RUNTIME_DIR' "$units/dxbh-evolution-mail.service"
t_check "reaper service runs the bundle" grep -qx "ExecStart=$state/reaper/reap" "$units/dxbh-evolution-mail-reaper.service"
t_check "reaper path watches plugins folder" grep -qx "PathChanged=$T_ROOT/plugins" "$units/dxbh-evolution-mail-reaper.path"
t_check "reaper bundle present" test -x "$state/reaper/reap"
t_check "reaper bundle has inventory copy" cmp -s "$state/install.json" "$state/reaper/install.json"
t_check "reaper bundle does not reference the plugin lib" bash -c "! grep -q '$plugin/lib' '$state/reaper/reap'"
t_eq "status reports idle-capable install" "$("$ctl" status --json | jq -r .installed)" true

# Mail data that must survive.
mkdir -p "$XDG_CONFIG_HOME/evolution/sources" "$XDG_DATA_HOME/evolution/mail/local" "$XDG_CACHE_HOME/evolution"
printf 'acct\n' >"$XDG_CONFIG_HOME/evolution/sources/a.source"
printf 'msg\n' >"$XDG_DATA_HOME/evolution/mail/local/1"
printf 'c\n' >"$XDG_CACHE_HOME/evolution/c"
mkdir -p "$DXBH_EVOLUTION_MAIL_STATE_DIR"; printf '{}' >"$DXBH_EVOLUTION_MAIL_STATE_DIR/state.json"
mkdir -p "$HOME/.local/src/dxbh-evolution-mail/x" "$XDG_CACHE_HOME/dxbh-evolution-mail/build"

dry="$("$ctl" teardown 2>&1)"
t_check "dry run lists the wrapper" grep -q "remove.*$HOME/.local/bin/evolution-mail" <<<"$dry"
t_check "dry run removes nothing" test -x "$HOME/.local/bin/evolution-mail"

cp "$state/install.json" "$T_ROOT/install.json.copy"
t_rc "teardown --yes" 0 "$ctl" teardown --yes
while IFS=$'\t' read -r _ p _ _; do
  t_check "gone: ${p#"$T_ROOT"/}" t_gone "$p"
done < <(jq -r '.entries[] | [.type, .path, "", ""] | @tsv' "$T_ROOT/install.json.copy")
for p in "$opt" "$HOME/.local/src/dxbh-evolution-mail" "$XDG_CACHE_HOME/dxbh-evolution-mail" "$state" "$DXBH_EVOLUTION_MAIL_STATE_DIR"; do
  t_check "gone: ${p#"$T_ROOT"/}" t_gone "$p"
done
t_check "kept account source" test -f "$XDG_CONFIG_HOME/evolution/sources/a.source"
t_check "kept local mail" test -f "$XDG_DATA_HOME/evolution/mail/local/1"
t_check "kept evolution cache" test -f "$XDG_CACHE_HOME/evolution/c"
t_check "plugin folder untouched" test -f "$plugin/manifest.json"
t_rc "assert-clean passes after teardown" 0 bash "$T_REPO/tests/shell/dxbh-assert-clean.sh" "$T_ROOT/install.json.copy"

# The user's own files at paths we write are set aside, not overwritten, and
# come back on teardown. Backups live beside the state dir, not inside it.
bk="$XDG_STATE_HOME/dxbh-evolution-mail-backup"
launcher="$apps/org.gnome.Evolution.desktop"
unit="$units/evolution-source-registry.service"
mkdir -p "$apps" "$units"
t_fake_prefix "$plugin" >/dev/null
printf 'mine\n' >"$launcher"
printf 'my unit\n' >"$unit"
t_rc "activate over the user's own files" 0 "$ctl" activate
t_check "user launcher replaced while active" t_not grep -qx mine "$launcher"
t_eq "user launcher set aside" "$(cat "$bk$launcher")" mine
t_eq "user unit set aside" "$(cat "$bk$unit")" "my unit"
# shellcheck disable=SC2016  # jq filter
t_check "backup recorded in inventory" jq -e --arg p "$launcher" \
  'any(.entries[]; .type == "backup" and .path == $p)' "$state/install.json"
t_rc "re-activate over our unchanged files" 0 "$ctl" activate
t_check "no second backup of our own unchanged file" t_gone "$bk$launcher.1"
# An edit to a file of ours is not overwritten by the next activate either.
printf 'my edit\n' >>"$launcher"
t_rc "re-activate over an edited file of ours" 0 "$ctl" activate
t_check "edited file of ours set aside" grep -qx 'my edit' "$bk$launcher.1"
t_check "fresh launcher written" t_not grep -qx 'my edit' "$launcher"
t_eq "first backup untouched" "$(cat "$bk$launcher")" mine
# An edited unit of ours that still runs our build is kept but disabled.
printf '# edited\n' >>"$unit"
t_check "dry run lists the restore" bash -c "'$ctl' teardown 2>&1 | grep -q 'restore.*org.gnome.Evolution.desktop'"
t_rc "teardown --yes with backups" 0 "$ctl" teardown --yes
t_eq "user's original restored at the path" "$(cat "$launcher")" mine
t_eq "set-aside edit of ours restored beside it" "$(tail -n1 "$launcher.orig-before-dxbh-evolution-mail")" "my edit"
t_check "edited unit of ours disabled, not left active" grep -qx '# edited' "$unit.disabled-by-dxbh-evolution-mail"
t_eq "user unit restored" "$(cat "$unit")" "my unit"
t_check "backup dir gone once empty" t_gone "$bk"
t_check "state dir gone after restore" t_gone "$state"
t_check "no restore staging left" bash -c "! ls -A '$apps' '$units' | grep -q dxbh-evolution-mail-restore"
rm -f "$launcher"* "$unit"*

# A set-aside edit of one of our units is restored but not left active: it
# still starts the removed build.
t_fake_prefix "$plugin" >/dev/null
t_rc "activate fresh" 0 "$ctl" activate
printf '# my tweak\n' >>"$unit"
t_rc "re-activate over an edited unit of ours" 0 "$ctl" activate
t_check "edited unit set aside" grep -qx '# my tweak' "$bk$unit"
t_rc "teardown after a set-aside unit edit" 0 "$ctl" teardown --yes
t_check "no active unit running the removed build" t_gone "$unit"
t_check "restored edit kept, disabled" grep -qx '# my tweak' "$unit.disabled-by-dxbh-evolution-mail"
rm -rf "$bk" "$unit"*

# Restoring never overwrites: with both the original and the alternate name
# taken, the user's file stays in the backup dir, and so does any file there
# the inventory does not list (e.g. from an interrupted run).
t_fake_prefix "$plugin" >/dev/null
printf 'mine\n' >"$launcher"
t_rc "activate over the user's launcher again" 0 "$ctl" activate
mkdir -p "$bk/stray" && printf 'x\n' >"$bk/stray/file"
printf 'edited\n' >>"$launcher"
printf 'unrelated\n' >"$launcher.orig-before-dxbh-evolution-mail"
out="$("$ctl" teardown --yes 2>&1)"; rc=$?
t_eq "teardown with no free restore name" "$rc" 0
t_eq "unrelated file at the alternate name untouched" "$(cat "$launcher.orig-before-dxbh-evolution-mail")" unrelated
t_check "edited launcher of ours kept" grep -qx edited "$launcher"
t_eq "user launcher kept in the backup dir" "$(cat "$bk$launcher")" mine
t_check "unlisted backup kept" test -f "$bk/stray/file"
t_check "teardown says where the backups are" grep -q "could not be put back" <<<"$out"
t_check "state dir gone" t_gone "$state"
rm -rf "$bk" "$launcher"*

# A directory appearing at the restore path after the free-name check is not
# linked into: the backup stays unless that exact path received it.
race="$T_ROOT/race"
mkdir -p "$race"
printf 'mine\n' >"$race/bak"
ln -s /nonexistent "$race/linkbak"
rc=0
out="$(RACE_DIR="$race/bak.dest" bash -c 'set -uo pipefail; DX_REPO="$1"; . "$DX_REPO/lib/log.sh"; . "$DX_REPO/lib/teardown.sh"
  cp() { command cp "$@" && mkdir -p -- "$RACE_DIR"; }   # races the check
  _dx_td_place "$2/bak" "$2/bak.dest" && echo placed || echo refused' _ "$plugin" "$race")"
t_eq "restore refused when a directory appears" "$out" refused
t_eq "backup kept after the race" "$(cat "$race/bak")" mine
t_check "nothing linked inside the directory" bash -c "[[ -z \"\$(ls -A '$race/bak.dest')\" ]]"
out="$(bash -c 'set -uo pipefail; DX_REPO="$1"; . "$DX_REPO/lib/log.sh"; . "$DX_REPO/lib/teardown.sh"
  _dx_td_place "$2/linkbak" "$2/link.dest" && echo placed || echo refused' _ "$plugin" "$race")"
t_eq "a symlink backup is placed as itself" "$out" placed
t_eq "restored symlink keeps its target" "$(readlink "$race/link.dest")" /nonexistent
t_check "symlink backup removed once placed" t_gone "$race/linkbak"
rm -rf "$race"

t_done
