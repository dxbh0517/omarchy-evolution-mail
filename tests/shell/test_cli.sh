#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# CLI surface: help, unknown commands, dev gating, guards before install,
# rollback between two prefixes.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
ctl="$plugin/bin/evolution-mail-ctl"

t_rc "help exits 0" 0 "$ctl" --help
t_rc "no command exits 1" 1 "$ctl"
t_rc "unknown command exits 1" 1 "$ctl" frobnicate
for c in status doctor bootstrap deps fetch patch build activate open open-message compose check-mail prefs rollback teardown reap patches-check dev; do
  t_check "help lists $c" bash -c "'$ctl' --help | grep -qw -- '$c'"
done
t_rc "dev needs DXBH_EVOLUTION_MAIL_DEV=1" 1 "$ctl" dev lockhash
t_rc "dev works when enabled" 0 env DXBH_EVOLUTION_MAIL_DEV=1 "$ctl" dev lockhash
t_rc "dev simulate-new-mail not yet available" 1 env DXBH_EVOLUTION_MAIL_DEV=1 "$ctl" dev simulate-new-mail x.eml
t_rc "open before install exits 2" 2 "$ctl" open
t_rc "compose before install exits 2" 2 "$ctl" compose
t_rc "open-message needs both args" 1 "$ctl" open-message --uid 1
t_rc "prefs before install exits 2" 2 "$ctl" prefs list
t_rc "status works before install" 0 "$ctl" status --json
t_eq "status state is setup" "$("$ctl" status --json | jq -r .state)" setup
t_rc "teardown dry run on empty home" 0 "$ctl" teardown
t_rc "rollback with nothing to roll back" 1 "$ctl" rollback
t_rc "build fails cleanly without sources (2 deps or 3 build)" \
  "$("$ctl" doctor --json 2>/dev/null | jq -r 'if (.deps.missing|length) > 0 then 2 else 3 end')" "$ctl" build

# Prefs key validation, with a compiled schema stub.
hash="$(t_fake_prefix "$plugin")"
"$ctl" activate >/dev/null 2>&1
schemas="$HOME/.local/opt/dxbh-evolution-mail/$hash/share/glib-2.0/schemas"
cat >"$schemas/org.dxbh.EvolutionMail.gschema.xml" <<'X'
<schemalist>
  <schema id="org.dxbh.EvolutionMail" path="/org/dxbh/evolution-mail/">
    <key name="theme" type="s"><default>'auto'</default></key>
  </schema>
</schemalist>
X
if command -v glib-compile-schemas >/dev/null && command -v gsettings >/dev/null; then
  glib-compile-schemas "$schemas"
  export GSETTINGS_BACKEND=keyfile
  t_rc "prefs rejects unknown key" 1 "$ctl" prefs get bogus
  t_eq "prefs get default" "$("$ctl" prefs get theme 2>/dev/null)" "'auto'"
  "$ctl" prefs set theme nightfall >/dev/null 2>&1
  t_eq "prefs set round-trips" "$("$ctl" prefs get theme 2>/dev/null)" "'nightfall'"
else
  t_ok "prefs round-trip skipped (glib tools missing)"
fi

# Rollback: build a second prefix by changing the lock, activate it, roll back.
jq '.version = "3.62.2" | .note = "second"' "$plugin/upstream/lock.json" >"$T_ROOT/lock2.json"
export DXBH_EVOLUTION_MAIL_LOCK_FILE="$T_ROOT/lock2.json"
hash2="$(t_fake_prefix "$plugin")"
"$ctl" activate >/dev/null 2>&1
t_eq "second prefix active" "$(readlink "$HOME/.local/opt/dxbh-evolution-mail/current")" "$hash2"
t_check "status reports rebuild available vs original lock" bash -c \
  "DXBH_EVOLUTION_MAIL_LOCK_FILE='$plugin/upstream/lock.json' '$ctl' status --json | jq -e '.rebuildAvailable == true' >/dev/null"
t_rc "rollback succeeds" 0 "$ctl" rollback
t_eq "rolled back to first prefix" "$(readlink "$HOME/.local/opt/dxbh-evolution-mail/current")" "$hash"
t_check "rollback refreshed reaper inventory" cmp -s "$XDG_STATE_HOME/dxbh-evolution-mail/install.json" "$XDG_STATE_HOME/dxbh-evolution-mail/reaper/install.json"

# Prefixes built before sources were verified (no .dxbh-provenance) are never
# activated or rolled back to, status offers a rebuild, and the next build
# discards them instead of installing over them.
opt="$HOME/.local/opt/dxbh-evolution-mail"
rm -f "$opt/$hash2/.dxbh-provenance"
out="$("$ctl" activate 2>&1)"; rc=$?
t_eq "activate refuses an unverified prefix" "$rc" 3
t_check "activate names the reason" grep -q "built before sources were verified" <<<"$out"
t_rc "rollback skips an unverified prefix" 1 "$ctl" rollback
t_eq "current unchanged" "$(readlink "$opt/current")" "$hash"
unset DXBH_EVOLUTION_MAIL_LOCK_FILE
t_check "verified current needs no rebuild" bash -c "'$ctl' status --json | jq -e '.installed and (.rebuildAvailable | not)' >/dev/null"
rm -f "$opt/$hash/.dxbh-provenance"
t_check "unverified current offers a rebuild" bash -c "'$ctl' status --json | jq -e '.installed and .rebuildAvailable' >/dev/null"
: >"$opt/$hash2/lib/planted.so"
bash -c 'set -euo pipefail; DX_REPO="$1"
  for l in log paths lock inventory fetch patch build; do . "$DX_REPO/lib/$l.sh"; done
  dx_paths_init; _dx_prefix_prepare "$2"' _ "$plugin" "$opt/$hash2" 2>/dev/null
t_check "build discards an unverified prefix" t_gone "$opt/$hash2/lib/planted.so"
t_check "fresh prefix carries provenance" grep -qx 'dxbh-src/2 sha256-verified-extract' "$opt/$hash2/.dxbh-provenance"

# Activating prunes builds other than the active and previous ones.
export DXBH_EVOLUTION_MAIL_LOCK_FILE="$T_ROOT/lock2.json"
t_fake_prefix "$plugin" >/dev/null
mkdir -p "$opt/$(printf 'a%.0s' {1..64})" "$opt/not-a-lockhash"
"$ctl" activate >/dev/null 2>&1
t_check "old build pruned" t_gone "$opt/$(printf 'a%.0s' {1..64})"
t_check "previous build kept" test -d "$opt/$hash"
t_check "active build kept" test -d "$opt/$hash2"
t_check "other folders left alone" test -d "$opt/not-a-lockhash"
# A build a running process still maps is not pruned.
old="$opt/$(printf 'b%.0s' {1..64})"
mkdir -p "$old/lib" && cp "$(command -v sleep)" "$old/lib/sleeper"
"$old/lib/sleeper" 30 & sleeper=$!
sleep 0.3
"$ctl" activate >/dev/null 2>&1
t_check "build in use is kept" test -d "$old"
kill "$sleeper" 2>/dev/null; wait "$sleeper" 2>/dev/null
"$ctl" activate >/dev/null 2>&1
t_check "build pruned once unused" t_gone "$old"
unset DXBH_EVOLUTION_MAIL_LOCK_FILE

t_done
