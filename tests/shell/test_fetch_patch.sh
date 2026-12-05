#!/usr/bin/env bash
# shellcheck disable=SC2016  # jq filters
# SPDX-License-Identifier: MIT
# fetch: sha256 verification against lock.json; patch/patches-check with a
# fake upstream tarball served from a local mirror.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
ctl="$plugin/bin/evolution-mail-ctl"

# Fake upstream: one component, one file.
mirror="$T_ROOT/mirror"
mkdir -p "$mirror/src/fakecomp-3.62.2"
printf 'line one\nline two\n' >"$mirror/src/fakecomp-3.62.2/hello.txt"
tar -C "$mirror/src" -cJf "$mirror/fakecomp-3.62.2.tar.xz" fakecomp-3.62.2
sha="$(sha256sum "$mirror/fakecomp-3.62.2.tar.xz" | cut -d' ' -f1)"
mklock() {
  jq -n --arg sha "$1" '{version:"3.62.2",
    components:{fakecomp:{url:"https://example.invalid/fakecomp-3.62.2.tar.xz", sha256:$sha}},
    build_order:["fakecomp"]}' >"$T_ROOT/lock.json"
}
export DXBH_EVOLUTION_MAIL_LOCK_FILE="$T_ROOT/lock.json"
export DXBH_EVOLUTION_MAIL_TARBALL_DIR="$mirror"
export DXBH_EVOLUTION_MAIL_PATCHES_DIR="$T_ROOT/patches"
tarball="$HOME/.local/src/dxbh-evolution-mail/tarballs/fakecomp-3.62.2.tar.xz"

mklock 0000000000000000000000000000000000000000000000000000000000000000
t_rc "fetch fails on sha mismatch" 1 "$ctl" fetch
t_check "mismatched tarball is not kept" t_gone "$tarball"
t_check "mismatched download leaves no partial file" t_gone "$tarball.part"

mklock "$sha"
t_rc "fetch succeeds with matching sha" 0 "$ctl" fetch
t_check "tarball stored" test -f "$tarball"
t_check "sources dir inventoried" jq -e --arg p "$HOME/.local/src/dxbh-evolution-mail" \
  'any(.entries[]; .type == "dir" and .path == $p)' "$XDG_STATE_HOME/dxbh-evolution-mail/install.json"

# Tampering after download is caught on the next fetch.
printf 'x' >>"$tarball"
t_rc "tampered tarball rejected" 1 "$ctl" fetch
mklock "$sha"
"$ctl" fetch >/dev/null 2>&1

# Patch series.
mkdir -p "$T_ROOT/patches/fakecomp"
cat >"$T_ROOT/patches/fakecomp/0001-two.patch" <<'P'
--- a/hello.txt
+++ b/hello.txt
@@ -1,2 +1,2 @@
 line one
-line two
+line 2
P
printf '# comment\n0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
t_rc "patches-check ok on good series" 0 "$ctl" patches-check
t_rc "patch applies" 0 "$ctl" patch
tree="$HOME/.local/src/dxbh-evolution-mail/fakecomp-3.62.2"
t_eq "patched content" "$(sed -n 2p "$tree/hello.txt")" "line 2"
t_check "patched marker carries lockhash" test -s "$tree/.dxbh-patched"
t_check "patch is idempotent" bash -c "'$ctl' patch 2>&1 | grep -q 'up to date'"

# A module edit changes the lockhash but not the sources: no re-extract.
mkdir -p "$T_ROOT/module"
echo a >"$T_ROOT/module/x.c"
export DXBH_EVOLUTION_MAIL_MODULES_DIR="$T_ROOT/module"
"$ctl" patch >/dev/null 2>&1
echo b >"$T_ROOT/module/x.c"
t_check "module edit keeps sources up to date" bash -c "'$ctl' patch 2>&1 | grep -q 'up to date'"
# A series edit does re-patch.
printf '# edited\n0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
t_check "series edit re-patches" bash -c "'$ctl' patch 2>&1 | grep -q 'patched fakecomp (1 patches)'"
unset DXBH_EVOLUTION_MAIL_MODULES_DIR

