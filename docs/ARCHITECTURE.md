# Architecture

This is how the pieces of `io.github.dxbh0517.evolution-mail` fit together. The interfaces
themselves (names, paths, `state.json`, D-Bus, GSettings keys, CLI, exit codes)
are frozen in [CONTRACT.md](CONTRACT.md); this document explains why they
are shaped that way. The patch series is described in [PATCHES.md](PATCHES.md),
themes in [DESIGN.md](DESIGN.md), tests in [TESTING.md](TESTING.md) and data
handling in [PRIVACY.md](PRIVACY.md).

## Overview

```
 Omarchy shell (Quickshell)                    Evolution Mail (our build)
┌──────────────────────────────┐             ┌──────────────────────────────────┐
│ plugin/BarWidget.qml  ◄─┐    │             │ evolution 3.62.2 + patches       │
│ plugin/Panel.qml       │    │  state.json  │   └─ module dxbh-omarchy         │
│ plugin/Service.qml ────┴────┼──(0600, ◄────┼──── bridge  (unread, recent)     │
│   IpcHandler               │   atomic)    │      notify  (toast + sound)      │
│   gsettings monitor ◄──────┼──────────────┼──► theme   (CSS, accent)          │
│   execDetached ────────────┼─► bin/evolution-mail-ctl ──► D-Bus Bridge,      │
└──────────────────────────────┘             │      open-message, prefs page     │
                                             │ evolution-data-server 3.62.2      │
                                             │ evolution-ews 3.62.2              │
                                             └──────────────────────────────────┘
               all under ~/.local/opt/dxbh-evolution-mail/<lockhash>/
```

Three layers, each owned by one slice:

| Layer | Where | Language | Role |
|---|---|---|---|
| Shell plugin | `plugin/` | QML + JS | Bar widget, panel, setup and settings views. Reads state, never touches mail. |
| Control script | `bin/evolution-mail-ctl`, `lib/*.sh` | bash | Bootstrap, build, activate, rollback, teardown, prefs, doctor. The only thing the plugin executes. |
| Evolution stack | `patches/`, `modules/dxbh-omarchy/` | C | Upstream Evolution, EDS and EWS 3.62.2. Patches add small generic hooks; the module holds all Omarchy policy. |

## Why a patched Evolution

EDS exposes calendars, contacts and account sources over D-Bus, but not mail.
Camel (IMAP, EWS/Microsoft 365, search folders, filters), the composer and the
sandboxed HTML viewer live only inside the Evolution process. A QML mail
client would mean rewriting all of that, so the plugin builds Evolution
itself and keeps the bar thin.

## Build and install model

`evolution-mail-ctl bootstrap` runs `doctor → deps → fetch → patch → build →
activate`:

1. **doctor** derives the dependency list from the pinned CMake flags
   (CONTRACT "Build flags") and reports masked EDS units (exit 5) and
   version skew (exit 4). It installs nothing; it unmasks EDS units only with
   `--unmask-eds --yes`.
2. **deps** installs missing packages with `omarchy pkg add`, which may ask
   for `sudo`. This is why setup runs in a floating terminal. Without a
   terminal, bootstrap stops with exit 2 and the panel offers
   **Install packages**.
3. **fetch** downloads the three tarballs pinned in `upstream/lock.json` and
   checks their sha256. One version for all three components.
4. **patch** applies `patches/<component>/series` with `git apply --index`
   in a scratch git tree.
5. **build** builds EDS, Evolution, EWS, then the module, into
   `~/.local/opt/dxbh-evolution-mail/<lockhash>/` with an rpath into that
   prefix.
6. **activate** writes the wrapper, desktop file, icon, D-Bus files and user
   units, records every file in `install.json`, and swaps the `current`
   symlink in one step.

`lockhash` is a SHA-256 over the lock file, every patch and series file, the
module sources and the pinned flag strings. A change to any input yields a
new prefix next to the old one. The Service compares the installed hash with
the plugin's and shows **Rebuild available** instead of overwriting a live
prefix. `rollback` points `current` back at the previous prefix.

