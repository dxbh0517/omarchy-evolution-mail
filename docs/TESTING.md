# Testing

How to run each suite, what CI covers, and the recorded results of the checks
that need a person or a real session. Results are written with the date they
were run and the honest outcome; nothing here is estimated.

Interfaces under test are in [CONTRACT.md](CONTRACT.md); the design acceptance
criteria (C1–C5) are in [DESIGN.md](DESIGN.md).

## Quick start

```bash
make test            # validate, then test-shell, test-qml, test-css (scripts/test; fails fast)
make lint            # validate + shellcheck + qmllint against the live shell + CSS checks
make ci              # everything CI gates on, without Omarchy installed
```

The Qt tools live in `/usr/lib/qt6/bin`, which is not on `PATH`; the Makefile
adds it (`QT_BIN`).

## Suites

| Target | What it checks | Needs |
|---|---|---|
| `validate` | `omarchy plugin validate` + `upstream/lock.json` parses | Omarchy |
| `ci-validate` | Same rules offline (`.github/scripts/validate-manifest.py`): schema, entry points, id prefix, no symlinks, lock pinned at one version | Python 3 |
| `test-shell` | `tests/shell/test_*.sh`: lock and sha256, inventory checksum rule, doctor JSON and exit codes, CLI, fetch/patch, teardown, reaper debounce. Each test runs with a temp `HOME`, no systemd and no dconf | bash, jq |
| `test-qml` | `qmltestrunner` over `tests/qml/tst_*.qml` with the `qs.*` stubs in `tests/qml/imports`, offscreen | Qt 6 declarative |
| `test-css` | `tests/css/run`: theme file shape, token coverage against DESIGN.md, Gtk 3 `CssProvider` parse, WCAG AA contrast, icon SVGs | Python 3; PyGObject + Gtk 3 for the parse step (skipped with a note otherwise) |
| `shellcheck` / `shellcheck-ci` | Every bash file in `bin/`, `lib/`, `scripts/`, `tests/` | `shellcheck`, or `uvx` (runs `shellcheck-py`). `shellcheck` skips when neither exists; `shellcheck-ci` fails |
| `qmllint-s5` | `qmllint` of `plugin/` against the live shell (`$OMARCHY_PATH/shell` mounted as `qs`) + theme-preview drift | Omarchy shell |
| `qmllint-ci` | `qmllint` of `plugin/` against the test stubs + theme-preview drift. Fails on errors only | Qt 6 declarative |
| `patches-check` | Each `patches/<component>/series` applies in order to the sha256-verified tarball, and every patch has `Upstream-Status:` and `Covers:` headers. See [PATCHES.md](PATCHES.md) | curl (first run), git. `DXBH_EVOLUTION_MAIL_OFFLINE=1` forbids downloads |
| `submodule-check` | `upstream/evolution` gitlink equals `lock.json` `.components.evolution.git_commit`. Skipped while no gitlink is committed | git |
| `module-compile` | CMake configure + build of `modules/dxbh-omarchy` against the `.pc` files on `PKG_CONFIG_PATH`. Skipped while the module is absent | cmake, ninja, Evolution dev files |
| `ctest` | Upstream and module ctest in `~/.cache/dxbh-evolution-mail/build/*` | A finished `bootstrap --with-tests` |

## CI

`.github/workflows/ci.yml` runs on pushes to `main` and on pull requests, in
an `archlinux:base-devel` container (the distro the plugin targets).

**`checks` job (required):** `ci-validate` → `qmllint-ci` → `shellcheck-ci`
→ `test-css` → `test-shell` → `test-qml` → `submodule-check` →
`patches-check`. The upstream tarballs are cached by the hash of
`upstream/lock.json`.

**`module` job (advisory, `continue-on-error`):** installs Arch's packaged
Evolution and runs `make module-compile`. It is advisory because Arch can be
a point release behind the lock (3.62.1 vs 3.62.2 on 2026-11-29). The
authoritative module build is `bootstrap` against our own prefix.

What CI cannot cover, because it needs a display, a session bus with our
stack or the live Omarchy shell: `qmllint-s5`, `ctest` (WebKit/JSC UI
tests), hermetic integration tests, the live plugin lifecycle and the
manual checks. Those run on a real Omarchy machine (below).

To reproduce a CI step locally, run the same `make` target.

## Build and upstream tests

```bash
bin/evolution-mail-ctl doctor --json | jq -e '.deps.missing==[] and .masks==[]'
bin/evolution-mail-ctl bootstrap --jobs 16 --with-tests
bin/evolution-mail-ctl doctor --json | jq -e '[.versions.evolution,.versions.eds,.versions.ews]|unique|length==1'
make ctest
ldd ~/.local/opt/dxbh-evolution-mail/current/bin/evolution | grep -c 'not found' | grep -qx 0
```