cat >"$T_ROOT/patches/fakecomp/0002-bad.patch" <<'P'
--- a/hello.txt
+++ b/hello.txt
@@ -1,2 +1,2 @@
 line one
-no such line
+nope
P
printf '0001-two.patch\n0002-bad.patch\n' >"$T_ROOT/patches/fakecomp/series"
t_rc "patches-check fails on a bad patch" 1 "$ctl" patches-check
t_rc "patch fails with exit 3" 3 "$ctl" patch

# No tarball and no mirror: skipped, or exit 2 when required.
rm -f "$tarball"
unset DXBH_EVOLUTION_MAIL_TARBALL_DIR
printf '0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
t_rc "patches-check skips without tarballs" 0 "$ctl" patches-check
t_rc "patches-check exit 2 when tarballs required" 2 env DXBH_EVOLUTION_MAIL_REQUIRE_TARBALLS=1 "$ctl" patches-check

# Bounded downloads: an oversized body is cut at the cap and nothing is kept.
mklock "$sha"
t_rc "oversized mirror tarball rejected" 1 \
  env DXBH_EVOLUTION_MAIL_TARBALL_DIR="$mirror" DXBH_EVOLUTION_MAIL_FETCH_MAX_BYTES=64 "$ctl" fetch
t_check "no tarball kept after size cap" t_gone "$tarball"
t_check "no partial file after size cap" t_gone "$tarball.part"

# A server that streams forever (fake curl ignoring --max-filesize): head -c
# stops it at cap+1 bytes and the partial file is removed.
fakebin="$T_ROOT/fakebin"
mkdir -p "$fakebin"
cat >"$fakebin/curl" <<'C'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$FAKE_CURL_ARGS"
exec yes x
C
chmod +x "$fakebin/curl"
export FAKE_CURL_ARGS="$T_ROOT/curl-args"
t_rc "endless body stopped at the cap" 1 \
  env PATH="$fakebin:$PATH" DXBH_EVOLUTION_MAIL_FETCH_MAX_BYTES=4096 "$ctl" fetch
t_check "no tarball kept after endless body" t_gone "$tarball"
t_check "no partial file after endless body" t_gone "$tarball.part"
t_check "curl gets a size limit" grep -qx -- --max-filesize "$FAKE_CURL_ARGS"
t_check "curl gets a deadline" grep -qx -- --max-time "$FAKE_CURL_ARGS"
t_check "curl gets a stall limit" grep -qx -- --speed-time "$FAKE_CURL_ARGS"

# A stalled server: curl reports a timeout (28); the partial file goes away.
cat >"$fakebin/curl" <<'C'
#!/usr/bin/env bash
printf 'partial'
exit 28
C
out="$(PATH="$fakebin:$PATH" "$ctl" fetch 2>&1)"; rc=$?
t_eq "stalled download fails" "$rc" 1
t_check "stall is reported as a timeout" grep -q "timed out or stalled" <<<"$out"
t_check "no partial file after stall" t_gone "$tarball.part"

# A server that never finishes: timeout(1) ends it at the deadline.
cat >"$fakebin/curl" <<'C'
#!/usr/bin/env bash
printf 'partial'
exec sleep 30
C
start=$(date +%s)
out="$(PATH="$fakebin:$PATH" DXBH_EVOLUTION_MAIL_FETCH_DEADLINE=2 "$ctl" fetch 2>&1)"; rc=$?
t_eq "hung download fails" "$rc" 1
t_check "hung download ends near the deadline" test $(( $(date +%s) - start )) -lt 10
t_check "hang is reported as a timeout" grep -q "timed out or stalled" <<<"$out"
t_check "no partial file after hang" t_gone "$tarball.part"

