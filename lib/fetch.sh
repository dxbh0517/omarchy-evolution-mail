# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Download the pinned tarballs, verify sha256 against lock.json, unpack.
# DXBH_EVOLUTION_MAIL_TARBALL_DIR may point at a local mirror (tests, offline).

dx_tarball_path() {
  local url
  url="$(dx_lock_field "$1" url)"
  printf '%s/%s' "$DX_TARBALLS" "${url##*/}"
}

# dx_fetch_one COMPONENT — download (if needed) and verify. Never keeps a
# tarball whose checksum does not match.
dx_fetch_one() {
  local c="$1" url want file name got
  url="$(dx_lock_field "$c" url)"
  want="$(dx_lock_field "$c" sha256)"
  [[ -n "$url" && -n "$want" ]] || dx_die "$DX_EXIT_ERROR" "lock.json has no url/sha256 for $c"
  name="${url##*/}"
  file="$DX_TARBALLS/$name"
  mkdir -p "$DX_TARBALLS"

  if [[ ! -f "$file" ]]; then
    if [[ -n "${DXBH_EVOLUTION_MAIL_TARBALL_DIR:-}" && -f "$DXBH_EVOLUTION_MAIL_TARBALL_DIR/$name" ]]; then
      cp -f "$DXBH_EVOLUTION_MAIL_TARBALL_DIR/$name" "$file.part"
    else
      dx_have curl || dx_die "$DX_EXIT_DEPS" "curl is required to download $name"
      dx_info "downloading $url"
      curl -fL --retry 3 --proto '=https' -o "$file.part" "$url" \
        || { rm -f "$file.part"; dx_die "$DX_EXIT_ERROR" "download failed: $url"; }
    fi
    mv -f "$file.part" "$file"
  fi

  got="$(dx_sha256 "$file")"
  if [[ "$got" != "$want" ]]; then
    rm -f "$file"
    dx_die "$DX_EXIT_ERROR" "sha256 mismatch for $name: expected $want, got $got (file removed)"
  fi
  printf 'verified %s %s\n' "$name" "$got"
}

# dx_unpack COMPONENT DEST — fresh pristine tree at DEST.
dx_unpack() {
  local c="$1" dest="$2" file tmp top
  file="$(dx_tarball_path "$c")"
  [[ -f "$file" ]] || dx_die "$DX_EXIT_ERROR" "tarball not fetched for $c; run: evolution-mail-ctl fetch"
  tmp="$(mktemp -d "$DX_SRC_DIR/.unpack.XXXXXX")"
  tar -xf "$file" -C "$tmp" --no-same-owner
  top="$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -n1)"
  [[ -n "$top" ]] || { rm -rf "$tmp"; dx_die "$DX_EXIT_ERROR" "empty tarball for $c"; }
  rm -rf "$dest"
  mv "$top" "$dest"
  rm -rf "$tmp"
}

dx_fetch_all() {
  local c
  mkdir -p "$DX_SRC_DIR"
  dx_inv_add dir "$DX_SRC_DIR"
  while IFS= read -r c; do
    dx_fetch_one "$c"
  done < <(dx_lock_components)
}
