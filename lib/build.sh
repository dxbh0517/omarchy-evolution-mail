# shellcheck shell=bash
# SPDX-License-Identifier: MIT
#
# Dependencies derived from the pinned flags (PLAN §8.D), display detection
# (§8.O), and the CMake/Ninja build of EDS → Evolution → EWS → module into
# ~/.local/opt/dxbh-evolution-mail/<lockhash>/.

# KIND NAME ARCH-PACKAGE COMPONENT WHEN
#   KIND: bin (on PATH) | pc (pkg-config module) | header (/usr/include/NAME)
#   COMPONENT: base | evolution-data-server | evolution | evolution-ews | tests
#   WHEN: "-" always, or a flag that must be present in that component's
#         pinned flag string for the dependency to count.
DX_DEPS_TABLE='
bin   cmake                  cmake                  base  -
bin   ninja                  ninja                  base  -
bin   cc                     gcc                    base  -
bin   gperf                  gperf                  base  -
bin   pkg-config             pkgconf                base  -
bin   msgfmt                 gettext                base  -
bin   glib-compile-schemas   glib2                  base  -
bin   glib-mkenums           glib2-devel            base  -
bin   gdbus-codegen          glib2-devel            base  -
bin   glib-genmarshal        glib2-devel            base  -
bin   git                    git                    base  -
bin   jq                     jq                     base  -
bin   curl                   curl                   base  -
bin   xz                     xz                     base  -
pc    libical-glib           libical                evolution-data-server  -
pc    libsoup-3.0            libsoup3               evolution-data-server  -
pc    json-glib-1.0          json-glib              evolution-data-server  -
pc    libsecret-1            libsecret              evolution-data-server  -
pc    nss                    nss                    evolution-data-server  -
pc    sqlite3                sqlite                 evolution-data-server  -
pc    libxml-2.0             libxml2                evolution-data-server  -
pc    krb5-gssapi            krb5                   evolution-data-server  -
pc    gtk+-3.0               gtk3                   evolution-data-server  -
pc    libcanberra-gtk3       libcanberra            evolution-data-server  -
header ldap.h                libldap                evolution-data-server  -
pc    webkit2gtk-4.1         webkit2gtk-4.1         evolution-data-server  -DENABLE_OAUTH2_WEBKITGTK=ON
pc    goa-1.0                gnome-online-accounts  evolution-data-server  -DENABLE_GOA=ON
pc    gweather4              libgweather-4          evolution-data-server  -DENABLE_WEATHER=ON
header phonenumbers/phonenumberutil.h libphonenumber evolution-data-server -DWITH_PHONENUMBER=ON
header db.h                  db                     evolution-data-server  -DWITH_LIBDB=ON
pc    gobject-introspection-1.0 gobject-introspection evolution-data-server -DENABLE_INTROSPECTION=ON
bin   valac                  vala                   evolution-data-server  -DENABLE_VALA_BINDINGS=ON
pc    gtk+-3.0               gtk3                   evolution  -
pc    webkit2gtk-4.1         webkit2gtk-4.1         evolution  -
pc    javascriptcoregtk-4.1  webkit2gtk-4.1         evolution  -
pc    gspell-1               gspell                 evolution  -
pc    gnome-autoar-0         gnome-autoar           evolution  -
pc    gnome-desktop-3.0      gnome-desktop          evolution  -
pc    gsettings-desktop-schemas gsettings-desktop-schemas evolution -
pc    shared-mime-info       shared-mime-info       evolution  -
pc    libnotify              libnotify              evolution  -
pc    gcr-3                  gcr                    evolution  -
pc    libcmark               cmark                  evolution  -
pc    libytnef               libytnef               evolution  -
pc    libpst                 libpst                 evolution  -DENABLE_PST_IMPORT=ON
bin   highlight              highlight              evolution  -DENABLE_TEXT_HIGHLIGHT=ON
bin   itstool                itstool                evolution  -DWITH_HELP=ON
pc    gweather4              libgweather-4          evolution  -DENABLE_WEATHER=ON
pc    libmspack              libmspack              evolution-ews  -
pc    libuhttpmock-1.0       uhttpmock              tests  -
bin   shellcheck             shellcheck             tests  -
'

# Flags that decide which conditional rows count. Defaults that upstream
# turns ON are listed so `WHEN` can name them too.
_dx_effective_flags() {
  case "$1" in
    evolution-data-server) printf ' %s ' "$DX_FLAGS_EDS" ;;
    evolution) printf ' %s ' "$DX_FLAGS_EVOLUTION" ;;
    evolution-ews) printf ' %s ' "$DX_FLAGS_EWS" ;;
    *) printf ' ' ;;
  esac
}

_dx_dep_present() {
  case "$1" in
    bin) dx_have "$2" ;;
    pc) dx_have pkg-config && pkg-config --exists "$2" 2>/dev/null ;;
    header) [[ -f "/usr/include/$2" ]] ;;
    *) return 1 ;;
  esac
}

