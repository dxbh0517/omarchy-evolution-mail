#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Account smoke test (PLAN §4): fixture IMAP+SMTP, Google and Microsoft 365
# sources are listed by our registry, and the Google / Microsoft 365
# registry modules exist. No network, no sends.
#
# Run: scripts/test-session tests/integration/accounts_smoke.sh
# Skips (exit 0, "SKIP") until EDS is built into the prefix.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
i_require_session
trap i_stop_registry EXIT

i_eds_bin evolution-source-registry >/dev/null || i_skip "EDS not built in $I_PREFIX (S1 milestone M1)"

for m in module-google-backend module-microsoft365-backend; do
  grep -q . < <(find "$I_PREFIX/lib" -name "$m.so" -print -quit) || i_fail "registry module missing: $m"
  i_ok "registry module present: $m"
done

src="${XDG_CONFIG_HOME:-$HOME/.config}/evolution/sources"
mkdir -p "$src"
cp "$I_REPO"/tests/fixtures/sources/*.source "$src/"

i_start_registry
objs="$(gdbus call --session --dest "$(i_sources_name)" \
  --object-path /org/gnome/evolution/dataserver/SourceManager \
  --method org.freedesktop.DBus.ObjectManager.GetManagedObjects)"
for uid in dxbh-test-imap dxbh-test-google dxbh-test-m365; do
  grep -q "'UID': <'$uid'>" <<<"$objs" || i_fail "registry does not list $uid"
  i_ok "registry lists $uid"
done

# Outbox stays empty: the local Outbox folder holds no messages.
outbox="${XDG_DATA_HOME:-$HOME/.local/share}/evolution/mail/local/.Outbox"
if [[ -d "$outbox/cur" || -d "$outbox/new" ]]; then
  [[ -z "$(find "$outbox"/cur "$outbox"/new -type f 2>/dev/null)" ]] || i_fail "Outbox is not empty"
fi
i_ok "Outbox empty"
