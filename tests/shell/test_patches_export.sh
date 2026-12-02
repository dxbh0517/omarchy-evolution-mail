#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# patches-export: the size budget counts lines in upstream files only (files
# in the pristine tree); files our patches add cannot conflict, so are exempt.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
cp -a "$T_REPO/scripts" "$plugin/"   # dev tools are not part of the plugin copy
export_sh="$plugin/scripts/dev/patches-export"

dev="$T_ROOT/dev"
mkdir -p "$dev"
git -C "$dev" init -q
git -C "$dev" config user.name test; git -C "$dev" config user.email test@invalid
seq 1 600 >"$dev/upstream.c"
git -C "$dev" add -A && git -C "$dev" commit -qm upstream
git -C "$dev" tag upstream/3.62.2

# A big new file plus a small upstream edit: within budget.
seq 1 500 >"$dev/new-module.c"
sed -i '1s/.*/one/' "$dev/upstream.c"
git -C "$dev" add -A && git -C "$dev" commit -qm "add new module"
t_rc "new files do not count toward the budget" 0 "$export_sh" --dir "$dev"

# Rewriting a file an earlier patch of ours created: still exempt.
seq 1 500 | sed 's/$/ v2/' >"$dev/new-module.c"
git -C "$dev" add -A && git -C "$dev" commit -qm "rework new module"
t_rc "edits to our own files do not count" 0 "$export_sh" --dir "$dev"

# 450 changed lines in an upstream file: over budget.
sed -i '1,450s/$/ changed/' "$dev/upstream.c"
git -C "$dev" add -A && git -C "$dev" commit -qm "rewrite upstream"
t_rc "upstream edits over the budget fail" 1 "$export_sh" --dir "$dev"
t_check "the failing patch is named" bash -c "'$export_sh' --dir '$dev' 2>&1 | grep -q 'budget: 0003-'"

t_done