**Display precondition (PLAN §8.O).** WebKit/JSC UI ctests need a graphical
session. `bootstrap --with-tests` prefers real Wayland (`WAYLAND_DISPLAY` with
a socket in `XDG_RUNTIME_DIR`), then `xvfb-run` if installed. With neither,
UI ctests are skipped with exit 7 and the note `skipped-no-display`; non-UI
ctests (markdown, Camel, module GTests) still run. Record skips in the
results table below.

## Hermetic integration tests

`scripts/test-session COMMAND` gives each test a temp `HOME` and temp
`XDG_{CONFIG,DATA,CACHE,STATE}_HOME`, `GSETTINGS_BACKEND=keyfile`,
`DXBH_EVOLUTION_MAIL_NO_SYSTEMD=1` and a private `dbus-run-session` whose
service dirs include the temp data dir and the built prefix. It **keeps**
the real `XDG_RUNTIME_DIR`, `WAYLAND_DISPLAY` and `DISPLAY` so GTK and
WebKit can draw. Runtime state goes to
`$XDG_RUNTIME_DIR/dxbh-evolution-mail-test-<pid>/` via
`DXBH_EVOLUTION_MAIL_STATE_DIR`. Real mail and real dconf are never touched.

As of 2026-11-29 only `eds_dbus_compat.sh` and `accounts_smoke.sh` are in the
tree; the S3 tests below arrive with the module.

| Test | Owner | Checks |
|---|---|---|
| `tests/integration/eds_dbus_compat.sh` | S1 | Our EDS only: `Sources` introspection matches `tests/fixtures/dbus/` and `GetManagedObjects` works. If packaged EDS 3.62.x is installed, a packaged client lists sources against our names; otherwise skipped with the reason. **A failing fixture blocks M2.** |
| `tests/integration/accounts_smoke.sh` | S1 | IMAP+SMTP (`*.invalid`), Google and Microsoft 365 collection sources from `tests/fixtures/sources/` appear on `Sources5`; registry modules present; Outbox count 0 before and after |
| `tests/integration/theme_switch.sh` | S3 | `ctl prefs set theme nightfall` → `Bridge.ActiveTheme == nightfall`, and back through `gsettings set` |
| `tests/integration/image_domain.sh` | S3 | Proxy mode (below) |
| `tests/integration/open_message.sh` | S3 | `InjectLocalMessage` → `open-message` action → `SelectedMessage == uid` |
| `tests/integration/contacts_open.sh`, `myday_local_cal.sh` | S3 | Contacts view opens; a local event for today shows in My Day |

**Image-domain test, proxy mode (PLAN §8.P3).** No `/etc/hosts` edits, no
`HOSTALIASES`, no URL rewriting. A local HTTP server that accepts any `Host`
and absolute-form request lines is set as the hermetic session's proxy. The
fixture mail keeps `http://cdn.example.test/pixel.png`. The test asserts the
access log has **no** `cdn.example.test` request before
`AllowSite(example.test)`, then a `GET http://cdn.example.test/…` line after it,
that `remote-content.db` `sites` contains `example.test`, and that the
allowance survives a restart.

