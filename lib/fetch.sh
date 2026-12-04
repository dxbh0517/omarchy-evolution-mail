# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Download the pinned tarballs, verify sha256 against lock.json, unpack.
# DXBH_EVOLUTION_MAIL_TARBALL_DIR may point at a local mirror (tests, offline).
#
# Downloads are bounded so a stalled or oversized response cannot hold the
# bootstrap lock forever or fill the disk before the checksum runs:
#   DXBH_EVOLUTION_MAIL_FETCH_MAX_BYTES  bytes written per archive (64 MiB;
#                                        the largest pinned tarball is ~15 MB)
#   DXBH_EVOLUTION_MAIL_FETCH_DEADLINE   seconds for all downloads (1800)
#   DXBH_EVOLUTION_MAIL_FETCH_STALL      abort below 1 KiB/s for this long (60)
# Partial files are removed when a limit is hit, on error and on interrupt.

DX_FETCH_MAX_BYTES="${DXBH_EVOLUTION_MAIL_FETCH_MAX_BYTES:-67108864}"
DX_FETCH_DEADLINE="${DXBH_EVOLUTION_MAIL_FETCH_DEADLINE:-1800}"
DX_FETCH_STALL="${DXBH_EVOLUTION_MAIL_FETCH_STALL:-60}"
DX_FETCH_DEADLINE_AT=""

dx_tarball_path() {
  local url
  url="$(dx_lock_field "$1" url)"
  printf '%s/%s' "$DX_TARBALLS" "${url##*/}"
}

# dx_lock_sha256 COMPONENT — the pinned checksum, or die.
dx_lock_sha256() {
  local want
  want="$(dx_lock_field "$1" sha256)"
  [[ "$want" =~ ^[0-9a-f]{64}$ ]] || dx_die "$DX_EXIT_ERROR" "lock.json has no valid sha256 for $1"
  printf '%s' "$want"
}

# dx_fetch_one COMPONENT — download (if needed) and verify. A download is
# verified while it is still FILE.part and only then renamed into the cache;
# a cached tarball that no longer matches is removed.
dx_fetch_one() {
  local c="$1" url want file name got
  url="$(dx_lock_field "$c" url)"
  [[ -n "$url" ]] || dx_die "$DX_EXIT_ERROR" "lock.json has no url for $c"
  want="$(dx_lock_sha256 "$c")"
  name="${url##*/}"
  file="$DX_TARBALLS/$name"
  mkdir -p "$DX_TARBALLS"

  if [[ -f "$file" ]]; then
    got="$(dx_sha256 "$file")"
    if [[ "$got" != "$want" ]]; then
      rm -f -- "$file"
      dx_die "$DX_EXIT_ERROR" "sha256 mismatch for $name: expected $want, got $got (file removed)"
    fi
  else
    _dx_fetch_to_part "$url" "$name" "$file.part"
    got="$(dx_sha256 "$file.part")"
    if [[ "$got" != "$want" ]]; then
      rm -f -- "$file.part"
      dx_die "$DX_EXIT_ERROR" "sha256 mismatch for $name: expected $want, got $got (download discarded)"
    fi
    mv -f -- "$file.part" "$file"
  fi
  printf 'verified %s %s\n' "$name" "$got"
}

