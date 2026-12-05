# shellcheck shell=bash disable=SC2034
# (constants here are consumed by the other libs and the ctl)
# SPDX-License-Identifier: MIT
#
# upstream/lock.json access, pinned build flags and the content hash that
# names the prefix (PLAN §8.E).

# Pinned CMake flags (docs/CONTRACT.md "Build flags"). These strings are part
# of lockhash: changing one moves the prefix.
DX_FLAGS_EDS="-DENABLE_GOA=OFF -DENABLE_GOOGLE=ON -DENABLE_OAUTH2_WEBKITGTK=ON -DENABLE_OAUTH2_WEBKITGTK4=OFF -DENABLE_WEATHER=OFF -DWITH_PHONENUMBER=OFF -DWITH_LIBDB=OFF -DENABLE_INTROSPECTION=OFF -DENABLE_VALA_BINDINGS=OFF"
DX_FLAGS_EVOLUTION="-DENABLE_WEATHER=OFF -DENABLE_PST_IMPORT=OFF -DENABLE_TEXT_HIGHLIGHT=OFF -DWITH_HELP=OFF -DOVERRIDE_APPLICATION_ID=org.dxbh.EvolutionMail"
DX_FLAGS_EWS=""

dx_lock_check() {
  [[ -r "$DX_LOCK_FILE" ]] || dx_die "$DX_EXIT_ERROR" "lock file missing: $DX_LOCK_FILE"
  dx_have jq || dx_die "$DX_EXIT_DEPS" "jq is required"
  jq -e '.version and .components and .build_order' "$DX_LOCK_FILE" >/dev/null \
    || dx_die "$DX_EXIT_ERROR" "malformed lock file: $DX_LOCK_FILE"
}

dx_lock_version() { jq -r '.version' "$DX_LOCK_FILE"; }

dx_lock_components() { jq -r '.build_order[]' "$DX_LOCK_FILE"; }

# dx_lock_field COMPONENT FIELD
dx_lock_field() {
  jq -r --arg c "$1" --arg f "$2" '.components[$c][$f] // empty' "$DX_LOCK_FILE"
}

dx_flags_for() {
  case "$1" in
    evolution-data-server) printf '%s' "$DX_FLAGS_EDS" ;;
    evolution) printf '%s' "$DX_FLAGS_EVOLUTION" ;;
    evolution-ews) printf '%s' "$DX_FLAGS_EWS" ;;
    *) printf '' ;;
  esac
}

# Feed one tree (patches or module sources) into the hash stream: each file
# as "\0<label>/<relpath>\0<bytes>", sorted bytewise for stability.
_dx_hash_tree() {
  local label="$1" dir="$2" f
  [[ -d "$dir" ]] || return 0
  while IFS= read -r -d '' f; do
    printf '\0%s/%s\0' "$label" "${f#./}"
    cat "$dir/${f#./}"
  done < <(cd "$dir" && LC_ALL=C find . -type f ! -path './build/*' ! -path './_build/*' \
             ! -name '*~' -print0 | LC_ALL=C sort -z)
}

# SHA-256 over lock.json, patches/**, modules/dxbh-omarchy/** and the flags.
dx_lockhash() {
  {
    printf 'lock\0'
    cat "$DX_LOCK_FILE"
    _dx_hash_tree patches "$DX_PATCHES_DIR"
    _dx_hash_tree module "$DX_MODULES_DIR"
    printf '\0flags\0%s\0%s\0%s\0' "$DX_FLAGS_EDS" "$DX_FLAGS_EVOLUTION" "$DX_FLAGS_EWS"
  } | sha256sum | cut -d' ' -f1
}

# SHA-256 over lock.json and one component's patch series: what its source
# tree depends on. Module edits do not change it, so they never force a
# re-extract of the Evolution sources.
dx_src_hash() {
  {
    printf 'lock\0'
    cat "$DX_LOCK_FILE"
    _dx_hash_tree "patches/$1" "$DX_PATCHES_DIR/$1"
  } | sha256sum | cut -d' ' -f1
}

# Marker written into a source tree (.dxbh-patched) after a verified
# extraction and a clean series apply. The first line names the format; trees
# from releases that did not verify the tarball before every extraction carry
# a bare hash and never match, so they are re-extracted, not reused.
DX_SRC_MARKER_FORMAT="dxbh-src/2 sha256-verified-extract"

# dx_src_marker COMPONENT — the exact marker contents a current tree carries.
dx_src_marker() {
  printf '%s\n%s\n' "$DX_SRC_MARKER_FORMAT" "$(dx_src_hash "$1")"
}

# A prefix carries .dxbh-provenance (the marker format) from the moment it is
# created by a build that only installs from current-marker trees. A prefix
# without it was built, at least in part, by a release that did not verify
# before extracting: it is never activated or rolled back to, status offers a
# rebuild, and the next build discards it rather than installing over it.
dx_prefix_verified() {
  local f="$1/.dxbh-provenance"
  [[ -f "$f" && ! -L "$f" ]] && [[ "$(<"$f")" == "$DX_SRC_MARKER_FORMAT" ]]
}

dx_prefix_for() { printf '%s/%s' "$DX_OPT_ROOT" "$1"; }

# Lockhash of the prefix `current` points at, or empty.
dx_installed_lockhash() {
  local t
  t="$(readlink "$DX_CURRENT" 2>/dev/null)" || return 0
  basename "$t"
}
