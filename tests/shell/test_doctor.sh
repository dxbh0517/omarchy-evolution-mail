#!/usr/bin/env bash
# shellcheck disable=SC2016  # jq filters
# SPDX-License-Identifier: MIT
# doctor --json shape, deps derived from flags, EDS mask detection and the
# only-with-prompt unmask rule (PLAN §8.B, §8.D).
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
ctl="$plugin/bin/evolution-mail-ctl"

json="$("$ctl" doctor --json 2>/dev/null)"
t_check "doctor --json is valid JSON" jq -e . <<<"$json" >/dev/null
t_check "has deps/masks/versions keys" jq -e 'has("deps") and has("masks") and has("versions") and (.deps|has("missing")) and (.versions|has("evolution") and has("eds") and has("ews") and has("lock"))' <<<"$json"
t_eq "lock version reported" "$(jq -r .versions.lock <<<"$json")" 3.62.2
t_check "libmspack is a checked dep (EWS)" jq -e 'any(.deps.checked[]; .name == "libmspack")' <<<"$json"
t_check "disabled features add no deps (GOA off)" jq -e 'all(.deps.checked[]; .name != "goa-1.0")' <<<"$json"
t_check "webkit2gtk required (OAUTH2_WEBKITGTK=ON)" jq -e 'any(.deps.checked[]; .name == "webkit2gtk-4.1" and .component == "evolution-data-server")' <<<"$json"

# glib2-devel tools (issue #13): checked, and reported missing when absent.
t_check "glib2-devel tools are checked deps" jq -e '([.deps.checked[] | select(.package == "glib2-devel") | .name] | sort) == ["gdbus-codegen", "glib-genmarshal", "glib-mkenums"]' <<<"$json"

# All deps missing: pkg-config and every tool absent from PATH.
mkdir -p "$T_ROOT/bin-empty"
for b in bash jq sha256sum cut sort awk grep sed cat mktemp mv chmod dirname basename readlink find id date tr head wc printf env; do
  p="$(command -v "$b")" && ln -sf "$p" "$T_ROOT/bin-empty/$b"
done
rc=0; out="$(PATH="$T_ROOT/bin-empty" "$ctl" doctor --json 2>/dev/null)" || rc=$?
t_eq "doctor exits 2 when deps are missing" "$rc" 2
t_check "missing list names libical-glib" jq -e '.deps.missing | index("libical-glib")' <<<"$out"
t_check "package list maps to Arch names" jq -e '.deps.packages | index("libical")' <<<"$out"
t_check "glib2-devel tools reported missing" jq -e '["glib-mkenums", "gdbus-codegen", "glib-genmarshal"] - .deps.missing | length == 0' <<<"$out"
t_check "glib2-devel appears once in packages" jq -e '[.deps.packages[] | select(. == "glib2-devel")] | length == 1' <<<"$out"

# Masks: fake runtime and persistent /dev/null links.
rt="$XDG_RUNTIME_DIR/systemd/user"
mkdir -p "$rt" "$XDG_CONFIG_HOME/systemd/user"
ln -s /dev/null "$rt/evolution-source-registry.service"
ln -s /dev/null "$XDG_CONFIG_HOME/systemd/user/evolution-calendar-factory.service"
out="$("$ctl" doctor --json 2>/dev/null)"; rc=$?
t_check "masks listed" jq -e '.masks == ["evolution-source-registry.service","evolution-calendar-factory.service"]' <<<"$out"
t_check "mask kinds" jq -e '[.maskDetails[].kind] == ["masked-runtime","masked"]' <<<"$out"
if jq -e '.deps.missing == []' <<<"$out" >/dev/null; then
  t_eq "doctor exits 5 on masks" "$rc" 5
else
  t_eq "doctor exits 2 (deps win over masks)" "$rc" 2
fi
t_rc "unmask without --yes refuses with 5" 5 "$ctl" doctor --unmask-eds
t_check "refusal left masks in place" test -L "$rt/evolution-source-registry.service"
"$ctl" doctor --unmask-eds --yes >/dev/null 2>&1
t_check "unmask --yes removed runtime mask" t_gone "$rt/evolution-source-registry.service"
t_check "unmask --yes removed persistent mask" t_gone "$XDG_CONFIG_HOME/systemd/user/evolution-calendar-factory.service"
# A real unit file (not a mask) is never removed.
printf '[Unit]\n' >"$rt/evolution-addressbook-factory.service"
"$ctl" doctor --unmask-eds --yes >/dev/null 2>&1
t_check "non-mask unit file kept" test -f "$rt/evolution-addressbook-factory.service"

# Skew: installed versions disagree with the lock.
hash="$(t_fake_prefix "$plugin")"
ln -sfn "$hash" "$HOME/.local/opt/dxbh-evolution-mail/current"
printf 'evolution-data-server 3.62.1\nevolution 3.62.2\nevolution-ews 3.62.2\n' >"$HOME/.local/opt/dxbh-evolution-mail/$hash/.dxbh-versions"
out="$("$ctl" doctor --json 2>/dev/null)"; rc=$?
t_check "skew flagged" jq -e '.skew == true and .versions.eds == "3.62.1"' <<<"$out"
if jq -e '.deps.missing == []' <<<"$out" >/dev/null; then t_eq "doctor exits 4 on skew" "$rc" 4; else t_ok "skew exit masked by missing deps on this host"; fi
t_check "installed lockhash reported" jq -e --arg h "$hash" '.installedLockhash == $h and .rebuildAvailable == false' <<<"$out"

# Display detection keeps the real session (§8.O).
t_eq "no display → none" "$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$T_ROOT/bin-empty" "$ctl" doctor --json 2>/dev/null | jq -r .display)" none

t_done
