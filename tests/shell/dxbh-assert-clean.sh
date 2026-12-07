#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Post-remove check (PLAN §4 "Live plugin lifecycle"). Copy this script and
# install.json out of the plugin/state dirs BEFORE `omarchy plugin remove`.
#
# Usage: dxbh-assert-clean.sh INSTALL_JSON [DATA_BEFORE_LIST]
#   INSTALL_JSON      copy of ~/.local/state/dxbh-evolution-mail/install.json
#   DATA_BEFORE_LIST  optional `find ... -type f | sort` of mail data taken
#                     before removal; every listed file must still exist
#
# Honors DXBH_EVOLUTION_MAIL_NO_SYSTEMD=1 / DXBH_EVOLUTION_MAIL_NO_DCONF=1.
set -uo pipefail
inv="${1:?usage: dxbh-assert-clean.sh INSTALL_JSON [DATA_BEFORE_LIST]}"
before="${2:-}"
fail=0
bad() { printf 'NOT CLEAN: %s\n' "$*"; fail=1; }

command -v jq >/dev/null || { echo "dxbh-assert-clean: jq required" >&2; exit 2; }
[[ -r "$inv" ]] || { echo "dxbh-assert-clean: cannot read $inv" >&2; exit 2; }

while IFS= read -r p; do
  if [[ -e "$p" || -L "$p" ]]; then
    # A file the user edited after install is kept on purpose.
    want="$(jq -r --arg p "$p" '.entries[] | select(.path == $p) | .sha256 // empty' "$inv")"
    if [[ -n "$want" && -f "$p" && "$(sha256sum "$p" | cut -d' ' -f1)" != "$want" ]]; then
      printf 'kept (user-modified): %s\n' "$p"
    else
      bad "still present: $p"
    fi
  fi
done < <(jq -r '.entries[].path' "$inv")

if [[ "${DXBH_EVOLUTION_MAIL_NO_SYSTEMD:-0}" != 1 ]] && command -v systemctl >/dev/null; then
  for u in dxbh-evolution-mail.service dxbh-evolution-mail-reaper.path dxbh-evolution-mail-reaper.service; do
    if systemctl --user is-active --quiet "$u" 2>/dev/null; then bad "unit active: $u"; fi
  done
  frag="$(systemctl --user show -P FragmentPath evolution-source-registry.service 2>/dev/null || true)"
  if [[ "$frag" == *dxbh-evolution-mail* ]] || grep -q dxbh-evolution-mail < <(systemctl --user cat evolution-source-registry.service 2>/dev/null); then
    bad "evolution-source-registry still points into our prefix"
  fi
fi

if [[ "${DXBH_EVOLUTION_MAIL_NO_DCONF:-0}" != 1 ]] && command -v dconf >/dev/null; then
  if [[ -n "$(dconf dump /org/dxbh/evolution-mail/ 2>/dev/null)" ]]; then
    bad "dconf /org/dxbh/evolution-mail/ not empty"
  fi
fi

if [[ -n "$before" ]]; then
  while IFS= read -r f; do
    [[ -z "$f" || -e "$f" ]] || bad "mail data lost: $f"
  done <"$before"
fi

if ((fail)); then exit 1; fi
echo "clean"
