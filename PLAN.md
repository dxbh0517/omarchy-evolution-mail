# omarchy-evolution-mail — implementation plan (plan-l, opus@high)

Signalbox ledger: phase=plan-l route=opus@high family=anthropic pool=claude.

## Context

We are building `dxbh0517/omarchy-evolution-mail`, a public repo that ships as one Omarchy plugin, `io.github.dxbh0517.evolution-mail`. The plugin bootstraps a patched GNOME Evolution 3.62.2 stack (Evolution, EDS and EWS all at 3.62.2) into the user's home. On top of that it adds an Apple Mail–style layout, a new Apple-inspired theme system and an Omarchy bar widget (badge, sound, click-through).

The plan uses `/home/emul/Work/evolution-omarchy` only for ideas: All Inboxes/All Sent, responsive panes, the background-keepalive flag and where the image-load control sits. Its Tokyo Night CSS and its 1,000-line monolithic patches are not carried over.

### Facts checked on this machine (2026-11-29)

**Omarchy and the plugin CLI**
- Omarchy is `4.0.0.alpha` (Quattro).
- `omarchy plugin add` does a plain `git clone`, then `validate`, then `rescanPlugins`. It does not clone submodules.
- `omarchy plugin remove` only disables the plugin and then runs `rm -rf` on its folder. A non-git folder is moved to `.<id>.bak.*` instead. **There is no uninstall hook**, so teardown has to work without one.
- `omarchy plugin update` runs `git fetch` and `merge --ff-only` in place. The folder never disappears during an update.
- The validator rejects symlinks anywhere except `.git`, rejects ids starting with `omarchy.`, and requires each kind's entry point: `service` needs `entryPoints.service`, `bar-widget` needs `entryPoints.barWidget`.
- `file://` URLs are allowed, so `omarchy plugin add file://$PWD` works for local testing.

**Shell integration**
- Per-plugin settings are stored in the `plugins[]` entries of `~/.config/omarchy/shell.json`.
- The theme's `colors.toml` is at `~/.local/state/omarchy/current/theme/colors.toml`. `Commons.Color.accent` and `Style.fontFamily` reach QML live.
- `omarchy-font-current` returns `JetBrainsMono Nerd Font`.
- `org.gnome.desktop.interface color-scheme` is `'prefer-dark'`.
- The shell's own panels use IPC targets (`ipcTarget`, `IpcHandler`).

**Qt tools**
- `qmllint` and `qmltestrunner` are installed in `/usr/lib/qt6/bin`, which is not on PATH.

**Upstream sources and distro packages**
- Upstream tarballs and `.sha256sum` files exist for `evolution`, `evolution-data-server` and `evolution-ews` 3.62.2 on download.gnome.org.
- Arch `extra` ships 3.62.1 of all three. None of them is installed.

**EDS units already on this machine**
- `evolution-source-registry`, `evolution-addressbook-factory` and `evolution-calendar-factory` user units are currently **masked-runtime**. They are `/dev/null` links in `/run/user/1000/systemd/user`, created today at 13:37.
- No unit file backs them, and nothing in `~/.local/opt` or `~/.local/bin` belongs to Evolution.

**Build dependencies**
- Present: gtk3, webkit2gtk-4.1, gspell, gnome-autoar, libsecret, nss, libsoup3, json-glib, libcanberra, libnotify, gcr, krb5, gnome-keyring, cmake, ninja.
- **Missing:** libical, gperf, cmark, libytnef, libmspack; for tests also uhttpmock and shellcheck; xvfb is not available.

**Upstream Evolution code we can reuse**
- `-DOVERRIDE_APPLICATION_ID` is already a CMake option. Only `g_set_prgname("org.gnome.Evolution")` in `main.c` is hard-coded.
- The per-site remote-content allowlist already exists: `EMailRemoteContent`, stored in `~/.config/evolution/mail/remote-content.db` with tables `sites` and `mails`.
- `folder:` URIs and `mid:` search are handled in `e-mail-shell-backend.c`.
- The To Do Bar is a ready-made base for My Day.
- `evolution-shell.pc` and `evolution-mail.pc` are installed, so **out-of-tree Evolution modules are possible**.

---

## 1. Approach

Ship a small plugin repo: QML, one bash control script, patches, one out-of-tree C module, CSS themes and a lock file.

1. On first use, the user clicks **Set up Mail** in the bar panel. The panel runs `bin/evolution-mail-ctl bootstrap` in an Omarchy floating terminal, which is needed because missing packages require `sudo`.
2. The bootstrap downloads the three 3.62.2 tarballs, checks them against the sha256 values pinned in `upstream/lock.json`, unpacks them into `~/.local/src/dxbh-evolution-mail/`, and applies `patches/<component>/series`.
3. It builds EDS, then Evolution, then EWS, then the out-of-tree module `modules/dxbh-omarchy`, all with an rpath into `~/.local/opt/dxbh-evolution-mail/<lockhash>/`. When the build succeeds it switches the `current` link to the new prefix in one step.
4. It then writes the desktop id `org.dxbh.EvolutionMail`, a wrapper, user units and a reaper path unit.

**How the work is split.** Patches only add small generic hooks to upstream files. Policy and Omarchy-specific behaviour live in our own module: theme loading, accent, the preferences page, the unread bridge, notifications and the open-message action. This keeps rebases cheap. Nothing goes into `/usr`.

**Why not a pure QML client on EDS.** EDS gives no access to mail itself. Camel (IMAP, EWS, Microsoft 365 mail, search folders, filters, the composer and the HTML viewer) runs only inside the Evolution process. A QML client would mean rewriting a mail engine, the OAuth flows, the composer and a sandboxed HTML renderer. Forking Evolution keeps a mature and safe mail core, Calendar, Contacts, and the provider support we need on day one.