EDS and EWS are always built at the lock version, even when Arch ships a
matching one: a `pacman -Syu` can move the distro EDS at any time, and
Evolution, EDS and EWS must move together. Distro packages provide only the
system libraries. A soname bump in one of those (webkit2gtk, libical, icu)
shows up in `doctor` as `ldd … not found` and in the bar as *Rebuild needed*.

## Runtime

### Processes

- `dxbh-evolution-mail.service` (`Type=dbus`, `BusName=org.dxbh.EvolutionMail`,
  `WantedBy=graphical-session.target`) runs `evolution-mail --background`.
  Patch 0002 adds a generic keep-running-on-close property; the module sets
  it from the `keep-running` key, so closing the window keeps notifications
  and the badge alive.
- The D-Bus service file carries `SystemdService=dxbh-evolution-mail.service`,
  so any activation (desktop launch, `gapplication action`, bar click) lands
  in the single systemd-managed instance. The desktop file is
  `DBusActivatable=true` with `Exec=evolution-mail %U` only.
- EDS factories run from our prefix through user-unit overrides for the
  `evolution-source-registry`, `-addressbook-factory`, `-calendar-factory` and
  `-user-prompter` units, plus D-Bus service overrides for the
  `org.gnome.evolution.dataserver.*` names.

### EDS bus names are ours while active

While our stack is active, the session's `org.gnome.evolution.dataserver.*`
names are served by our 3.62.2 EDS. A packaged EDS client of the same series
talks to ours; `tests/integration/eds_dbus_compat.sh` checks the
introspection against `tests/fixtures/dbus/` before the patched build is
accepted. After teardown the overrides are gone and packaged units come back.
There is never a second EDS writer on the same data.

Masked EDS units block setup (exit 5). They are only unmasked after the user
clicks **Unmask and set up** or runs `doctor --unmask-eds --yes`.

### Coexistence with packaged Evolution

1. Our process claims `org.dxbh.EvolutionMail` first, then
   `org.gnome.Evolution` as a forwarder (Present, Open, `mailto:`).
2. A user desktop override `org.gnome.Evolution.desktop` points at
   `evolution-mail`.
3. Guard: `org.gnome.Evolution` counts as ours only if the same unique bus
   name also owns `org.dxbh.EvolutionMail`. A foreign owner makes us refuse
   to start (exit 6), so there is never a second Camel writer on
   `~/.local/share/evolution`.

Our app id `org.dxbh.EvolutionMail` is used for the GApplication id
(`-DOVERRIDE_APPLICATION_ID`), prgname (patch 0001), desktop file, icon and
D-Bus name. The wrapper is `~/.local/bin/evolution-mail`; it never shadows
`evolution`.

### Bar ↔ app data flow

- **App → bar:** the module's bridge writes
  `$XDG_RUNTIME_DIR/dxbh-evolution-mail/state.json` (mode 0600, temp file +
  rename) whenever unread counts change. `plugin/Service.qml` watches it with
  a `FileView`; `StateModel.parseState` and `Format.badgeText` turn it into the
  badge. A file, not a D-Bus subscription, keeps the bar working while the
  app restarts and makes the badge a pure function that tests can drive with
  fixtures.
- **Bar → app:** the panel never talks D-Bus itself. It runs
  `evolution-mail-ctl open | open-message --folder-uri U --uid N | compose |
  check-mail`, which activate the app action `open-message (ss)` or call the
  Bridge. `folder:URI?uid=N` selection is patch 0003.
- **Shell IPC:** the Service exposes the `IpcHandler` target
  `dxbh-evolution-mail` (`badgeText`, `installState`, `themeName`, `status`)
  for tests and scripting.

### Settings

There is one store: GSettings `org.dxbh.EvolutionMail` at
`/org/dxbh/evolution-mail/`, with the schema compiled into the prefix.

- The panel writes through `evolution-mail-ctl prefs set`; Evolution's
  Appearance page (module `prefs-page.c`) writes directly.
- The Service runs `gsettings monitor`; the module listens to
  `GSettings::changed`. Neither copies values back, so there is no sync loop.
- The Service mirrors Omarchy state into three keys: `omarchy-accent`
  (`Commons.Color.accent`), `omarchy-mono-font` (`Style.fontFamily`) and
  `omarchy-color-scheme` (`org.gnome.desktop.interface color-scheme`).
- `~/.config/omarchy/shell.json` holds only bar placement.

