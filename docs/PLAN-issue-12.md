# Issue #12 — widget loses unread badge on replacement bars; Open Mail leaves window in background

Branch: `fix/12-widget-badge-and-open-mail`

## Cause

1. `BarWidget.qml` resolves the service only through
   `barApi.shell.serviceFor(pluginId)`. On replacement bars the shell hands
   out a `PluginShellApi` facade whose `serviceFor` can return null for the
   widget even when the headless service is running, so the badge stays empty
   and the panel gets no service.
2. `bin/evolution-mail-ctl cmd_open` always runs `setsid -f "$DX_WRAPPER"`,
   which re-launches through the wrapper even when an Evolution window
   already exists, so the existing window is not focused across workspaces.

## Plan

1. **Widget-local service fallback (BarWidget.qml).** When
   `serviceFor(pluginId)` keeps returning null after the retry window,
   instantiate a widget-local `Service {}` (inline Component) with its
   `IpcHandler` disabled (no second ipc target registration) and automatic
   theme mirroring disabled. This restores badge, panel wiring and actions
   without touching the shell capability rules.
   - Gate the fallback so it only activates when a bar host exists and
     `serviceFor` was actually callable and returned null.
   - Add a fallback flag to `Service.qml` to skip the `IpcHandler`
     registration and the mirror timers when embedded by the widget.
2. **Focus-first open (bin/evolution-mail-ctl `cmd_open`).**
   - If a client whose class matches `org.dxbh.EvolutionMail` exists
     (`hyprctl clients -j`, fallback to `omarchy-hyprland-focus-app
     org.dxbh.EvolutionMail`), focus it and exit 0.
   - Otherwise fall back to the current `setsid -f "$DX_WRAPPER"` launch.
   - Keep `compose` behaviour unchanged (it launches with a mailto URI).
3. **Tests.**
   - `tests/qml/tst_bar_widget.qml`: add a case where `serviceFor` always
     returns null and the widget still shows a badge via the fallback
     service.
   - Shell test: stub `hyprctl` and assert `open` focuses instead of
     launching when a client exists, and launches when none exists.
   - Run the full suites: the QML runner and `tests/shell/run`.

## Risk

Medium. The embedded Service must not register a duplicate IpcHandler target
(`dxbh-evolution-mail` is already owned by the headless service when both
exist) — disable it in the fallback. Theme mirroring writes prefs; disabling
it in the fallback avoids double writes.