---

## 2. Proposed repo tree

| Path | Contents |
|---|---|
| `manifest.json` | id `io.github.dxbh0517.evolution-mail`; kinds `["service","bar-widget"]`; `entryPoints.service: plugin/Service.qml`, `entryPoints.barWidget: plugin/BarWidget.qml`; `barWidget` with displayName "Mail", category "Communication", `defaultSection: "right"`, `allowMultiple: false`; activation `on-demand`. |
| `README.md` | Install (`omarchy plugin add https://github.com/dxbh0517/omarchy-evolution-mail --enable`), first-run setup, privacy, Remove section listing exactly what is removed and kept, rollback. |
| `LICENSE`, `COPYING.LGPL` | C module and patches: LGPL-2.1-or-later. QML and scripts: MIT. SPDX headers per file. |
| `Makefile` | Targets `validate`, `lint`, `test`, `test-qml`, `test-shell`, `test-css`, `patches-check`, `build`, `ctest`. |
| `.gitmodules`, `upstream/evolution` | Dev-only submodule pinned to the 3.62.2 tag commit, with `update = none`. Never cloned by `plugin add`. |
| `upstream/lock.json` | `{version:"3.62.2", components:{evolution, evolution-data-server, evolution-ews:{url, sha256, git_tag, git_commit}}}`. The single source of truth for the version: one version across all three. |
| `patches/evolution/series` + `NNNN-*.patch` | `git format-patch` output, applied in `series` order with `git apply --index`. Each patch header carries `Upstream-Status:` and `Covers:` lines. |
| `patches/evolution-data-server/series`, `patches/evolution-ews/series` | Empty in v1; the directories are there for later patches. |
| `modules/dxbh-omarchy/` | Out-of-tree CMake project, built against the prefix with pkg-config: `module.c` (EExtension registration), `bridge.c` (unread state + D-Bus `org.dxbh.EvolutionMail.Bridge`), `notify.c` (GNotification + canberra sound), `open-message.c` (app action), `theme.c` (CSS provider, accent, live reload), `prefs-page.c` (Appearance page), `remote-domain.c` (registrable-domain helper using `soup_tld_get_base_domain`), `guard.c` (org.gnome.Evolution is ours iff same unique name also owns org.dxbh.EvolutionMail; else exit 6), `tests/*.c` (GTest). |
| `data/schemas/org.dxbh.EvolutionMail.gschema.xml` | Our keys (see §6), plus `90_dxbh.gschema.override` to switch off duplicate mail-notification popups and sound by default. |
| `data/themes/base.css` | Every rule, written only against `@dx_*` color tokens. |
| `data/themes/{daylight,nightfall,graphite,sandstone}.css` | One palette per file: `@define-color` lines only. |
| `data/icons/org.dxbh.EvolutionMail.svg`, `data/icons/symbolic/*.svg` | App icon and symbolic icons. |
| `data/applications/org.dxbh.EvolutionMail.desktop.in` | `DBusActivatable=true`, MimeType `mailto`, actions `compose` and `calendar`. |
| `data/dbus/org.dxbh.EvolutionMail.service.in` | D-Bus activation file for the app. |
| `data/systemd/dxbh-evolution-mail.service.in` | Background app: `evolution-mail --background`. |
| `data/systemd/dxbh-evolution-mail-reaper.{path,service}.in` | Self-teardown when the plugin folder is gone. |
| `data/vfolders/seed.xml` | Seed rules for All Inboxes and All Sent. |
| `bin/evolution-mail-ctl` | Bash entry point. Subcommands: `status`, `doctor [--json]`, `bootstrap`, `deps`, `fetch`, `patch`, `build [--component]`, `activate`, `open`, `open-message --folder-uri U --uid N`, `compose`, `check-mail`, `prefs get/set/list`, `rollback`, `teardown [--yes]`, `reap`, and `dev …` (only with `DXBH_EVOLUTION_MAIL_DEV=1`). |
| `lib/{paths,log,lock,fetch,patch,build,units,inventory,teardown}.sh` | Shared shell functions. `inventory.sh` records every file written, with its sha256, in `~/.local/state/dxbh-evolution-mail/install.json`. Teardown only deletes files whose checksum still matches, following the whatsapp plugin's rule. |
| `plugin/Service.qml` | Headless singleton. Watches `state.json` (FileView), runs `gsettings monitor`, mirrors Omarchy accent, font and color-scheme into GSettings, tracks install state, exposes the `IpcHandler` target `dxbh-evolution-mail`. |
| `plugin/BarWidget.qml`, `plugin/Panel.qml` | Envelope icon and unread pill, with states setup / building / idle / unread / stopped / error. The panel shows recent unread, Compose, Check Mail and Open Mail. |
| `plugin/SetupView.qml`, `plugin/SettingsView.qml`, `plugin/ThemePicker.qml` | First-run consent and progress; theme, accent, fonts, sound and preview settings. |
| `plugin/{StateModel,Format,Contrast}.js` | Pure logic that can be unit-tested. |
| `plugin/assets/*.svg` | Icons for the bar and panel. |
| `scripts/test` | Runs every test in order and fails fast. |
| `scripts/test-session` | Hermetic harness: `dbus-run-session`, temp `HOME`/`XDG_*`, `GSETTINGS_BACKEND=keyfile`, services from the prefix. |
| `scripts/dev/patches-{import,export,rebase}` | Patch-series workflow (see §6). |
| `scripts/dev/dev-sync` | Developer helper. |
| `tests/qml/tst_*.qml`, `tests/qml/imports/` | `qs.Ui` / `qs.Commons` stubs, following the whatsapp plugin's pattern. |
| `tests/shell/test_*.sh` | Lock, patch, inventory, teardown and reaper tests. |
| `tests/css/run` | Python-gi `Gtk.CssProvider` parse check of base.css plus each theme; token coverage; contrast check. |
| `tests/fixtures/{state/*.json, eml/*.eml, sources/*.source}` | Test data. |
| `docs/CONTRACT.md` | The interfaces every slice codes against. |
| `docs/ARCHITECTURE.md`, `docs/PATCHES.md`, `docs/DESIGN.md`, `docs/TESTING.md`, `docs/PRIVACY.md` | Supporting docs. |
| `.github/workflows/ci.yml` | Arch container: validate, qmllint, qmltestrunner, shellcheck, css test, `patches-check` against pristine tarballs, module compile. |
| `preview.png` | Bar and panel screenshot, added last. |

