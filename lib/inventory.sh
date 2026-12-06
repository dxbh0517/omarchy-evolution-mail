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
# A path we write that holds anything but our own unedited file (the user's
# own launcher or unit override, or our file edited since) is moved to
# $DX_BACKUP_DIR first and put back by teardown, so nothing of the user's is
# overwritten or lost. A path can have several backups (FILE, FILE.1, ...).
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
    mv -fT -- "$tmp" "$DX_INVENTORY"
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
    .entries = ([.entries[] | select(
        if $t == "backup" then (.type != "backup" or .target != $g)
        else (.path != $p or .type == "backup") end)] +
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

# _dx_inv_preserve DEST — before we write DEST, set aside whatever is there
# unless it is our own file, unchanged since we wrote it. The backup entry is
# recorded before the move, so an interrupted run never leaves a backup that
# teardown does not know about (restore skips an entry whose backup is absent).
_dx_inv_preserve() {
  local dest="$1" bak n=0 sha
  [[ -e "$dest" || -L "$dest" ]] || return 0
  if [[ -f "$dest" && ! -L "$dest" && -s "$DX_INVENTORY" ]]; then
    sha="$(dx_sha256 "$dest")"
    if jq -e --arg p "$dest" --arg s "$sha" \
         'any(.entries[]; .path == $p and .type == "file" and .sha256 == $s)' "$DX_INVENTORY" >/dev/null; then
      return 0
    fi
  fi
  [[ -d "$dest" && ! -L "$dest" ]] && dx_die "$DX_EXIT_ERROR" "$dest is a directory; not replacing it"
  bak="$DX_BACKUP_DIR$dest"
  while [[ -e "$bak" || -L "$bak" ]]; do
    n=$((n + 1))
    bak="$DX_BACKUP_DIR$dest.$n"
  done
  mkdir -p "$(dirname "$bak")"
  dx_inv_add backup "$dest" "$bak"
  mv -T -- "$dest" "$bak"
  dx_warn "your existing $dest was moved to $bak; it is put back when the plugin is removed"
}

# Install SRC to DEST with MODE and record it as a file entry.
dx_inv_install_file() {
  local src="$1" dest="$2" mode="${3:-0644}"
  _dx_inv_preserve "$dest"
  mkdir -p "$(dirname "$dest")"
  install -T -m "$mode" "$src" "$dest"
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
  mv -fT -- "$tmp" "$dest" || { rm -f -- "$tmp"; dx_die "$DX_EXIT_ERROR" "could not write $dest"; }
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
