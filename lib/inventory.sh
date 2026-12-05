# shellcheck shell=bash disable=SC2016
# (jq filters are single-quoted on purpose)
# SPDX-License-Identifier: MIT
#
# install.json: every path we write outside the plugin folder, with the
# sha256 of each file at write time. Teardown deletes a file only while its
# checksum still matches (the user's edits are kept).
#
# Shape:
#   { "schema": 1, "pluginDir": "...", "lockhash": "...", "previousLockhash": "...",
#     "updatedAt": "...",
#     "entries": [ {"type":"file","path":"...","sha256":"..."},
#                  {"type":"link","path":"...","target":"..."},
#                  {"type":"dir","path":"..."},
#                  {"type":"backup","path":"...","target":"<where the user's
#                   own file was set aside>"} ] }
#
# A path we write that already held a file we did not write (the user's own
# launcher or unit override) is moved to $DX_STATE_DIR/backup first and put
# back by teardown, so nothing of the user's is overwritten or lost.
#
# Needs DX_INVENTORY. Used by both the ctl and the reaper bundle.

_dx_inv_write() {
  # _dx_inv_write JQ_FILTER [jq args...] — rewrite install.json atomically.
  local filter="$1"
  shift
  local tmp
  mkdir -p "$(dirname "$DX_INVENTORY")"
  tmp="$(mktemp "$DX_INVENTORY.XXXXXX")"
  if jq "$@" "$filter" "$DX_INVENTORY" >"$tmp"; then
    chmod 0600 "$tmp"
    mv -f "$tmp" "$DX_INVENTORY"
  else
    rm -f "$tmp"
    return 1
  fi
}

dx_inv_init() {
  if [[ ! -s "$DX_INVENTORY" ]]; then
    mkdir -p "$(dirname "$DX_INVENTORY")"
    printf '{"schema":1,"entries":[]}\n' >"$DX_INVENTORY"
    chmod 0600 "$DX_INVENTORY"
  fi
}

# dx_inv_add TYPE PATH [TARGET] — record (or refresh) one entry.
dx_inv_add() {
  local type="$1" path="$2" target="${3:-}" sha=""
  dx_inv_init
  case "$type" in
    file) sha="$(dx_sha256 "$path")" ;;
    link) [[ -n "$target" ]] || target="$(readlink "$path")" ;;
    backup) [[ -n "$target" ]] || dx_die "$DX_EXIT_ERROR" "inventory: backup needs a target" ;;
    dir) ;;
    *) dx_die "$DX_EXIT_ERROR" "inventory: bad entry type $type" ;;
  esac
  _dx_inv_write '
    .entries = ([.entries[] | select(.path != $p or ((.type == "backup") != ($t == "backup")))] +
      [ {type: $t, path: $p}
        + (if $t == "file" then {sha256: $s} else {} end)
        + (if $t == "link" or $t == "backup" then {target: $g} else {} end) ])
    | .updatedAt = $now' \
    --arg t "$type" --arg p "$path" --arg s "$sha" --arg g "$target" --arg now "$(dx_now)"
}

dx_inv_remove() {
  [[ -s "$DX_INVENTORY" ]] || return 0
  _dx_inv_write '.entries = [.entries[] | select(.path != $p)]' --arg p "$1"
}

# dx_inv_set KEY VALUE — top-level string field.
dx_inv_set() {
  dx_inv_init
  _dx_inv_write '.[$k] = $v' --arg k "$1" --arg v "$2"
}

dx_inv_get() {
  [[ -s "$DX_INVENTORY" ]] || return 0
  jq -r --arg k "$1" '.[$k] // empty' "$DX_INVENTORY"
}

# Print entries as TYPE<US>PATH<US>SHA256<US>TARGET (US = \x1f), newest last.
# Not tabs: `read` with a whitespace IFS merges an empty SHA256 column, which
# would shift a link's or backup's target into the SHA256 field.
dx_inv_entries() {
  local file="${1:-$DX_INVENTORY}"
  [[ -s "$file" ]] || return 0
  jq -r '.entries[] | [.type, .path, (.sha256 // ""), (.target // "")] | join("\u001f")' "$file"
}

# _dx_inv_preserve DEST — set aside a file at DEST that is not ours (no
# inventory entry for it) and record where, before we write DEST.
_dx_inv_preserve() {
  local dest="$1" bak
  [[ -e "$dest" || -L "$dest" ]] || return 0
  if [[ -s "$DX_INVENTORY" ]] \
     && jq -e --arg p "$dest" 'any(.entries[]; .path == $p and .type == "file")' "$DX_INVENTORY" >/dev/null; then
    return 0
  fi
  [[ -d "$dest" && ! -L "$dest" ]] && dx_die "$DX_EXIT_CONFLICT" "$dest is a directory; not replacing it"
  bak="$DX_STATE_DIR/backup$dest"
  [[ -e "$bak" || -L "$bak" ]] && dx_die "$DX_EXIT_CONFLICT" "a backup of $dest already exists at $bak; not replacing $dest"
  mkdir -p "$(dirname "$bak")"
  mv -- "$dest" "$bak"
  dx_inv_add backup "$dest" "$bak"
  dx_warn "your existing $dest was moved to $bak; it is put back when the plugin is removed"
}

# Install SRC to DEST with MODE and record it as a file entry.
dx_inv_install_file() {
  local src="$1" dest="$2" mode="${3:-0644}"
  _dx_inv_preserve "$dest"
  mkdir -p "$(dirname "$dest")"
  install -m "$mode" "$src" "$dest"
  dx_inv_add file "$dest"
}

# Write stdin to DEST with MODE (atomically) and record it.
dx_inv_write_file() {
  local dest="$1" mode="${2:-0644}" tmp
  _dx_inv_preserve "$dest"
  mkdir -p "$(dirname "$dest")"
  tmp="$(mktemp "$dest.XXXXXX")"
  cat >"$tmp"
  chmod "$mode" "$tmp"
  mv -f "$tmp" "$dest"
  dx_inv_add file "$dest"
}

# Point LINK at TARGET (atomically) and record it.
dx_inv_link() {
  local target="$1" link="$2"
  mkdir -p "$(dirname "$link")"
  ln -sfn "$target" "$link.tmp.$$"
  mv -Tf "$link.tmp.$$" "$link"
  dx_inv_add link "$link" "$target"
}