### Files written outside the plugin folder

Every one of these is recorded in `install.json` and removed by teardown.

- Prefix: `~/.local/opt/dxbh-evolution-mail/<lockhash>/` and `current`, which is a symlink. Symlinks are fine outside the plugin folder.
- Sources: `~/.local/src/dxbh-evolution-mail/`.
- Build tree: `~/.cache/dxbh-evolution-mail/build/`.
- Wrapper: `~/.local/bin/evolution-mail`. It does not shadow `evolution`.
- Desktop file and icon: `~/.local/share/applications/org.dxbh.EvolutionMail.desktop`, `~/.local/share/icons/hicolor/scalable/apps/org.dxbh.EvolutionMail.svg`.
- Our D-Bus file: `~/.local/share/dbus-1/services/org.dxbh.EvolutionMail.service`.
- EDS D-Bus overrides: `org.gnome.evolution.dataserver.{Sources,AddressBook,Calendar,UserPrompter}N.service`, taken from the EDS build output.
- User units in `~/.config/systemd/user/`: the four `evolution-*.service` overrides, `dxbh-evolution-mail.service`, and `dxbh-evolution-mail-reaper.{path,service}`.
- State: `~/.local/state/dxbh-evolution-mail/`.
- Runtime: `$XDG_RUNTIME_DIR/dxbh-evolution-mail/state.json`, mode 0600.
- dconf: `/org/dxbh/evolution-mail/`.

**Never touched by teardown:** `~/.config/evolution`, `~/.local/share/evolution`, `~/.cache/evolution`, the keyring, and `/org/gnome/evolution/*`.

### Patch series v1 (`patches/evolution/`)

Patches are small, add hooks only, and come with a size budget.

1. `0001-shell-derive-prgname-from-application-id` (main.c)
2. `0002-shell-keep-running-on-close-property-and-background-flag` (e-shell.c). The patch adds a generic property; the module sets the policy.
3. `0003-mail-folder-uri-select-uid` (`folder:URI?uid=N` selects and shows the message)
4. `0004-mail-unified-all-inboxes-all-sent` (em-folder-tree-model, mail-vfolder)
5. `0005-mail-sidebar-sections-and-icon-rail` (e-mail-shell-sidebar, e-shell-switcher)
6. `0006-message-list-three-line-rows-unread-margin` (message-list, e-cell-vbox)
7. `0007-mail-paned-view-responsive-collapse`
8. `0008-mail-display-allow-domain-action` (one-click "Always load from ‹domain›", calling `EMailRemoteContent`)
9. `0009-reader-compact-header`
10. `0010-mail-view-my-day-column` (To Do Bar placement and styling)
11. `0011-widget-names-and-style-classes-for-theming`

Budget: each patch stays under about 400 changed lines in upstream files. New logic goes into the module.

### `docs/CONTRACT.md` (frozen in S0)

- **`state.json` v1:** `{schema:1, running, pid, updatedAt, unreadTotal, accounts:[{uid, name, unread}], recent:[{folderUri, uid, messageId, from, subject, date}] (max 5, only if bar-show-preview)}`
- **D-Bus `org.dxbh.EvolutionMail.Bridge` at `/org/dxbh/EvolutionMail/Bridge`:** `OpenMessage(s folderUri, s uid)`, `CheckMail()`, `Present()`; properties `ActiveTheme`, `Version`.
- **Debug-only methods**, bound only when `DXBH_EVOLUTION_MAIL_DEBUG=1`: `SelectedMessage`, `LastNotification`, `AllowSite(s)`, `IsSiteAllowed(s)`, `InjectLocalMessage(s path)`.
- **App action:** `open-message` with parameter `(ss)`.
- **GSettings keys:** see §6.
- **CLI:** the `evolution-mail-ctl` subcommands listed above.
- **Exit codes:** 0 ok, 2 needs deps, 3 build failed, 4 skew, 5 masked units, 6 conflict with packaged Evolution, 7 tests skipped for missing display.

---

## 3. Slices

Each slice owns its files exclusively. No two slices edit the same file.