# The deadline is shared by all archives; an exhausted one stops before curl.
t_rc "invalid deadline rejected" 1 \
  env PATH="$fakebin:$PATH" DXBH_EVOLUTION_MAIL_FETCH_DEADLINE=0 "$ctl" fetch
t_check "no partial file after deadline" t_gone "$tarball.part"

# Every extraction re-checks the pinned sha256: a cached tarball altered
# after fetch is refused by patch (and so by build), and removed.
export DXBH_EVOLUTION_MAIL_TARBALL_DIR="$mirror"
mklock "$sha"
"$ctl" fetch >/dev/null 2>&1
printf '0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
"$ctl" patch >/dev/null 2>&1
before="$(cat "$tree/.dxbh-patched")"
printf 'x' >>"$tarball"
printf '# re-patch\n0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
out="$("$ctl" patch 2>&1)"; rc=$?
t_eq "patch refuses an altered cached tarball" "$rc" 1
t_check "patch reports the mismatch" grep -q "sha256 mismatch" <<<"$out"
t_check "altered cached tarball removed" t_gone "$tarball"
t_eq "existing tree left alone" "$(cat "$tree/.dxbh-patched")" "$before"
unset DXBH_EVOLUTION_MAIL_TARBALL_DIR

# Trees marked by a release that did not verify before extracting are not
# trusted: patch re-extracts them and drops their build dir, and build refuses
# any tree without the current verified-extract marker.
export DXBH_EVOLUTION_MAIL_TARBALL_DIR="$mirror"
mklock "$sha"
"$ctl" fetch >/dev/null 2>&1
printf '0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
"$ctl" patch >/dev/null 2>&1
t_eq "marker names the verified-extract format" "$(head -n1 "$tree/.dxbh-patched")" "dxbh-src/2 sha256-verified-extract"
legacy="$(sed -n 2p "$tree/.dxbh-patched")"
build_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dxbh-evolution-mail/build/fakecomp"
src_current() {
  bash -c 'set -euo pipefail; DX_REPO="$1"
    for l in log paths lock inventory fetch patch build; do . "$DX_REPO/lib/$l.sh"; done
    dx_paths_init; dx_src_current fakecomp' _ "$plugin"
}
t_check "fresh tree is current" src_current
printf 'planted\n' >"$tree/hello.txt"
printf '%s\n' "$legacy" >"$tree/.dxbh-patched"
mkdir -p "$build_dir" && : >"$build_dir/stale.o"
t_check "legacy-marked tree is not current" t_not src_current
out="$("$ctl" patch 2>&1)"; rc=$?
t_eq "patch replaces a legacy-marked tree" "$rc" 0
t_check "legacy tree is re-extracted, not reused" t_not grep -q 'up to date' <<<"$out"
t_eq "planted content gone" "$(sed -n 2p "$tree/hello.txt")" "line 2"
t_check "build dir from the legacy tree removed" t_gone "$build_dir"
t_check "re-extracted tree is current" src_current
mkdir -p "$build_dir" && : >"$build_dir/kept.o"
printf '# again\n0001-two.patch\n' >"$T_ROOT/patches/fakecomp/series"
"$ctl" patch >/dev/null 2>&1
t_check "series edit keeps the build dir of a verified tree" test -f "$build_dir/kept.o"
printf '%s\n' "$legacy" >"$tree/.dxbh-patched"
out="$(bash -c 'set -euo pipefail; DX_REPO="$1"
  for l in log paths lock inventory fetch patch build; do . "$DX_REPO/lib/$l.sh"; done
  dx_paths_init; _dx_cmake_component fakecomp "$2" 1 0' _ "$plugin" "$T_ROOT/prefix" 2>&1)"; rc=$?
t_eq "build refuses a legacy-marked tree" "$rc" 3
t_check "build names the reason" grep -q "not from a verified extraction" <<<"$out"
rm -rf "$build_dir"
unset DXBH_EVOLUTION_MAIL_TARBALL_DIR

t_done
