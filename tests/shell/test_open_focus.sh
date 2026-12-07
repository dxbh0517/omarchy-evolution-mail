#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# cmd_open is focus-first (issue #12): with an Evolution Mail window already
# open it focuses that window; only with none does it launch the wrapper.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
t_sandbox
plugin="$(t_plugin_copy)"
ctl="$plugin/bin/evolution-mail-ctl"

# A completed build plus the wrapper the launcher runs.
t_fake_prefix "$plugin" >/dev/null
"$ctl" activate >/dev/null 2>&1

# Stub hyprctl and the focus wrapper on PATH, recording what they were asked.
stub="$T_ROOT/stubs"
mkdir -p "$stub"
cat >"$stub/hyprctl" <<'X'
#!/usr/bin/env bash
[[ "${1:-}" == clients ]] || exit 1
cat "${HYPRCTL_CLIENTS_FIXTURE}"
X
cat >"$stub/omarchy-hyprland-focus-app" <<'X'
#!/usr/bin/env bash
printf 'focus %s\n' "$1" >>"$FOCUS_LOG"
exit "${FOCUS_RC:-0}"
X
chmod +x "$stub"/*
export PATH="$stub:$PATH"
export FOCUS_LOG="$T_ROOT/focus.log"

printf '[]\n' >"$T_ROOT/clients-empty.json"
printf '[{"class":"org.dxbh.EvolutionMail","workspace":{"id":2}}]\n' >"$T_ROOT/clients-mail.json"

# --- window exists: focus it, do not launch ------------------------------
export HYPRCTL_CLIENTS_FIXTURE="$T_ROOT/clients-mail.json"
t_rc "open exits 0 when a window exists" 0 "$ctl" open
t_eq "open focuses the existing window" "$(cat "$FOCUS_LOG")" "focus org.dxbh.EvolutionMail"
t_gone "$HOME/launched"

# --- no window: launch through the wrapper --------------------------------
export HYPRCTL_CLIENTS_FIXTURE="$T_ROOT/clients-empty.json"
# The stubbed focus wrapper reports "did not focus anything".
export FOCUS_RC=1
# setsid -f forks; give it a moment to detach the fake wrapper's output.
"$ctl" open >/dev/null 2>&1 || true
sleep 0.3
t_eq "open with no window still asks the focus wrapper" "$(cat "$FOCUS_LOG" 2>/dev/null)" \
  "focus org.dxbh.EvolutionMail" "(it no-ops on an empty desktop)"
# The wrapper execs the fake prefix's evolution binary; replace it with a
# marker writer so a launch through the wrapper leaves evidence.
prefix="$HOME/.local/opt/dxbh-evolution-mail/current"
printf '#!/bin/sh\necho launched >>"%s"\n' "$HOME/launched" >"$prefix/bin/evolution"
chmod +x "$prefix/bin/evolution"
"$ctl" open >/dev/null 2>&1 || true
sleep 0.3
t_check "open launches the wrapper when nothing matches" \
  test -s "$HOME/launched"
unset FOCUS_RC

# --- hyprctl unreadable: the focus wrapper decides ------------------------
rm -f "$stub/hyprctl"
export FOCUS_LOG="$T_ROOT/focus2.log"
t_rc "open falls back to the focus wrapper" 0 "$ctl" open
t_eq "fallback asks the focus wrapper" "$(cat "$FOCUS_LOG")" "focus org.dxbh.EvolutionMail"

t_done