| Slice | Owns | Depends on | Parallel |
|---|---|---|---|
| **S0 Contract & skeleton** | `manifest.json`, `README.md`, `LICENSE*`, `Makefile`, `.gitignore`, `.gitmodules` + `upstream/`, `docs/CONTRACT.md`, `scripts/test`, placeholder `plugin/BarWidget.qml` and `plugin/Service.qml` (enough to pass `validate`) | — | No, it goes first (small) |
| **S1 Bootstrap & lifecycle** | `bin/`, `lib/`, `data/systemd/`, `data/dbus/`, `data/applications/`, `data/vfolders/`, `scripts/test-session`, `tests/shell/`, `tests/fixtures/sources/` | S0 | ✅ |
| **S2 Patch series** | `patches/**`, `scripts/dev/patches-*`, `docs/PATCHES.md` | S0 (reads `lock.json`) | ✅ |
| **S3 Module + schema** | `modules/dxbh-omarchy/**`, `data/schemas/**`, `tests/fixtures/eml/` | S0. To compile it needs S1 milestone M1 (unpatched stack builds into the prefix). | ✅ code in parallel; compile check after M1 |
| **S4 Themes & icons** | `data/themes/**`, `data/icons/**`, `docs/DESIGN.md`, `tests/css/**` | S0 (token names in CONTRACT) | ✅ |
| **S5 Bar plugin** | `plugin/**` (replaces the S0 placeholders, handed over explicitly), `tests/qml/**`, `tests/fixtures/state/` | S0 | ✅ |
| **S6 CI & docs** | `.github/**`, `docs/{ARCHITECTURE,TESTING,PRIVACY}.md`, `preview.png` | S0; finalised after S1–S5 | ✅ (late) |
| **S7 Integration on this machine** | No files. Each fix goes back to the slice that owns the file. | S1–S5 | No, it goes last |

**Order:** S0 → {S1, S2, S3, S4, S5, S6} → M1 (S1 builds the unpatched stack) → S3 compile and S2 patch apply-and-build → M2 (patched build with the module) → S7.

---

## 4. Tests on this machine

Set up the environment first:

```bash
REPO=/home/emul/.t3/scratch/2026-11-29-signalbox-create-a-new-repo-e1091319
Q=/usr/lib/qt6/bin
OP=/usr/share/omarchy
B=~/.cache/dxbh-evolution-mail/build
cd "$REPO"
```

### Static checks

These need no build.

```bash
omarchy plugin validate "$REPO"
$Q/qmllint -I "$OP/shell" plugin/*.qml
$Q/qmltestrunner -import "$OP/shell" -import tests/qml/imports -input tests/qml
shellcheck bin/evolution-mail-ctl lib/*.sh scripts/test scripts/test-session scripts/dev/*   # shellcheck: dev dep
python3 -I tests/css/run data/themes          # GTK3 CssProvider parse + token coverage + WCAG AA text/accent contrast
bash tests/shell/run                          # lock/sha, inventory checksum rule, teardown dry-run, reaper debounce (temp HOME)
bin/evolution-mail-ctl patches-check          # each series applies with `git apply --check` to the pristine sha-verified tarball
```

### Build and upstream tests

```bash
bin/evolution-mail-ctl doctor --json | jq -e '.deps.missing==[] and .masks==[]'
bin/evolution-mail-ctl bootstrap --jobs 16 --with-tests     # EDS -DENABLE_TESTS=ON, Evolution, EWS, module
bin/evolution-mail-ctl doctor --json | jq -e '[.versions.evolution,.versions.eds,.versions.ews]|unique|length==1'   # skew guard
ctest --test-dir $B/evolution-data-server -R camel --output-on-failure
ctest --test-dir $B/evolution --output-on-failure           # markdown, UI actions, WebKit/JSC (runs inside the Hyprland session)
ctest --test-dir $B/dxbh-omarchy --output-on-failure        # state.json shape/atomic/0600, accent contrast, domain normalisation, theme resolve
ldd ~/.local/opt/dxbh-evolution-mail/current/bin/evolution | grep -c 'not found' | grep -qx 0
```

### Hermetic integration

These run through `scripts/test-session` and never touch real mail or dconf.

```bash
scripts/test-session tests/integration/theme_switch.sh      # ctl prefs set theme nightfall → Bridge.ActiveTheme==nightfall; gsettings set → reflected
scripts/test-session tests/integration/image_domain.sh      # proxy→local server; assert no cdn.example.test fetch BEFORE AllowSite; after AllowSite(example.test)
                                                            #   access log shows GET http://cdn.example.test/... ; sqlite sites contains example.test; restart still allowed
scripts/test-session tests/integration/accounts_smoke.sh    # fixture IMAP+SMTP (*.invalid), Google collection, Microsoft365 collection sources →
                                                            #   GetManagedObjects on Sources5 lists all 3 UIDs, google/microsoft365 registry modules present,
                                                            #   Outbox count 0 before/after; no network sends
scripts/test-session tests/integration/open_message.sh      # InjectLocalMessage(fixture) → gapplication action org.dxbh.EvolutionMail open-message
                                                            #   "('folder://local/dxbh-test','<uid>')" → SelectedMessage==uid
```

### Live plugin lifecycle

These run against the real Omarchy session.

