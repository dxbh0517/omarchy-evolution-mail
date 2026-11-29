# QML harness spike (M0, PLAN §8.L) — result

Owner: S5. S6 owns `docs/TESTING.md`. It should fold this note in and then delete
this file. The note is kept separate so the two parallel slices do not both
create `docs/TESTING.md`.

Run on 2026-11-29 on this machine with Qt 6.12.0, quickshell (Omarchy 4.0.0.alpha shell)
and `/usr/lib/qt6/bin` tools.

## Outcome: both paths work, and qmltestrunner is the primary path

| Check | Result |
|---|---|
| `qmltestrunner` + stubs (`tests/qml/imports`) | **Pass**: 58 tests across `tst_state_model`, `tst_format`, `tst_contrast`, `tst_service`, `tst_bar_widget`, `tst_panel`, with no QWARN |
| Live `qs ipc` against the real `plugin/Service.qml` | **Pass**: `badgeText` → `3`, `installState` → `unread`, `themeName` → `nightfall`, `status` → JSON |
| Live state.json update (temp + rename, as CONTRACT requires) | **Pass**: `badgeText` changes to `""` for idle.json and to `99+` for no-preview.json, with no restart |

The snapshot-file fallback (reading `state.json` in place of the IPC answer)
is **not needed as the primary path**. It stays available because the badge is
a pure function of `state.json`: `StateModel.parseState` → `Format.badgeText`.

## How to run

```bash
make test-qml        # qmltestrunner, offscreen, QML_XHR_ALLOW_FILE_READ=1 for fixtures
make lint-s5         # qmllint (see below) + theme-preview drift check against data/themes
```

### Live IPC spike, repeatable

The shell resolves `qs.*` imports from its config root, and Quickshell refuses
module paths outside that root. The spike therefore uses a scratch config with
symlinks to the shell's `Commons` and `Ui` and a **copy** of `plugin/`:

```bash
cfg=$(mktemp -d); run=$(mktemp -d)
ln -s /usr/share/omarchy/shell/Commons "$cfg/Commons"
ln -s /usr/share/omarchy/shell/Ui "$cfg/Ui"
cp -r plugin "$cfg/plugin"
printf 'import QtQuick\nimport Quickshell\nimport "plugin" as Mail\nShellRoot { Mail.Service {} }\n' > "$cfg/shell.qml"
cp tests/fixtures/state/unread.json "$run/state.json"
DXBH_EVOLUTION_MAIL_STATE_DIR="$run" timeout 30 qs -p "$cfg" &
qs ipc -p "$cfg" call dxbh-evolution-mail badgeText      # → 3
```

In the installed plugin, the same `IpcHandler` target should be reachable
through the live Omarchy shell's IPC. This spike did not install the plugin
into the running shell, so S7 has to check that against the live bar.

## Things the spike found

- **`Color` is shadowed in Qt 6.12.** `QtQuick` now exports a `Color` type,
  so a bare `Color.accent` after `import qs.Commons` resolves to `undefined`.
  All plugin QML therefore uses `import qs.Commons as Commons` and
  `Commons.Color.*`, the same as Omarchy's own `Ui/*.qml`. The test stubs use
  the same name, so a regression fails the panel tests.
- **qmllint needs the shell mounted as `qs`.** `make qmllint-s5` creates a
  cached symlink at `~/.cache/dxbh-evolution-mail/qmllint/qs → $OMARCHY_PATH/shell`.
  The warnings that remain are members of the shell's dynamic `QtObject`
  groups (`Style.font.*`, `Style.spacing.*`, `Style.bar.*`, `bar.shell`) and
  `Loader.item` properties. qmllint cannot resolve those statically, and
  first-party panels get the same warnings. qmllint exits 0.
- **Stubs follow Omarchy semantics where it matters.** `ToggleSwitch.toggled()`
  only asks for a change and does not flip `checked`. `KeyboardPanel` loads its
  `content` only while it is open. `Quickshell.execDetached` records argv so
  tests can assert exact `evolution-mail-ctl` calls.

## Gaps (documented, not blocking)

- **Notification DND (§8.M).** The Service reads `doNotDisturb` from the
  first-party `omarchy.notifications` service and the panel shows a note.
  Sound is played module-side (S3) and follows `notify-sound` only; the
  module does not see Omarchy's DND in v1.
- **Real Omarchy widgets are not instantiated in tests.** Stubs mirror only the
  properties and signals the plugin uses. Layout and material are checked by
  hand in S7 (DESIGN C1–C5 screenshots).
- **`building` relies on `plugin/bootstrap-run.sh`.** That script holds a
  `flock` on `$XDG_RUNTIME_DIR/dxbh-evolution-mail/bootstrap.lock`. A
  bootstrap started by hand from a terminal is seen only through
  `ctl status` once it finishes.
