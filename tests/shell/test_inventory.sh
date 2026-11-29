#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# install.json bookkeeping and the checksum rule: teardown deletes a file
# only while it still matches; protected paths are never deleted.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
DX_REPO="$T_REPO"
. "$T_REPO/lib/log.sh"; . "$T_REPO/lib/paths.sh"; . "$T_REPO/lib/inventory.sh"; . "$T_REPO/lib/teardown.sh"
dx_paths_init

a="$XDG_DATA_HOME/applications/a.desktop"
b="$XDG_DATA_HOME/applications/b.desktop"
printf 'A\n' | dx_inv_write_file "$a" 0644
printf 'B\n' | dx_inv_write_file "$b" 0644
t_check "install.json is mode 0600" test "$(stat -c %a "$DX_INVENTORY")" = 600
t_eq "two file entries" "$(jq '[.entries[] | select(.type=="file")] | length' "$DX_INVENTORY")" 2
t_eq "sha recorded" "$(jq -r --arg p "$a" '.entries[] | select(.path==$p) | .sha256' "$DX_INVENTORY")" "$(sha256sum "$a" | cut -d' ' -f1)"
printf 'A\n' | dx_inv_write_file "$a" 0644
t_eq "re-adding a path does not duplicate it" "$(jq '.entries | length' "$DX_INVENTORY")" 2

dx_inv_link target "$HOME/.local/opt/dxbh-evolution-mail/current"
t_eq "link target recorded" "$(jq -r '.entries[] | select(.type=="link") | .target' "$DX_INVENTORY")" target
dx_inv_set lockhash abc
t_eq "top-level field" "$(dx_inv_get lockhash)" abc

# The user edits b after install.
printf 'B edited by user\n' >"$b"

# Hostile entries: protected data, outside HOME, path tricks.
mkdir -p "$XDG_CONFIG_HOME/evolution/mail" "$HOME/.local/share/evolution/mail"
printf 'mail\n' >"$XDG_CONFIG_HOME/evolution/mail/x"
printf 'mail\n' >"$HOME/.local/share/evolution/mail/y"
outside="$T_ROOT/outside.txt"; printf 'o\n' >"$outside"
dx_inv_add file "$XDG_CONFIG_HOME/evolution/mail/x"
dx_inv_add dir "$HOME/.local/share/evolution"
dx_inv_add file "$outside"
dx_inv_add dir "$HOME/.local/share/dxbh-evolution-mail/../evolution"
mkdir -p "$HOME/.local/share/not-ours" "$HOME/.local/share/empty-not-ours"
printf 'x\n' >"$HOME/.local/share/not-ours/f"
dx_inv_add dir "$HOME/.local/share/not-ours"
dx_inv_add dir "$HOME/.local/share/empty-not-ours"

out="$(dx_teardown apply 2>&1)"
t_check "unmodified file removed" t_gone "$a"
t_check "modified file kept" test -f "$b"
t_check "kept is reported" grep -q "kept.*$b" <<<"$out"
t_check "protected evolution config kept" test -f "$XDG_CONFIG_HOME/evolution/mail/x"
t_check "protected evolution data kept" test -f "$HOME/.local/share/evolution/mail/y"
t_check "file outside HOME kept" test -f "$outside"
t_check "non-empty dir without our name kept" test -f "$HOME/.local/share/not-ours/f"
t_check "empty dir without our name removed" t_gone "$HOME/.local/share/empty-not-ours"
t_check "dotdot path refused" grep -q 'refused.*/\.\./evolution' <<<"$out"
t_check "state dir removed last" t_gone "$DX_STATE_DIR"

t_check "allowed: namespaced dir" dx_td_dir_allowed "$HOME/.cache/dxbh-evolution-mail"
t_check "HOME itself refused" t_not dx_td_allowed "$HOME"
t_check "plain HOME subpath allowed for files" dx_td_allowed "$HOME/.local/bin/evolution-mail"
t_check "parent of protected tree refused" t_not dx_td_allowed "$XDG_CONFIG_HOME"

t_done