### Themes

`data/themes/base.css` holds every rule, written against `@dx_*` color tokens
only. Each theme file is `@define-color` lines only. The module loads
`<theme>.css` + `base.css` as one provider and the accent as a second
provider, and reloads both live. `theme = auto` picks `daylight` or
`nightfall` from `omarchy-color-scheme`. Patch 0011 adds widget names and
style classes so the CSS can target the layout. GTK3 has no backdrop blur,
so translucency exists only in the QML bar and panel.

## Lifecycle

| Event | What happens |
|---|---|
| `omarchy plugin add` | Plain `git clone` + validate. Nothing is built until the user clicks **Set up Mail**. |
| `omarchy plugin update` | `git fetch` + `merge --ff-only` in place. A changed lockhash shows *Rebuild available*; nothing is rebuilt on its own. |
| `omarchy plugin disable` | Removes the bar integration only. Mail stays installed and keeps notifying natively. |
| `omarchy plugin remove` | Deletes or renames the plugin folder. There is no uninstall hook, so the reaper does the cleanup (below). |
| `evolution-mail-ctl teardown --yes` | The same cleanup, by hand, without removing the plugin. |

### Reaper

Omarchy has no uninstall hook, so cleanup is triggered by the plugin folder
going away. On `activate`, a self-contained bundle is installed to
`~/.local/state/dxbh-evolution-mail/reaper/`: a static `reap` script, a copy of
`install.json` and the path constants. It does not depend on the plugin tree,
which is already gone when it runs.

`dxbh-evolution-mail-reaper.path` watches the plugin folder and starts the
reaper service when it disappears: `rm -rf` (git-managed remove) or a rename
to `.<id>.bak.*` (non-git remove). The reaper waits a debounce (3 s) and
re-checks, so a `plugin update` or a quick re-add never tears down. The
reaper waits for any running `evolution-mail-ctl` (the ctl lock), and a
plugins folder that is missing as a whole (an unmounted drive) is not a
removal. The wrapper also checks at launch: when the plugin folder is gone it
starts the reaper unit (it does not reap in its own process, since teardown
stops the unit it may run in). The fallback is a manual
`evolution-mail-ctl teardown --yes`. PLAN §8.A's daily timer is not
implemented.

Teardown stops our units, then deletes every path in `install.json` whose
sha256 still matches what was recorded (a file the user changed is kept and
reported; a kept unit or D-Bus file that still starts the removed build is
renamed to `*.disabled-by-dxbh-evolution-mail`), puts back the user's own
files that activation set aside in `~/.local/state/dxbh-evolution-mail-backup/`
(never overwriting anything; what cannot be put back stays there), removes the
prefix, sources, build tree and the `/org/dxbh/evolution-mail/` dconf path,
reloads systemd and D-Bus, and deletes the state folder with the reaper bundle
last. It never touches `~/.config/evolution`,
`~/.local/share/evolution`, `~/.cache/evolution`, the keyring or
`/org/gnome/evolution/*`.

## Repository layout and ownership

Each path has exactly one owning slice; see PLAN.md §3 and §8.G.

| Path | Slice |
|---|---|
| `manifest.json`, `README.md`, `Makefile`, `upstream/`, `docs/CONTRACT.md`, `scripts/test` | S0 |
| `bin/`, `lib/`, `data/{systemd,dbus,applications,vfolders}/`, `scripts/test-session`, `tests/shell/`, `tests/integration/` harness | S1 |
| `patches/`, `scripts/dev/patches-*`, `docs/PATCHES.md` | S2 |
| `modules/dxbh-omarchy/`, `data/schemas/`, `tests/fixtures/eml/` | S3 |
| `data/themes/`, `data/icons/`, `docs/DESIGN.md`, `tests/css/` | S4 |
| `plugin/`, `tests/qml/`, `tests/fixtures/state/` | S5 |
| `.github/`, `docs/{ARCHITECTURE,TESTING,PRIVACY}.md`, `preview.png` | S6 |

Make targets: the top-level `Makefile` defines double-colon targets; each
slice adds recipes in `make/sN.mk`.

## Licensing

QML, scripts and data are MIT. The module and the patch series are
LGPL-2.1-or-later, matching upstream Evolution.
