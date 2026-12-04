# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Apply patches/<component>/series with `git apply --index` in a scratch git
# repo made from the pristine tarball (PLAN §6 "Patch layout").

# dx_series COMPONENT — patch file paths in series order.
dx_series() {
  local series="$DX_PATCHES_DIR/$1/series" line
  [[ -f "$series" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="${line//[[:space:]]/}"
    [[ -n "$line" ]] || continue
    printf '%s\n' "$DX_PATCHES_DIR/$1/$line"
  done <"$series"
}

# Hooks and fsmonitor are off: git only ever records and applies patches in
# the unpacked sources, it never runs anything from them.
_dx_git() {
  git -c user.name=dxbh-evolution-mail -c user.email=dxbh-evolution-mail@invalid \
      -c commit.gpgsign=false -c init.defaultBranch=main \
      -c core.hooksPath=/dev/null -c core.fsmonitor=false "$@"
}

# dx_apply_series DIR COMPONENT [check] — returns 1 at the first patch that
# does not apply, naming it on stderr.
dx_apply_series() {
  local dir="$1" c="$2" mode="${3:-apply}" p
  if [[ ! -d "$dir/.git" ]]; then
    _dx_git -C "$dir" init -q
    _dx_git -C "$dir" add -A
    _dx_git -C "$dir" commit -q -m "pristine $c" --allow-empty
  fi
  while IFS= read -r p; do
    [[ -f "$p" ]] || { dx_log "missing patch listed in series: $p"; return 1; }
    if ! _dx_git -C "$dir" apply --check --index "$p" 2>/dev/null; then
      dx_log "does not apply: $c/$(basename "$p")"
      _dx_git -C "$dir" apply --check --index "$p" >&2 || true
      return 1
    fi
    _dx_git -C "$dir" apply --index "$p"
    [[ "$mode" == check ]] && printf 'ok %s/%s\n' "$c" "$(basename "$p")"
  done < <(dx_series "$c")
  return 0
}

dx_src_tree() { printf '%s/%s-%s' "$DX_SRC_DIR" "$1" "$(dx_lock_version)"; }

# Unpack each component fresh and apply its series. Skips a tree already
# patched for the same lock and series (dx_src_hash). Unchanged files keep
# the tarball's mtimes, so an incremental build recompiles only what the
# changed patches touch.
dx_patch_all() {
  local c dir hash
  mkdir -p "$DX_SRC_DIR"
  while IFS= read -r c; do
    dir="$(dx_src_tree "$c")"
    hash="$(dx_src_hash "$c")"
    if [[ -f "$dir/.dxbh-patched" && "$(<"$dir/.dxbh-patched")" == "$hash" ]]; then
      printf 'patched %s (up to date)\n' "$c"
      continue
    fi
    dx_unpack "$c" "$dir"
    dx_apply_series "$dir" "$c" || dx_die "$DX_EXIT_BUILD" "patch series for $c does not apply"
    printf '%s\n' "$hash" >"$dir/.dxbh-patched"
    printf 'patched %s (%d patches)\n' "$c" "$(dx_series "$c" | wc -l)"
  done < <(dx_lock_components)
}

# Check every non-empty series against a pristine, sha-verified tarball.
# Returns 0 ok, 1 a patch fails, 2 tarballs missing (with
# DXBH_EVOLUTION_MAIL_REQUIRE_TARBALLS=1; otherwise those are skipped).
dx_patches_check() {
  local c tmp rc=0 missing=0 n
  while IFS= read -r c; do
    n="$(dx_series "$c" | wc -l)"
    if ((n == 0)); then
      printf 'skip %s (empty series)\n' "$c"
      continue
    fi
    if [[ ! -f "$(dx_tarball_path "$c")" ]] && [[ -z "${DXBH_EVOLUTION_MAIL_TARBALL_DIR:-}" ]]; then
      printf 'skip %s (tarball not fetched; run: evolution-mail-ctl fetch)\n' "$c"
      missing=1
      continue
    fi
    ( dx_fetch_one "$c" >/dev/null ) || { rc=1; continue; }
    tmp="$(mktemp -d)"
    (
      DX_SRC_DIR="$tmp"
      dx_unpack "$c" "$tmp/tree"
      dx_apply_series "$tmp/tree" "$c" check
    ) || rc=1
    rm -rf "$tmp"
  done < <(dx_lock_components)
  if ((rc == 0 && missing == 1)) && [[ "${DXBH_EVOLUTION_MAIL_REQUIRE_TARBALLS:-0}" == 1 ]]; then
    return 2
  fi
  return "$rc"
}