```bash
jq -S '.bar' ~/.config/omarchy/shell.json > /tmp/bar.before
omarchy plugin add "file://$REPO" --enable --yes
omarchy plugin list --json | jq -e '.[]|select(.id=="io.github.dxbh0517.evolution-mail")|.enabled'
qs ipc -p "$OP/shell" call dxbh-evolution-mail badgeText     # "setup" before bootstrap
# Bootstrap via panel (omarchy-shell shell summon io.github.dxbh0517.evolution-mail '{}' → Set up), or: ~/.config/omarchy/plugins/io.github.dxbh0517.evolution-mail/bin/evolution-mail-ctl bootstrap
install -m600 tests/fixtures/state/unread-3.json "$XDG_RUNTIME_DIR/dxbh-evolution-mail/state.json"
qs ipc -p "$OP/shell" call dxbh-evolution-mail badgeText     # "3"
DXBH_EVOLUTION_MAIL_DEBUG=1 evolution-mail-ctl dev simulate-new-mail tests/fixtures/eml/new-1.eml
gdbus call --session -d org.dxbh.EvolutionMail -o /org/dxbh/EvolutionMail/Bridge -m org.dxbh.EvolutionMail.Bridge.LastNotification
# → default action == app.open-message(('folder://local/dxbh-test','<uid>')); click the toast once by hand and confirm the reader shows it (screenshot)
evolution-mail-ctl prefs set theme graphite && qs ipc -p "$OP/shell" call dxbh-evolution-mail themeName   # graphite (both directions)
omarchy plugin disable io.github.dxbh0517.evolution-mail && omarchy plugin enable io.github.dxbh0517.evolution-mail
omarchy-shell shell summon io.github.dxbh0517.evolution-mail '{}' && omarchy-shell shell hide io.github.dxbh0517.evolution-mail
find ~/.local/share/evolution ~/.config/evolution -type f | sort > /tmp/data.before
omarchy plugin remove io.github.dxbh0517.evolution-mail --yes
sleep 6; bash /tmp/dxbh-assert-clean.sh   # copied out beforehand: every install.json path is gone, units inactive, `systemctl --user cat evolution-source-registry` no longer points into our prefix,
                                          # dconf dump /org/dxbh/evolution-mail/ empty, data.before ⊆ current data set
diff <(jq -S '.bar' ~/.config/omarchy/shell.json) /tmp/bar.before
```

### Manual checks

S7 records each of these in `docs/TESTING.md` with the date and an honest result. No numbers are invented.

- Real Google, Microsoft 365 and IMAP sign-in.
- Receive only.
- Outbox stays empty.
- Narrow and wide layout screenshots.
- Keyboard-only navigation of the panel.
- Reduced motion (`gsettings set org.gnome.desktop.interface enable-animations false`).

---

## 5. Risks and open technical questions

1. **Runtime-masked EDS units.** Resolved in §8.B: only-with-prompt unmask; this machine's runtime masks dated 13:37 are leftover teardown links. Human must still answer yes/only-with-prompt before S7 unmask on this host.
2. **Reaper reliability.** Resolved in §8.A: reaper bundle lives under `~/.local/state/dxbh-evolution-mail/reaper/`; must prove delete and `.<id>.bak.*` rename triggers. Fallbacks unchanged.
3. **Packaged Evolution beside ours.** Resolved in §8.C: forward `org.gnome.Evolution` + user desktop override + `SystemdService=` single-instance; acceptance tests required.
4. **EDS name sharing.** Addressed in §8.N: introspect fixture before M2; optional packaged-client probe when installed; architecture doc states session names are ours while active.
5. **OAuth client IDs.** The isolated build uses EDS/EWS upstream default Google and Microsoft 365 client IDs. Google may show warnings; Microsoft 365 tenants may need admin consent. No secrets go in the repo. A real sign-in has to be checked by hand.
6. **Arch rolling soname bumps** (webkit2gtk-4.1, libical, icu) can break the prefix after `pacman -Syu`. `doctor` looks for `ldd … not found` and the Service shows "Rebuild needed". There is no post-update hook in v1.
7. **First-run cost.** It needs sudo for `libical gperf cmark libytnef libmspack`, plus several GB of disk and build time. Both will be measured in S1 and published as measured. No estimates are guessed now.
8. **QML test harness.** It is unproven whether `IpcHandler` works for third-party plugins and whether `qs.Ui` stubs work under qmltestrunner. Fallback: the Service writes a debug snapshot file.
9. **No translucency in GTK3.** GTK3 CSS cannot do backdrop blur, so Apple-style translucency exists only in the QML bar and panel. Evolution itself gets layered opaque surfaces.
10. **Do Not Disturb.** Unknown whether the Omarchy notifications plugin exposes DND state for gating the module's sound. If it does not, sound follows our `notify-sound` key only.
11. **Rebase pain.** Patches 0005–0007 touch the busiest upstream files. They keep a size budget and come with a `scripts/dev/patches-rebase` dry run on every upstream tag.
12. **WebKit ctest.** Addressed in §8.O: Wayland preferred, xvfb optional, otherwise skip UI ctests with `skipped-no-display`; S7 runs on the real session.
13. **Remote-content matching.** Resolved in §8.H: patch 0008 ships suffix/registrable-domain matching; integration test uses a real local HTTP fetch.

---

## 6. Explicit decisions

### Desktop id

`org.dxbh.EvolutionMail` is used for the GApplication id (via `-DOVERRIDE_APPLICATION_ID`), prgname (patch 0001), desktop file, icon name and D-Bus name.

- Wrapper: `~/.local/bin/evolution-mail`.
- Units: `dxbh-evolution-mail{,-reaper}.*`.
- It sits beside packaged Evolution and never writes to `/usr`.

### Themes

`theme` is an enum. `auto` follows `org.gnome.desktop.interface color-scheme`, which the Service mirrors.

| Theme | Kind | Description |
|---|---|---|
| `daylight` | light | Default light theme |
| `nightfall` | dark | Default dark theme |
| `graphite` | dark | Low-chroma, high-contrast dark |
| `sandstone` | light | Warm paper light |

Common rules for all themes:
- No gradients.
- Tokens use the `@dx_*` names.
- The accent is injected by a second CSS provider: `accent-source = omarchy|custom`; `omarchy-accent` is written by the Service from `Commons.Color.accent`.
- Text on the accent is chosen black or white by WCAG contrast.

Fonts:
- UI uses the system fontconfig sans; nothing is bundled.
- Monospace follows `omarchy-mono-font`, which the Service mirrors from `Style.fontFamily`.
- Pickers offer only installed `fc-list` families.

### Settings sync

There is one store: GSettings `org.dxbh.EvolutionMail` at `/org/dxbh/evolution-mail/`, compiled into the prefix.