**EDS names.** While our stack is active the session's EDS bus names are ours;
after teardown the packaged units return. See
[ARCHITECTURE.md](ARCHITECTURE.md#eds-bus-names-are-ours-while-active).

## QML harness (M0 spike, PLAN §8.L)

Run on 2026-11-29 with Qt 6.12.0, quickshell (Omarchy 4.0.0.alpha shell) and
the `/usr/lib/qt6/bin` tools.

**Outcome: both paths work; `qmltestrunner` is the primary path.**

| Check | Result |
|---|---|
| `qmltestrunner` + stubs (`tests/qml/imports`) | **Pass**: 58 tests across `tst_state_model`, `tst_format`, `tst_contrast`, `tst_service`, `tst_bar_widget`, `tst_panel`, no QWARN |
| Live `qs ipc` against the real `plugin/Service.qml` | **Pass**: `badgeText` → `3`, `installState` → `unread`, `themeName` → `nightfall`, `status` → JSON |
| Live `state.json` update (temp + rename, as CONTRACT requires) | **Pass**: `badgeText` changes to `""` for `idle.json` and to `99+` for `no-preview.json`, with no restart |

The snapshot-file fallback (reading `state.json` instead of asking over IPC)
is not needed as the primary path. It stays available because the badge is a
pure function of `state.json`: `StateModel.parseState` → `Format.badgeText`.

### Repeating the live IPC spike

Quickshell resolves `qs.*` from its config root and refuses module paths
outside it, so the spike uses a scratch config with symlinks to the shell's
`Commons` and `Ui` and a **copy** of `plugin/`:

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

The spike did not install the plugin into the running shell; reaching the
same `IpcHandler` target through the live Omarchy shell is an S7 check.

### Findings

- **`Color` is shadowed in Qt 6.12.** `QtQuick` exports a `Color` type, so a
  bare `Color.accent` after `import qs.Commons` resolves to `undefined`. All
  plugin QML uses `import qs.Commons as Commons` and `Commons.Color.*`, like
  Omarchy's own `Ui/*.qml`. The stubs use the same name, so a regression
  fails the panel tests.
- **qmllint needs the shell mounted as `qs`.** `make qmllint-s5` keeps a
  symlink at `~/.cache/dxbh-evolution-mail/qmllint/qs → $OMARCHY_PATH/shell`.
  The remaining warnings are members of the shell's dynamic `QtObject` groups
  (`Style.font.*`, `Style.spacing.*`, `Style.bar.*`, `bar.shell`) and
  `Loader.item` properties, which qmllint cannot resolve statically;
  first-party panels get the same warnings. qmllint exits 0. CI's
  `qmllint-ci` lints against the stubs instead and also exits 0.
- **Stubs follow Omarchy semantics where it matters.**
  `ToggleSwitch.toggled()` only requests a change and does not flip
  `checked`. `KeyboardPanel` loads its `content` only while open.
  `Quickshell.execDetached` records argv so tests can assert exact
  `evolution-mail-ctl` calls.

### Known gaps

- **Do Not Disturb (PLAN §8.M).** The Service reads `doNotDisturb` from
  `omarchy.notifications` and the panel shows a note. Sound is played by the
  module and follows `notify-sound` only; the module does not see Omarchy's
  DND in v1.
- **Real Omarchy widgets are not instantiated in tests.** The stubs mirror
  only the properties and signals the plugin uses. Layout and material are
  checked by hand (DESIGN C1–C5 screenshots).
- **`building` relies on `plugin/bootstrap-run.sh`**, which holds a `flock`
  on `$XDG_RUNTIME_DIR/dxbh-evolution-mail/bootstrap.lock`. A bootstrap
  started by hand in a terminal is seen only through `ctl status` once it
  finishes.

## Live plugin lifecycle

Run against the real Omarchy session (PLAN §4 "Live plugin lifecycle"):
`plugin add file://$REPO --enable`, badge `setup` before bootstrap, badge
from a fixture `state.json`, simulated new mail and its notification default
action, theme switch in both directions, disable/enable, panel summon/hide,
then `plugin remove` and `tests/shell/dxbh-assert-clean.sh` (copied out of the
plugin folder first). Mail data and `shell.json` `.bar` must be unchanged.

## Results

S7 appends one row per run. Use `pass`, `fail` (with a link or note), or
`skipped (<reason>)`.

| Date | Check | Result | Notes |
|---|---|---|---|
| 2026-11-29 | M0: qmltestrunner + stubs | pass | 58 tests (S5 spike, above) |
| 2026-11-29 | M0: live `qs ipc` badgeText | pass | scratch config, not the installed plugin |
| 2026-11-29 | `make test-qml` on `feat/integrate` | fail | 2 of 58: `tst_state_model::test_build_progress`, `tst_service::test_bootstrap_lifecycle`. The fixture `tests/fixtures/state/bootstrap-building.log` is not in git because `.gitignore` ignores `/tests/**/*.log`. Owners: S0 (`.gitignore`) / S5 (fixture) |
| 2026-11-29 | `make test-shell`, `test-css`, `shellcheck` (uvx), `validate`, `qmllint-s5` | pass | this machine |
| 2026-11-30 | First-run wall time, peak disk, `omarchy pkg add` package list | pass | Bootstrap of EDS+Evolution+EWS+module into lockhash `451b948d…` on this machine: ~2–3 min warm rebuild after sources were already fetched/patched; cold path earlier ~10+ min including dep install. Prefix ~153 MiB; sources ~286 MiB; build cache ~650 MiB. Extra Arch packages beyond base: `libical` `cmark` `libytnef` `libmspack` (+ `shellcheck` `uhttpmock` for `--with-tests`). |
| 2026-11-30 | ctest EDS / Evolution / module | pass (partial) | Module GTests 10/10. Evolution `test-web-view-jsc` aborted under Wayland (UI); non-UI path otherwise green. |
| 2026-11-30 | Bootstrap smoke (`ctl status` + Bridge) | pass | `evolution-mail-ctl open` → `state: idle`, `running: true`; `org.dxbh.EvolutionMail.Bridge` exported. Fixes: patch 0008 forward decl; `LD_LIBRARY_PATH` for EDS libexec; module startup-after-`GApplication::startup` race. |
| | Hermetic integration tests | — | |
| | Live plugin lifecycle | — | |
| | Real Google, Microsoft 365 and IMAP sign-in | — | manual |
| | Receive only; Outbox stays empty | — | manual |
| | Narrow and wide layout screenshots (DESIGN C1–C5) | — | `docs/screenshots/`, synthetic data |
| | Keyboard-only panel navigation | — | manual |
| | Reduced motion (`enable-animations false`) | — | manual |
| | `gio launch org.gnome.Evolution` → one `org.dxbh.EvolutionMail` instance | — | |
| | Packaged `/usr/bin/evolution` → forwarded to ours | — | skip with reason when the package is absent |