# _dx_fetch_to_part URL NAME PART — write at most DX_FETCH_MAX_BYTES to PART
# before the shared deadline; on any failure PART is gone and we die.
_dx_fetch_to_part() {
  local url="$1" name="$2" part="$3" cap="$DX_FETCH_MAX_BYTES" left size rc=0
  [[ "$cap" =~ ^[1-9][0-9]*$ ]] || dx_die "$DX_EXIT_ERROR" "invalid DXBH_EVOLUTION_MAIL_FETCH_MAX_BYTES: $cap"
  [[ "$DX_FETCH_DEADLINE" =~ ^[1-9][0-9]*$ && "$DX_FETCH_STALL" =~ ^[1-9][0-9]*$ ]] \
    || dx_die "$DX_EXIT_ERROR" "invalid fetch deadline/stall setting"
  [[ -n "$DX_FETCH_DEADLINE_AT" ]] || DX_FETCH_DEADLINE_AT=$(( $(date +%s) + DX_FETCH_DEADLINE ))
  left=$(( DX_FETCH_DEADLINE_AT - $(date +%s) ))
  (( left > 0 )) || dx_die "$DX_EXIT_ERROR" "download deadline (${DX_FETCH_DEADLINE}s) reached before $name"

  rm -f -- "$part"
  # shellcheck disable=SC2064  # expand $part now
  trap "rm -f -- '$part'; exit 130" INT TERM HUP

  if [[ -n "${DXBH_EVOLUTION_MAIL_TARBALL_DIR:-}" && -f "$DXBH_EVOLUTION_MAIL_TARBALL_DIR/$name" ]]; then
    head -c "$(( cap + 1 ))" -- "$DXBH_EVOLUTION_MAIL_TARBALL_DIR/$name" >"$part" || rc=$?
  elif dx_have curl; then
    dx_info "downloading $url"
    # --max-filesize rejects an announced oversize body up front; head -c is
    # the hard stop for bodies without (or lying about) Content-Length.
    # --max-time and --retry-max-time get what is left of the shared deadline;
    # timeout(1) enforces it across retries as well.
    if timeout "$left" curl -fsSL --proto '=https' --proto-redir '=https' \
         --retry 3 --retry-max-time "$left" --connect-timeout 30 --max-time "$left" \
         --speed-limit 1024 --speed-time "$DX_FETCH_STALL" \
         --max-filesize "$cap" "$url" | head -c "$(( cap + 1 ))" >"$part"; then
      rc=0
    else
      local st=("${PIPESTATUS[@]}")
      rc="${st[0]}"; (( rc == 0 )) && rc="${st[1]:-1}"
    fi
  else
    trap - INT TERM HUP
    dx_die "$DX_EXIT_DEPS" "curl is required to download $name"
  fi
  trap - INT TERM HUP

  size="$(stat -c %s -- "$part" 2>/dev/null || echo 0)"
  if (( size > cap )); then
    rm -f -- "$part"
    dx_die "$DX_EXIT_ERROR" "$name is larger than $cap bytes; download aborted (partial file removed)"
  fi
  if (( rc != 0 )); then
    rm -f -- "$part"
    case "$rc" in
      28|124) dx_die "$DX_EXIT_ERROR" "download timed out or stalled: $url (partial file removed)" ;;
      63) dx_die "$DX_EXIT_ERROR" "$name is larger than $cap bytes; download refused (partial file removed)" ;;
      *)  dx_die "$DX_EXIT_ERROR" "download failed (curl $rc): $url (partial file removed)" ;;
    esac
  fi
}

# dx_unpack COMPONENT DEST — fresh pristine tree at DEST. The tarball is
# opened once; the pinned sha256 is checked and tar reads through that same
# descriptor, so the bytes extracted are the bytes verified, whatever
# command (fetch, patch, build, patches-check) got us here.
dx_unpack() {
  local c="$1" dest="$2" file want got fd tmp top
  file="$(dx_tarball_path "$c")"
  want="$(dx_lock_sha256 "$c")"
  [[ -f "$file" ]] || dx_die "$DX_EXIT_ERROR" "tarball not fetched for $c; run: evolution-mail-ctl fetch"
  exec {fd}<"$file"
  got="$(sha256sum </proc/self/fd/"$fd" | cut -d' ' -f1)"
  if [[ "$got" != "$want" ]]; then
    exec {fd}<&-
    rm -f -- "$file"
    dx_die "$DX_EXIT_ERROR" "sha256 mismatch for ${file##*/}: expected $want, got $got (file removed; run: evolution-mail-ctl fetch)"
  fi
  tmp="$(mktemp -d "$DX_SRC_DIR/.unpack.XXXXXX")"
  if ! tar -xf /proc/self/fd/"$fd" -C "$tmp" --no-same-owner; then
    exec {fd}<&-
    rm -rf -- "$tmp"
    dx_die "$DX_EXIT_ERROR" "could not unpack ${file##*/}"
  fi
  exec {fd}<&-
  top="$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -n1)"
  [[ -n "$top" ]] || { rm -rf "$tmp"; dx_die "$DX_EXIT_ERROR" "empty tarball for $c"; }
  # Release tarballs carry no repository metadata; refuse one that does, since
  # the patch step runs git inside this tree.
  if [[ -n "$(find "$tmp" -name .git -print -quit)" ]]; then
    rm -rf -- "$tmp"
    dx_die "$DX_EXIT_ERROR" "tarball for $c contains a .git entry; refusing to unpack"
  fi
  rm -rf "$dest"
  mv "$top" "$dest"
  rm -rf "$tmp"
}

dx_fetch_all() {
  local c
  mkdir -p "$DX_SRC_DIR"
  dx_inv_add dir "$DX_SRC_DIR"
  DX_FETCH_DEADLINE_AT=""
  while IFS= read -r c; do
    dx_fetch_one "$c"
  done < <(dx_lock_components)
}
