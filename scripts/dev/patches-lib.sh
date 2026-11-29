# SPDX-License-Identifier: MIT
#
# Shared helpers for scripts/dev/patches-{import,export,rebase,check}.
# Sourced, not executed. Owned by slice S2 (see docs/PATCHES.md).
#
# Layout:
#   patches/<component>/series         one patch file name per line, '#' comments
#   patches/<component>/NNNN-slug.patch git format-patch output
#
# Pristine trees are built from the sha256-verified release tarballs pinned
# in upstream/lock.json, never from a live git checkout, so a patch that
# applies here applies in the bootstrap (S1) too.

# shellcheck shell=bash

DXP_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DXP_LOCK="$DXP_REPO/upstream/lock.json"
DXP_CACHE="${DXBH_EVOLUTION_MAIL_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/dxbh-evolution-mail}"
DXP_TARBALLS="$DXP_CACHE/src"

# Fixed identity and dates for the pristine commit and re-applied patches,
# so exported patch files are byte-for-byte reproducible (lockhash input).
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-dxbh evolution-mail}"
export GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-noreply@dxbh.invalid}"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"
export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

dxp_die() { echo "error: $*" >&2; exit 1; }
dxp_note() { echo "==> $*" >&2; }

# dxp_lock COMPONENT FIELD -> prints .components[COMPONENT][FIELD]
dxp_lock() {
  python3 -I - "$DXP_LOCK" "$1" "$2" <<'PY'
import json, sys
lock = json.load(open(sys.argv[1]))
comp = lock["components"].get(sys.argv[2])
if comp is None or sys.argv[3] not in comp:
    sys.exit(f"lock.json has no components.{sys.argv[2]}.{sys.argv[3]}")
print(comp[sys.argv[3]])
PY
}

# dxp_components -> component names in build order
dxp_components() {
  python3 -I -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1]))["build_order"]))' "$DXP_LOCK"
}

# dxp_version_of_url URL -> "3.62.2" from ".../name-3.62.2.tar.xz"
dxp_version_of_url() {
  local base="${1##*/}"
  base="${base%.tar.*}"
  echo "${base##*-}"
}

# dxp_fetch URL SHA256 -> prints path of a verified tarball in the cache.
# Uses a cached copy when its checksum matches; downloads otherwise.
dxp_fetch() {
  local url="$1" sha="$2" file
  file="$DXP_TARBALLS/${url##*/}"
  mkdir -p "$DXP_TARBALLS"
  if [[ -f "$file" ]] && echo "$sha  $file" | sha256sum --quiet -c - 2>/dev/null; then
    echo "$file"
    return 0
  fi
  [[ "${DXBH_EVOLUTION_MAIL_OFFLINE:-0}" == 1 ]] && dxp_die "offline and no verified ${url##*/} in $DXP_TARBALLS"
  dxp_note "downloading ${url##*/}"
  curl -fL --retry 3 --proto '=https' -o "$file.part" "$url" || dxp_die "download failed: $url"
  if ! echo "$sha  $file.part" | sha256sum --quiet -c - 2>/dev/null; then
    rm -f "$file.part"
    dxp_die "sha256 mismatch for ${url##*/} (expected $sha)"
  fi
  mv "$file.part" "$file"
  echo "$file"
}

# dxp_pristine TARBALL VERSION DEST -> unpacks into DEST as a git repo with
# one commit tagged upstream/VERSION. DEST must not exist.
dxp_pristine() {
  local tarball="$1" version="$2" dest="$3"
  [[ -e "$dest" ]] && dxp_die "$dest already exists (use --force to replace it)"
  mkdir -p "$dest"
  # Release tarballs hold one top-level "name-version/" directory.
  tar -xf "$tarball" -C "$dest" --strip-components=1
  (
    cd "$dest" || exit 1
    git init -q
    git config core.autocrlf false
    git config core.abbrev 12
    git add -A
    GIT_AUTHOR_DATE="@0 +0000" GIT_COMMITTER_DATE="@0 +0000" \
      git commit -q --no-verify -m "${tarball##*/} (pristine)"
    git tag "upstream/$version"
  )
}

# dxp_series COMPONENT -> prints absolute patch paths in series order
dxp_series() {
  local dir="$DXP_REPO/patches/$1" line
  [[ -f "$dir/series" ]] || dxp_die "missing $dir/series"
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="${line//[[:space:]]/}"
    [[ -z "$line" ]] && continue
    [[ -f "$dir/$line" ]] || dxp_die "series lists missing file patches/$1/$line"
    echo "$dir/$line"
  done < "$dir/series"
}

# dxp_am DIR PATCH... -> git am each patch with reproducible dates
dxp_am() {
  local dir="$1"; shift
  local p
  for p in "$@"; do
    if ! git -C "$dir" -c core.abbrev=12 am -q --keep-cr --committer-date-is-author-date "$p"; then
      git -C "$dir" am --abort >/dev/null 2>&1 || true
      dxp_die "${p##*/} does not apply"
    fi
  done
}

# dxp_default_dev_dir COMPONENT -> working tree used by import/export
dxp_default_dev_dir() {
  echo "$DXP_CACHE/dev/$1-$(dxp_version_of_url "$(dxp_lock "$1" url)")"
}