- Keys: `theme`, `accent-source`, `accent-custom`, `omarchy-accent`, `omarchy-mono-font`, `omarchy-color-scheme`, `ui-font`, `mono-font`, `density`, `keep-running`, `notify-sound`, `notify-sound-name`, `bar-show-preview`.
- The plugin panel writes through `evolution-mail-ctl prefs set`. The Evolution Appearance page writes directly.
- Both sides watch (`gsettings monitor` in the Service, `GSettings::changed` in the module), so there is no two-way copy and no sync loop.
- `shell.json` holds only bar placement.

### Patch layout

`patches/<component>/series` plus `NNNN-slug.patch` files produced by `git format-patch`, applied with `git apply --index` in a scratch git repo built from the tarball. Not quilt.

**Rebase workflow:**
1. `scripts/dev/patches-import` runs `git am` of the series onto the submodule tag.
2. `git rebase --onto <newtag>`.
3. `scripts/dev/patches-export` regenerates the files and the series.
4. Bump `lock.json`.
5. CI runs `patches-check`.

**Submodule:** dev-only, with `update = none`, and CI checks that its commit matches `lock.json.git_commit`.

### EDS and EWS

Always built isolated at the lock version, even when the Arch packages match. A `pacman -Syu` can move the distro EDS at any time, and the app, EDS and EWS must move together.

- Distro packages provide only the system libraries.
- EDS build flags: `-DENABLE_GOA=OFF -DENABLE_GOOGLE=ON -DENABLE_OAUTH2_WEBKITGTK=ON -DENABLE_OAUTH2_WEBKITGTK4=OFF -DENABLE_WEATHER=OFF -DWITH_PHONENUMBER=OFF -DWITH_LIBDB=OFF -DENABLE_INTROSPECTION=OFF -DENABLE_VALA_BINDINGS=OFF`.
- Evolution build flags (v1): `-DENABLE_WEATHER=OFF -DENABLE_PST_IMPORT=OFF -DENABLE_TEXT_HIGHLIGHT=OFF -DWITH_HELP=OFF` (see §8.D); deps list is derived from these flags.
- EWS requires `libmspack` in doctor deps; provides the Microsoft 365 module.

### Behaviour on disable and remove

- **Disable** removes only the bar integration. Mail stays installed and keeps notifying natively.
- **Remove** triggers the reaper. It stops our services and removes every inventoried file and link, the prefix, the sources, the build tree and our dconf namespace. It then reloads systemd and D-Bus. Mail, contacts and calendar data, the keyring and `/org/gnome/evolution` are kept.

---

## 7. Follow-up backlog (out of v1)

- CI-built prebuilt prefix tarballs with signed checksums, so users can skip the local build (source build stays as fallback).
- Opt-in post-update hook to rebuild automatically after `omarchy update` soname changes.
- Quick reply and mark-read from the bar panel; search mail from the panel or launcher.
- Next-meeting bar widget from EDS calendars; join-link button.
- VIP senders and smart mailboxes (categories, "Needs reply", "Has attachments").
- Snooze and remind-me integrated with the Omarchy reminders plugin.
- Send later and undo send window.
- Tracking-pixel and remote-content report per message.
- Keybinding example (`Super+Shift+M`) and Omarchy menu entries (Compose, Calendar, My Day).
- Generic CalDAV/CardDAV, Fastmail and Proton Bridge account presets.
- Per-account badge colours; mailbox-specific badge filters.
- Export the active mail theme palette as Omarchy theme overrides, and the reverse.
- Cache size management and offline sync controls in Settings.
- Upstream-friendly patches (0003, 0008, 0011) proposed to GNOME GitLab to shrink the series.

---

## 8. Council round-1 amendments (locked)

**§8.P supersedes any earlier conflicting text in this plan** (including §2, §3, §4, §5, §8.A–O). Later §8 subsections win when they disagree.

Applied after council r1 (Claude 7, Beam 8.5, vLLM 9.5; Gemini skipped). Target remains ≥9.5 with no open blockers.

### A. Reaper lives outside the plugin folder (was blocker)

On `activate`, install a **self-contained reaper bundle** at:

`~/.local/state/dxbh-evolution-mail/reaper/`

containing: `reap` (static bash, no dependency on the plugin tree), a copy of `install.json`, and the minimal path constants. The systemd path/service units `ExecStart=` this bundle only.

Trigger coverage (must be proven live in `tests/shell/test_reaper_live.sh`):
1. Plugin directory deleted with `rm -rf` (git-managed remove after detach, the common `omarchy plugin remove` path).
2. Plugin directory renamed to `.<id>.bak.*` (non-git / backup remove path).
3. Debounce: wait 3s and re-check so `plugin update` / fast re-add never tears down.

Fallbacks remain: daily timer, launch-time check in wrapper + Service, manual `evolution-mail-ctl teardown`. The reaper deletes the reaper bundle **last**.

### B. EDS runtime masks — product rule (was blocker)

**Product default: only-with-prompt.** `doctor` exit 5; the Setup panel shows which units are masked and requires an explicit **Unmask and continue** click (or `evolution-mail-ctl doctor --unmask-eds --yes` after printing the unit list). Never silent unmask.

**This machine:** the three units are `masked-runtime` via `/run/user/1000/systemd/user/*.service → /dev/null` created 2026-11-29 13:37, with no persistent unit files under `~/.config/systemd/user`. Treat as leftover from an earlier Evolution teardown in this session. Bootstrap on this machine still uses the same prompt path; the human orchestrator may clear them only after the user answers **yes** or **only-with-prompt** (prompt path). **No** remains a hard stop for S7.

### C. Coexistence with packaged Evolution — decision (was blocker)

