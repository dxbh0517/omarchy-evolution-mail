# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Teardown: stop our units, remove every inventoried path (files only while
# their checksum still matches), our namespaced dirs, our dconf path, and the
# state dir (with the reaper bundle) last. Mail data, the keyring and
# /org/gnome/evolution are never touched.
#
# Shared by `evolution-mail-ctl teardown` and the reaper bundle, so it only
# uses variables from dx_paths_env and functions from log.sh/inventory.sh.

# True when PATH is something teardown may delete.
dx_td_allowed() {
  local p="$1" nt root inside=0
  [[ "$p" == /* ]] || return 1
  for root in "${DX_ALLOWED_ROOTS[@]}"; do
    [[ "$p" == "$root"/* ]] && inside=1
  done
  ((inside)) || return 1
  case "$p/" in */../*|*/./*|*//*) return 1 ;; esac
  for nt in "${DX_NEVER_TOUCH[@]}"; do
    # Inside a protected tree, or a parent of one.
    [[ "$p" == "$nt" || "$p" == "$nt"/* || "$nt" == "$p"/* ]] && return 1
  done
  return 0
}

# Directories are only removed when one path component carries our name.
dx_td_dir_allowed() {
  dx_td_allowed "$1" || return 1
  [[ "$1" == *"/dxbh-evolution-mail"* ]]
}

_dx_td_say() { printf '%-8s %s\n' "$1" "$2"; }

_dx_td_rm() {
  # _dx_td_rm MODE KIND PATH
  local mode="$1" kind="$2" p="$3"
  if [[ "$mode" == apply ]]; then
    if [[ "$kind" == dir ]]; then rm -rf -- "$p"; else rm -f -- "$p"; fi
    _dx_td_say removed "$p"
  else
    _dx_td_say remove "$p"
  fi
}

_dx_td_units() {
  local mode="$1" u
  local ours=(dxbh-evolution-mail.service dxbh-evolution-mail-reaper.path)
  if [[ "$mode" != apply ]]; then
    for u in "${ours[@]}" "${DX_EDS_UNITS[@]}"; do _dx_td_say stop "$u"; done
    return 0
  fi
  dx_no_systemd && return 0
  systemctl --user disable --now "${ours[@]}" >/dev/null 2>&1 || true
  # EDS daemons may be running from our prefix; stop them before it goes.
  systemctl --user stop "${DX_EDS_UNITS[@]}" >/dev/null 2>&1 || true
}

_dx_td_reload() {
  dx_no_systemd || systemctl --user daemon-reload >/dev/null 2>&1 || true
  if [[ "${DXBH_EVOLUTION_MAIL_NO_SYSTEMD:-0}" != 1 ]] && dx_have gdbus; then
    gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
      --method org.freedesktop.DBus.ReloadConfig >/dev/null 2>&1 || true
  fi
}

# _dx_td_place SRC DEST — move SRC to DEST only while DEST is free, never
# replacing anything there. A copy staged in DEST's folder is hard-linked into
# place: link(2) fails on an existing name, so a file that appears at DEST
# meanwhile is not overwritten either. `ln -T` takes DEST as the exact name,
# never as a folder to link into (a directory appearing at DEST makes it
# fail), and SRC is removed only once DEST itself is that same file.
_dx_td_place() {
  local src="$1" dest="$2" dir stage
  [[ -e "$dest" || -L "$dest" ]] && return 1
  dir="$(dirname -- "$dest")"
  mkdir -p -- "$dir" 2>/dev/null || return 1
  stage="$(mktemp -d -- "$dir/.dxbh-evolution-mail-restore.XXXXXX" 2>/dev/null)" || return 1
  # stat without -L: compares the names themselves (also for a symlink).
  if cp -a -- "$src" "$stage/f" 2>/dev/null && ln -PT -- "$stage/f" "$dest" 2>/dev/null \
     && [[ "$(stat -c %d:%i -- "$stage/f")" == "$(stat -c %d:%i -- "$dest" 2>/dev/null)" ]]; then
    rm -rf -- "$stage"
    rm -f -- "$src"
    return 0
  fi
  rm -rf -- "$stage"
  return 1
}

# _dx_td_disable_stale MODE PATH — a kept (edited) unit or D-Bus file that
# still starts a binary from our prefix would break the packaged Evolution
# data server once the prefix is gone; rename it out of the way, no-clobber.
_dx_td_disable_stale() {
  local mode="$1" path="$2" off="$2.disabled-by-dxbh-evolution-mail"
  case "$path" in "$DX_UNIT_DIR"/*|"$DX_DBUS_DIR"/*) ;; *) return 0 ;; esac
  grep -qF -- "$DX_OPT_ROOT" "$path" 2>/dev/null || return 0
  if [[ "$mode" != apply ]]; then
    _dx_td_say disable "$path (it runs the removed build)"
  elif _dx_td_place "$path" "$off"; then
    _dx_td_say disabled "$path -> $off (it ran the removed build)"
  else
    dx_warn "$path still runs the removed build; rename or delete it"
  fi
}

# _dx_td_backup_ok PATH BACKUP — BACKUP is one of ours for PATH: PATH,
# PATH.N under the backup dir (or the state dir's backup/ of 52eaeb2).
_dx_td_backup_ok() {
  local path="$1" bak="$2" root rest
  case "$bak/" in */../*|*/./*) return 1 ;; esac
  for root in "$DX_BACKUP_DIR" "$DX_STATE_DIR/backup"; do
    [[ "$bak" == "$root$path" ]] && return 0
    rest="${bak#"$root$path".}"
    [[ "$bak" == "$root$path".* && "$rest" =~ ^[0-9]+$ ]] && return 0
  done
  return 1
}

# _dx_td_restore MODE PATH BACKUP — put the user's file back: at PATH, else
# beside it when PATH is taken. When both names are taken the backup stays in
# the backup dir, which dx_teardown then keeps.
_dx_td_restore() {
  local mode="$1" path="$2" bak="$3" alt="$2.orig-before-dxbh-evolution-mail" dest
  if ! _dx_td_backup_ok "$path" "$bak"; then
    _dx_td_say refused "$bak"
    return 0
  fi
  [[ -e "$bak" || -L "$bak" ]] || return 0
  if [[ "$mode" != apply ]]; then
    _dx_td_say restore "$path (or $alt if taken)"
    return 0
  fi
  for dest in "$path" "$alt"; do
    if _dx_td_place "$bak" "$dest"; then
      _dx_td_say restored "$dest"
      # A set-aside edit of one of our units still runs the removed build.
      [[ "$dest" == "$path" ]] && _dx_td_disable_stale "$mode" "$dest"
      return 0
    fi
  done
  _dx_td_say kept "$bak ($path and $alt are taken)"
}

# _dx_td_keep_backups MODE DIR — remove DIR once nothing is left in it; keep
# it (and say so) while it still holds a file of the user's.
_dx_td_keep_backups() {
  local mode="$1" d="$2"
  [[ -d "$d" ]] || return 0
  if [[ "$mode" == apply ]]; then
    find "$d" -depth -mindepth 1 -type d -empty -delete 2>/dev/null
    if [[ -z "$(ls -A -- "$d" 2>/dev/null)" ]]; then
      rmdir -- "$d" && _dx_td_say removed "$d"
      return 0
    fi
    _dx_td_say kept "$d"
    dx_warn "some of your files could not be put back; they are in $d"
  else
    _dx_td_say keep "$d (while it holds files of yours)"
  fi
}

# dx_teardown MODE [INVENTORY] — MODE is dry or apply. Returns 0; prints one
# line per path. Files edited since install are reported as "kept".
dx_teardown() {
  local mode="$1" inv="${2:-$DX_INVENTORY}"
  local type path sha target kept=0
  local -a rows=()

  _dx_td_units "$mode"

  if [[ -s "$inv" ]]; then
    mapfile -t rows < <(dx_inv_entries "$inv")
  fi

  local i
  for ((i = ${#rows[@]} - 1; i >= 0; i--)); do
    IFS=$'\x1f' read -r type path sha target <<<"${rows[i]}"
    if ! dx_td_allowed "$path"; then
      _dx_td_say refused "$path"
      continue
    fi
    case "$type" in
      file)
        if [[ -L "$path" || ! -e "$path" ]]; then
          [[ -L "$path" ]] && _dx_td_say kept "$path (replaced by a link)" && kept=$((kept + 1))
          continue
        fi
        if [[ "$(dx_sha256 "$path")" == "$sha" ]]; then
          _dx_td_rm "$mode" file "$path"
        else
          _dx_td_say kept "$path (modified since install)"
          kept=$((kept + 1))
          _dx_td_disable_stale "$mode" "$path"
        fi
        ;;
      link)
        if [[ -L "$path" ]]; then
          if [[ -z "$target" || "$(readlink "$path")" == "$target" ]]; then
            _dx_td_rm "$mode" link "$path"
          else
            _dx_td_say kept "$path (link retargeted since install)"
            kept=$((kept + 1))
          fi
        fi
        ;;
      backup) ;;  # restored below, once every file of ours is gone
      dir)
        # The state dir holds the backups; it goes last, after they are back.
        [[ "$path" == "$DX_STATE_DIR" ]] && continue
        if [[ -d "$path" ]]; then
          if dx_td_dir_allowed "$path"; then
            _dx_td_rm "$mode" dir "$path"
          elif [[ -z "$(ls -A "$path" 2>/dev/null)" ]] || [[ "$mode" != apply ]]; then
            # Not namespaced (e.g. a unit drop-in dir): only removed once empty.
            if [[ "$mode" == apply ]]; then
              rmdir -- "$path" 2>/dev/null && _dx_td_say removed "$path"
            else
              _dx_td_say rmdir "$path (if empty)"
            fi
          else
            _dx_td_say kept "$path (not empty, not ours)"
          fi
        fi
        ;;
    esac
  done

  # Put back the user's own files that were set aside, oldest first: the
  # user's original gets its own name back, a later set-aside edit of a file
  # of ours goes beside it.
  for ((i = 0; i < ${#rows[@]}; i++)); do
    IFS=$'\x1f' read -r type path sha target <<<"${rows[i]}"
    [[ "$type" == backup ]] || continue
    dx_td_allowed "$path" || continue
    _dx_td_restore "$mode" "$path" "$target"
  done

  # Our namespaced trees, even if a crash kept them out of install.json.
  local d
  for d in "$DX_OPT_ROOT" "$DX_SRC_DIR" "$DX_CACHE_DIR" "$DX_RUNTIME_STATE_DIR"; do
    [[ -e "$d" ]] || continue
    if [[ "$d" == "$DX_RUNTIME_STATE_DIR" ]]; then
      # Runtime dir lives outside HOME; only accept our exact names.
      case "$(basename "$d")" in
        dxbh-evolution-mail|dxbh-evolution-mail-test-*) _dx_td_rm "$mode" dir "$d" ;;
        *) _dx_td_say refused "$d" ;;
      esac
    elif dx_td_dir_allowed "$d"; then
      _dx_td_rm "$mode" dir "$d"
    fi
  done

  if [[ "$mode" == apply ]]; then
    if ! dx_no_dconf; then
      dconf reset -f /org/dxbh/evolution-mail/ >/dev/null 2>&1 || true
      _dx_td_say reset "dconf /org/dxbh/evolution-mail/"
    fi
    _dx_td_reload
  else
    _dx_td_say reset "dconf /org/dxbh/evolution-mail/"
  fi

  # Backups not put back stay; then the state dir (install.json + reaper
  # bundle) goes last, except a backup/ folder of 52eaeb2 still holding files.
  _dx_td_keep_backups "$mode" "$DX_BACKUP_DIR"
  if [[ -d "$DX_STATE_DIR" ]] && dx_td_dir_allowed "$DX_STATE_DIR"; then
    if [[ -n "$(find "$DX_STATE_DIR/backup" -mindepth 1 ! -type d -print -quit 2>/dev/null)" ]]; then
      [[ "$mode" == apply ]] && find "$DX_STATE_DIR" -mindepth 1 -maxdepth 1 ! -name backup -exec rm -rf -- {} +
      _dx_td_keep_backups "$mode" "$DX_STATE_DIR/backup"
    else
      _dx_td_rm "$mode" dir "$DX_STATE_DIR"
    fi
  fi

  if ((kept > 0)); then
    dx_warn "$kept file(s) kept because they changed after install"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Reaper: tear down once the plugin folder is gone (PLAN §8.A).

# The plugin is present while its folder still holds our manifest. A folder
# renamed to .<id>.bak.* (non-git remove) no longer counts.
dx_reap_plugin_present() {
  # The folder holding the plugins is missing as a whole (an unmounted
  # drive, early in login): not a removal.
  [[ -d "$DX_PLUGINS_PARENT" ]] || return 0
  [[ -f "$DX_PLUGIN_DIR/manifest.json" ]] \
    && grep -q '"io.github.dxbh0517.evolution-mail"' "$DX_PLUGIN_DIR/manifest.json"
}

# dx_reap [BUNDLE_INVENTORY] — debounce, re-check, then teardown.
dx_reap() {
  local bundle_inv="${1:-}" debounce="${DXBH_EVOLUTION_MAIL_REAP_DEBOUNCE:-3}" inv
  if dx_reap_plugin_present; then
    printf 'reap: plugin present at %s; nothing to do\n' "$DX_PLUGIN_DIR"
    return 0
  fi
  # `omarchy plugin update` never removes the folder, but a fast remove+add
  # might; wait and look again before deleting anything.
  sleep "$debounce"
  if dx_reap_plugin_present; then
    printf 'reap: plugin came back at %s; nothing to do\n' "$DX_PLUGIN_DIR"
    return 0
  fi
  # Never alongside a running bootstrap/build/activate: wait for its lock, so
  # it cannot reinstall files after we removed them.
  if dx_have flock && [[ -d "$DX_CACHE_DIR" ]]; then
    exec 9>"$DX_CACHE_DIR/.ctl.lock"
    flock -w "${DXBH_EVOLUTION_MAIL_REAP_LOCK_WAIT:-7200}" 9 || {
      printf 'reap: evolution-mail-ctl is still running; nothing removed (runs again on the next launch or plugin change)\n'
      return 1
    }
    if dx_reap_plugin_present; then
      printf 'reap: plugin came back at %s; nothing to do\n' "$DX_PLUGIN_DIR"
      return 0
    fi
  fi
  inv="$DX_INVENTORY"
  [[ -s "$inv" ]] || inv="$bundle_inv"
  printf 'reap: plugin folder %s is gone; tearing down\n' "$DX_PLUGIN_DIR"
  dx_teardown apply "$inv"
}
