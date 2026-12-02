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

t_done
