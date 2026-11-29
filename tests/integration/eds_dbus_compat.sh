#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# EDS D-Bus same-series compatibility (PLAN §8.N). Introspects our prefix's
# source registry and compares its interfaces/methods to the checked-in
# fixture tests/fixtures/dbus/Sources-<version>.ifaces. A missing or
# differing fixture fails (it blocks M2). --record writes the fixture.
#
# Run: scripts/test-session tests/integration/eds_dbus_compat.sh [--record]
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
i_require_session
trap i_stop_registry EXIT

record=0
[[ "${1:-}" == --record ]] && record=1
version="$(jq -r .version "$I_REPO/upstream/lock.json")"
fixture="$I_REPO/tests/fixtures/dbus/Sources-$version.ifaces"

i_start_registry
actual="$(gdbus introspect --session --dest "$(i_sources_name)" \
  --object-path /org/gnome/evolution/dataserver/SourceManager --recurse \
  | awk '/^ *interface /{iface=$2} /^ *[A-Za-z]+ *\(/{sub(/^ */,""); sub(/\(.*/,""); print iface "." $0} /^ *interface /{print $2}' \
  | sort -u)"

if ((record)); then
  printf '%s\n' "$actual" >"$fixture"
  i_ok "recorded $fixture ($(wc -l <"$fixture") lines)"
  exit 0
fi
[[ -f "$fixture" ]] || i_fail "fixture missing: $fixture (run with --record once EDS is built)"
if ! diff -u "$fixture" <(printf '%s\n' "$actual"); then
  i_fail "EDS D-Bus interface differs from $fixture"
fi
i_ok "EDS D-Bus interface matches $fixture"

# Optional probe with a packaged client (skip with reason when absent).
if [[ -x /usr/bin/evolution-source-registry || -d /usr/lib/evolution-data-server ]]; then
  echo "NOTE packaged EDS present: packaged-client probe is owned by S3 (helpers pending)"
else
  echo "SKIP packaged-client probe: evolution-data-server package not installed"
fi