When our stack is **active** (§8.P supersedes any older wording here):
1. Claim `org.dxbh.EvolutionMail` **first**, then own secondary well-known name `org.gnome.Evolution` that **forwards** Present/Open/mailto to us (no second Camel writer).
2. Install user desktop override `~/.local/share/applications/org.gnome.Evolution.desktop` that `Exec=`s `evolution-mail` (inventoried; removed on teardown).
3. Put `SystemdService=dxbh-evolution-mail.service` in the **D-Bus** service file `data/dbus/org.dxbh.EvolutionMail.service.in` (not the desktop file). Desktop file: `DBusActivatable=true` and `Exec=evolution-mail %U` only. Unit: `Type=dbus`, `BusName=org.dxbh.EvolutionMail`, `WantedBy=graphical-session.target`, optional `PassEnvironment=WAYLAND_DISPLAY DISPLAY XDG_RUNTIME_DIR` (session must already have run `dbus-update-activation-environment --systemd` for those vars).
4. Wrapper/guard: `org.gnome.Evolution` is ours iff the same unique name also owns `org.dxbh.EvolutionMail`; otherwise refuse (exit 6).

Acceptance tests (S7 / integration):
- `gio launch org.gnome.Evolution` → single `org.dxbh.EvolutionMail` instance (desktop override path).
- Direct `/usr/bin/evolution` when packaged binary exists → our forwarder on `org.gnome.Evolution` presents the existing instance (the packaged binary does not contain our guard); **skip with recorded reason** when package absent.
- With stack torn down, packaged Evolution desktop/D-Bus names are restored.

### D. Build flags and deps derived from flags (was should)

Pin **Evolution** CMake flags in `lib/build.sh` / CONTRACT (not only EDS):
`-DENABLE_WEATHER=OFF -DENABLE_PST_IMPORT=OFF -DENABLE_TEXT_HIGHLIGHT=OFF -DWITH_HELP=OFF` (canonical; same as §6). Optional features stay OFF unless their packages are explicitly added to the deps set.

**EWS:** require `libmspack` in the deps list (keep EWS enabled for M365).

`doctor` builds the missing-deps list **from the pinned flag set**, so `.deps.missing==[]` cannot pass while configure would fail.

First-run measured: S1 records wall time, peak disk, and exact `omarchy pkg add` package list in `docs/TESTING.md` (no guessed numbers in marketing copy).

### E. Prefix hash = content addressed (was should)

`lockhash` = SHA-256 of the concatenation of: `upstream/lock.json`, every `patches/*/series` and patch file byte, `modules/dxbh-omarchy/**` sources, and the pinned CMake flag strings. Prefix path `~/.local/opt/dxbh-evolution-mail/<lockhash>/`. Service compares installed hash in `state`/marker file vs current hash → badge **"rebuild available"** without overwriting a live prefix.

### F. Hermetic session keeps the display (was should)

`scripts/test-session` sets a temp `HOME` and temp `XDG_{CONFIG,DATA,CACHE,STATE}_HOME` but **keeps** the real `XDG_RUNTIME_DIR`, `WAYLAND_DISPLAY`, and `DISPLAY`. `state.json` for hermetic runs lands at `$XDG_RUNTIME_DIR/dxbh-evolution-mail-test-<pid>/state.json` (BRIDGE and ctl honor `DXBH_EVOLUTION_MAIL_STATE_DIR`).

### G. Slice ownership holes closed (was should)

| Artifact | Owner slice |
|---|---|
| `tests/integration/**` | S1 (harness) + each test file owned by the slice that implements the feature (theme→S4/S3, image→S3, accounts→S1, open-message→S3, calendar/contacts/myday→S3) |
| `tests/shell/run`, `tests/shell/dxbh-assert-clean.sh` | S1 |
| `Makefile` | S0 owns the file; slices only append via `make/*.mk` includes (`make/s1.mk` …) that S0's Makefile includes — no two slices edit `Makefile` |
| CLI `patches-check`, `dev simulate-new-mail` | listed in CONTRACT in S0; implemented in S1 (`patches-check`) and S3 (`dev simulate-new-mail`) |

### H. Image-domain: real load path + suffix match in v1 (was should)

Patch **0008 includes suffix/registrable-domain matching** against `EMailRemoteContent` from day one (not deferred). Integration test: local HTTP server + fixture HTML mail referencing `http://cdn.example.test/...`; after AllowSite(`example.test`), assert the sibling host request is fetched (access log), not only `IsSiteAllowed`.

### I. Calendar / Contacts / My Day tests (was should)

Add:
- `tests/integration/contacts_open.sh` — open Contacts shell view; assert window/title via debug or ATK/bus.
- `tests/integration/myday_local_cal.sh` — seed local calendar event for "today"; assert My Day column lists it.
- Manual screenshot checklist entries for Contacts and My Day.

### J. Design gate before S7 (was should)

`docs/DESIGN.md` lists acceptance criteria: Apple Mail three-pane + rail, each theme (`daylight`/`nightfall`/`graphite`/`sandstone`) in its mode, panel states (setup/building/idle/unread/error), `:focus-visible`, `prefers-reduced-motion`. S4 delivers criteria; S7 records pass/fail with screenshots under `docs/screenshots/` (synthetic data only). A design review (Impeccable critique or council design pass) is required before S7 sign-off.

### K. Themes count clarification (nit → locked)

Reading of the brief: **light + dark defaults, plus 2 extras** = `daylight`, `nightfall`, `graphite`, `sandstone`, with `auto` as a follow-system mode (not a fifth palette). Kept.

### L. QML harness spike moved earlier (was should)