# dx_deps_scan [with_tests] — STATUS KIND NAME PACKAGE COMPONENT, tab separated,
# for every dependency the pinned flags require.
dx_deps_scan() {
  local with_tests="${1:-0}" kind name pkg comp when status
  while read -r kind name pkg comp when; do
    [[ -n "$kind" ]] || continue
    [[ "$comp" == tests && "$with_tests" != 1 ]] && continue
    if [[ "$when" != - ]]; then
      [[ "$(_dx_effective_flags "$comp")" == *" $when "* ]] || continue
    fi
    if _dx_dep_present "$kind" "$name"; then status=present; else status=missing; fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$status" "$kind" "$name" "$pkg" "$comp"
  done <<<"$DX_DEPS_TABLE"
}

# Unique Arch packages that would satisfy the missing rows.
dx_missing_packages() {
  dx_deps_scan "${1:-0}" | awk -F'\t' '$1 == "missing" { print $4 }' | sort -u
}

# Display for UI ctests: wayland | x11 | xvfb | none.
dx_display_mode() {
  local rt="${XDG_RUNTIME_DIR:-}"
  if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    if [[ "$WAYLAND_DISPLAY" == /* && -S "$WAYLAND_DISPLAY" ]] || [[ -n "$rt" && -S "$rt/$WAYLAND_DISPLAY" ]]; then
      printf 'wayland'
      return
    fi
  fi
  if [[ -n "${DISPLAY:-}" ]]; then printf 'x11'; return; fi
  if dx_have xvfb-run; then printf 'xvfb'; return; fi
  printf 'none'
}

# Installed component versions as "component version" lines.
dx_installed_versions() {
  local f="$DX_CURRENT/.dxbh-versions"
  [[ -f "$f" ]] && cat "$f"
  return 0
}

# ---------------------------------------------------------------------------
# Build

# _dx_fresh_flag BDIR PREFIX SRC — prints --fresh when BDIR was configured
# for another install prefix or from another source folder. CMake caches
# pkg-config results (EDS include and library dirs, Evolution's libdir) on
# first configure; reusing that cache for a new lockhash links the new prefix
# against the old one, e.g. a module RUNPATH that loads the previous build's
# libevolution-mail.so. A cache from another source folder (the plugin was
# moved or renamed) refuses to configure at all.
_dx_fresh_flag() {
  local cache="$1/CMakeCache.txt" old src
  [[ -f "$cache" ]] || return 0
  old="$(sed -n 's/^CMAKE_INSTALL_PREFIX:PATH=//p' "$cache")"
  src="$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$cache")"
  if [[ "$old" != "$2" || ( -n "$3" && "$src" != "$3" ) ]]; then
    printf '%s\n' --fresh
  fi
}

_dx_cmake_component() {
  local c="$1" prefix="$2" jobs="$3" with_tests="$4" src bdir
  local -a flags
  src="$(dx_src_tree "$c")"
  # Only a tree from a verified extraction, patched for this lock and series.
  dx_src_current "$c" \
    || dx_die "$DX_EXIT_BUILD" "sources for $c missing, stale or not from a verified extraction; run: evolution-mail-ctl fetch && evolution-mail-ctl patch"
  bdir="$DX_BUILD_DIR/$c"
  read -r -a flags <<<"$(dx_flags_for "$c")"
  flags+=(
    -G Ninja
    -DCMAKE_BUILD_TYPE=RelWithDebInfo
    "-DCMAKE_INSTALL_PREFIX=$prefix"
    -DLIB_SUFFIX=
    # Include both lib/ and the EDS private dir; without lib/, libexec
    # binaries fail at runtime with "libebackend-1.2.so.11: not found".
    "-DCMAKE_INSTALL_RPATH=$prefix/lib:$prefix/lib/evolution-data-server:$prefix/lib/evolution"
    -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=ON
    "-DSYSCONF_INSTALL_DIR=$prefix/etc"
  )
  if [[ "$c" == evolution-data-server ]]; then
    flags+=(
      "-DWITH_SYSTEMDUSERUNITDIR=$prefix/lib/systemd/user"
      "-DWITH_DBUS_SERVICE_DIR=$prefix/share/dbus-1/services"
    )
    if [[ "$with_tests" == 1 ]]; then flags+=(-DENABLE_TESTS=ON); else flags+=(-DENABLE_TESTS=OFF); fi
  fi
  dx_info "configure $c"
  # shellcheck disable=SC2046 # empty or one word
  cmake $(_dx_fresh_flag "$bdir" "$prefix" "$src") -S "$src" -B "$bdir" "${flags[@]}" || return 1
  dx_info "build $c"
  ninja -C "$bdir" -j "$jobs" || return 1
  ninja -C "$bdir" install || return 1
  printf '%s %s\n' "$c" "$(dx_lock_version)" >>"$prefix/.dxbh-versions"
}

_dx_build_module() {
  local prefix="$1" jobs="$2" bdir="$DX_BUILD_DIR/dxbh-omarchy"
  [[ -f "$DX_MODULES_DIR/CMakeLists.txt" ]] || { dx_warn "module sources absent; skipping dxbh-omarchy"; return 0; }
  dx_info "build dxbh-omarchy module"
  # shellcheck disable=SC2046 # empty or one word
  cmake $(_dx_fresh_flag "$bdir" "$prefix" "$DX_MODULES_DIR") -S "$DX_MODULES_DIR" -B "$bdir" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    "-DCMAKE_INSTALL_PREFIX=$prefix" "-DCMAKE_INSTALL_RPATH=$prefix/lib" || return 1
  ninja -C "$bdir" -j "$jobs" && ninja -C "$bdir" install
}

# _dx_prefix_prepare PREFIX — a prefix that only ever received installs from
# verified trees. One without provenance is discarded, not built over: ninja
# install would leave files the unverified build added (e.g. an extra module
# Evolution loads from lib/evolution/modules) in place.
_dx_prefix_prepare() {
  local prefix="$1"
  dx_prefix_verified "$prefix" && return 0
  if [[ -e "$prefix" || -L "$prefix" ]]; then
    dx_warn "discarding $prefix: it was built before sources were verified"
    rm -rf -- "$prefix"
  fi
  mkdir -p "$prefix"
  printf '%s\n' "$DX_SRC_MARKER_FORMAT" >"$prefix/.dxbh-provenance"
}

# dx_build COMPONENT|all JOBS WITH_TESTS — exit 2 on missing deps, 3 on failure.
dx_build() {
  local only="$1" jobs="$2" with_tests="$3" hash prefix c missing
  missing="$(dx_missing_packages "$with_tests" | tr '\n' ' ')"
  [[ -z "${missing// /}" ]] || dx_die "$DX_EXIT_DEPS" "missing packages: $missing(run: evolution-mail-ctl deps)"

  hash="$(dx_lockhash)"
  prefix="$(dx_prefix_for "$hash")"
  _dx_prefix_prepare "$prefix"
  mkdir -p "$DX_BUILD_DIR"
  dx_inv_add dir "$DX_OPT_ROOT"
  dx_inv_add dir "$DX_CACHE_DIR"
  export PKG_CONFIG_PATH="$prefix/lib/pkgconfig:$prefix/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export CMAKE_PREFIX_PATH="$prefix"
  export PATH="$prefix/bin:$PATH"
  # So cmake try_compile link checks (e.g. HAVE_I_CAL_RECURRENCE_GET_BY) can
  # resolve prefix libs like libcamel when -Wl,--no-undefined is on.
  export LD_LIBRARY_PATH="$prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

  if [[ "$only" == all ]]; then
    rm -f "$prefix/.dxbh-complete" "$prefix/.dxbh-versions"
    while IFS= read -r c; do
      _dx_cmake_component "$c" "$prefix" "$jobs" "$with_tests" || dx_die "$DX_EXIT_BUILD" "build failed: $c"
    done < <(dx_lock_components)
    _dx_build_module "$prefix" "$jobs" || dx_die "$DX_EXIT_BUILD" "build failed: dxbh-omarchy"
  elif [[ "$only" == dxbh-omarchy ]]; then
    _dx_build_module "$prefix" "$jobs" || dx_die "$DX_EXIT_BUILD" "build failed: dxbh-omarchy"
  else
    grep -qx -- "$only" < <(dx_lock_components) || dx_die "$DX_EXIT_ERROR" "unknown component: $only"
    _dx_cmake_component "$only" "$prefix" "$jobs" "$with_tests" || dx_die "$DX_EXIT_BUILD" "build failed: $only"
    return 0
  fi

  install -Dm0644 "$DX_DATA_DIR/vfolders/seed.xml" "$prefix/share/$DX_NAME/vfolders/seed.xml"
  if [[ -d "$prefix/share/glib-2.0/schemas" ]]; then
    glib-compile-schemas "$prefix/share/glib-2.0/schemas" || dx_die "$DX_EXIT_BUILD" "glib-compile-schemas failed"
  fi
  printf '%s\n' "$hash" >"$prefix/.dxbh-complete"
  dx_info "built $prefix"
}

# Run upstream ctests. Returns 7 when UI tests had to be skipped (§8.O).
dx_ctest() {
  local mode c rc=0 skipped=0
  local -a extra=()
  dx_have ctest || return 0
  mode="$(dx_display_mode)"
  if [[ "$mode" == none ]]; then
    extra=(-E '(webkit|jsc|web-view|html|editor|ui)')
    skipped=1
    dx_warn "no display: skipping WebKit/JSC UI ctests (skipped-no-display)"
  fi
  for c in evolution-data-server evolution dxbh-omarchy; do
    [[ -d "$DX_BUILD_DIR/$c" ]] || continue
    if [[ "$mode" == xvfb ]]; then
      xvfb-run -a ctest --test-dir "$DX_BUILD_DIR/$c" --output-on-failure "${extra[@]}" || rc=1
    else
      ctest --test-dir "$DX_BUILD_DIR/$c" --output-on-failure "${extra[@]}" || rc=1
    fi
  done
  ((rc == 0)) || return "$DX_EXIT_BUILD"
  ((skipped == 0)) || return "$DX_EXIT_NO_DISPLAY"
  return 0
}
