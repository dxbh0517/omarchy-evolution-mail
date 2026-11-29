#!/usr/bin/env bash
# shellcheck disable=SC2015  # subshell result decides ok/fail
# SPDX-License-Identifier: MIT
# lock.json access and the content-addressed lockhash (PLAN §8.E).
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
ctl="$plugin/bin/evolution-mail-ctl"
export DXBH_EVOLUTION_MAIL_DEV=1

h1="$("$ctl" dev lockhash)"
h2="$("$ctl" dev lockhash)"
t_check "lockhash is a sha256" grep -qE '^[0-9a-f]{64}$' <<<"$h1"
t_eq "lockhash is deterministic" "$h2" "$h1"

mkdir -p "$plugin/patches/evolution"
printf '0001-x.patch\n' >"$plugin/patches/evolution/series"
printf 'diff\n' >"$plugin/patches/evolution/0001-x.patch"
h3="$("$ctl" dev lockhash)"
t_check "adding a patch changes lockhash" test "$h3" != "$h1"

printf 'diff2\n' >"$plugin/patches/evolution/0001-x.patch"
h4="$("$ctl" dev lockhash)"
t_check "editing a patch byte changes lockhash" test "$h4" != "$h3"

mkdir -p "$plugin/modules/dxbh-omarchy"
printf 'int x;\n' >"$plugin/modules/dxbh-omarchy/module.c"
h5="$("$ctl" dev lockhash)"
t_check "module sources change lockhash" test "$h5" != "$h4"
mkdir -p "$plugin/modules/dxbh-omarchy/build"
printf 'junk\n' >"$plugin/modules/dxbh-omarchy/build/out.o"
t_eq "module build dir is ignored" "$("$ctl" dev lockhash)" "$h5"

jq '.version = "3.62.3"' "$plugin/upstream/lock.json" >"$T_ROOT/lock.json"
h6="$(DXBH_EVOLUTION_MAIL_LOCK_FILE="$T_ROOT/lock.json" "$ctl" dev lockhash)"
t_check "lock.json change moves lockhash" test "$h6" != "$h5"

# Flags are part of the hash.
(
  DX_REPO="$plugin"
  . "$plugin/lib/log.sh"; . "$plugin/lib/paths.sh"; . "$plugin/lib/lock.sh"
  dx_paths_init
  a="$(dx_lockhash)"
  DX_FLAGS_EVOLUTION="$DX_FLAGS_EVOLUTION -DENABLE_WEATHER=ON"
  b="$(dx_lockhash)"
  [[ "$a" != "$b" ]]
) && t_ok "pinned flags change lockhash" || t_fail "pinned flags change lockhash"

# Components and versions from the real lock.
(
  DX_REPO="$plugin"
  . "$plugin/lib/log.sh"; . "$plugin/lib/paths.sh"; . "$plugin/lib/lock.sh"
  dx_paths_init
  [[ "$(dx_lock_components | tr '\n' ' ')" == "evolution-data-server evolution evolution-ews " ]] \
    && [[ "$(dx_lock_version)" == 3.62.2 ]] \
    && [[ "$(dx_lock_field evolution sha256)" =~ ^[0-9a-f]{64}$ ]]
) && t_ok "lock components, version and sha" || t_fail "lock components, version and sha"

t_done