New milestone **M0** in S5 (before S7): prove `qmltestrunner` + stubs and `qs ipc` badgeText against a minimal Service. If IPC fails, CONTRACT documents the snapshot-file fallback as primary for badge tests and S7 still verifies live bar manually — but the spike result is written in `docs/TESTING.md` before M2.

### M. DND sound (nit, accepted)

Probe Omarchy notification DND in S5; if absent, sound follows `notify-sound` only. Documented gap, not a blocker.

### N. EDS D-Bus same-series compatibility (was should / risk 4)

Before **M2**, run `tests/integration/eds_dbus_compat.sh` in a hermetic session:
1. Start our prefix EDS only; call `org.gnome.evolution.dataserver.Sources` introspect + `GetManagedObjects`; assert the iface set matches the lock version’s expected XML fixture checked into `tests/fixtures/dbus/`.
2. If packaged `evolution-data-server` 3.62.x is installed on the host, also spawn a throwaway client binary from the package against our bus names in the hermetic session and assert it can list sources without crashing (skip with recorded reason if package absent — as on this machine today).
3. Document in `docs/TESTING.md` and `docs/ARCHITECTURE.md`: while our stack is active, session EDS names are ours; after teardown, packaged units return. No silent dual writers.

Update §5 risk 4 to point here; treat a failing introspect fixture as a **blocker** for M2, not a deferred note.

### O. WebKit/UI ctest display precondition (was should / risk 12)

S1 `doctor` / `bootstrap --with-tests` requires a usable graphical session:
- Prefer real Wayland (`WAYLAND_DISPLAY` set and socket present under `XDG_RUNTIME_DIR`).
- If missing, try `xvfb-run` when `xvfb` is installed; if neither is available, **skip** WebKit/JSC UI ctests with exit note `skipped-no-display` recorded in `docs/TESTING.md`, and still run non-UI ctest (`markdown`, Camel, module GTests).
- Live S7 UI checks always run on this Omarchy Hyprland session (display present).

CONTRACT exit code 7 = tests skipped for missing display (not a bootstrap failure).

### P. Final confirmation fixes (Claude N1–N3)

#### P1. Single-instance activation (was N1)

- Put `SystemdService=dxbh-evolution-mail.service` in **`data/dbus/org.dxbh.EvolutionMail.service.in`** (D-Bus service file), not in the `.desktop` file.
- Desktop file keeps `DBusActivatable=true` and `Exec=evolution-mail %U` only.
- Unit: `WantedBy=graphical-session.target`. Propagate display env with `PassEnvironment=WAYLAND_DISPLAY DISPLAY XDG_RUNTIME_DIR` and document that Omarchy/session startup must have already run `dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY` (standard on this desktop). Do **not** use `ImportCredential=` for this.

#### P2. Forwarder vs guard (was N2)

- `guard.c` treats the bus name `org.gnome.Evolution` as **ours** iff the same unique name also owns `org.dxbh.EvolutionMail`. Foreign owner → refuse start (exit 6). Our forwarder owning both → allow.
- Forwarder implements `org.freedesktop.Application` and `org.gtk.Actions`/`org.gtk.Application` as needed at `/org/gnome/Evolution`, forwarding Present/Open/mailto to `org.dxbh.EvolutionMail`.
- Acceptance tests:
  1. `gio launch org.gnome.Evolution` → single our instance (desktop override path).
  2. Direct `/usr/bin/evolution` when packaged binary exists → our process already owns both names (claimed `org.dxbh.EvolutionMail` first, then `org.gnome.Evolution` forwarder); the packaged binary talks to the forwarder. **Skip with recorded reason** when package absent (this machine today).

Owners: forwarder + guard in **S3** (`modules/dxbh-omarchy/`); desktop override template in **S1** (`data/applications/org.gnome.Evolution.desktop.in`); `eds_dbus_compat.sh` + `tests/fixtures/dbus/` in **S1** (fixture) / **S3** (probe helpers if needed). Clarify `theme_switch.sh` owner: **S3** (Bridge.ActiveTheme) with S4 only supplying theme files.

#### P3. Image-domain HTTP resolution without sudo (was N3) — proxy only

Hermetic `image_domain.sh` does **not** edit `/etc/hosts`, does **not** use `HOSTALIASES`, and does **not** rewrite image URLs to `127.0.0.1`.

**Chosen mechanism:** proxy mode only.
1. Start a local HTTP server that accepts any `Host` header and logs requests.
2. Point the hermetic session’s EDS proxy source (`ESourceProxy` / Evolution proxy settings written into the temp HOME) at that server so WebKit fetches `http://cdn.example.test/...` through it.
3. Fixture HTML keeps absolute `http://cdn.example.test/pixel.png` URLs (allowlist matches the registrable domain).
4. Assert the proxy access log shows **no** `cdn.example.test` fetch **before** `AllowSite(example.test)`, then after allow shows a full-URL request line (`GET http://cdn.example.test/...`). The local proxy must accept absolute-form request URLs. Document in `docs/TESTING.md`.

#### P4. Small consistency nits (Claude)

- Reaper trigger labels: match Omarchy facts — **git-managed** plugin folder is removed with `rm -rf` after detach; **non-git** may be renamed to `.<id>.bak.*`. Cover both in `test_reaper_live.sh` (labels corrected vs earlier swap).
- `activate` and `rollback` refresh the reaper bundle’s copy of `install.json`.
- §8.D TEXT_HIGHLIGHT: canonical is §6 — **OFF** for v1; remove garbled contradictory sentence in §8.D.
- §Facts missing deps and risk 7 include **`libmspack`**.
- CONTRACT exit codes add **7 = tests skipped for missing display**.
- S7 may write **only** `docs/screenshots/*` and append rows to `docs/TESTING.md` (narrow exception to “S7 owns no files”); no other paths.

