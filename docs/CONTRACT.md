# Contract (frozen in S0)

Every slice codes against these interfaces. Changing anything here needs a
CONTRACT change agreed by all slices that consume it. Source: PLAN.md §2
"docs/CONTRACT.md", §6 and §8 (later §8 subsections win).

## Identifiers

| Thing | Value |
|---|---|
| Plugin id | `io.github.dxbh0517.evolution-mail` |
| Bar widget `moduleName` | `io.github.dxbh0517.evolution-mail` |
| Service IPC target | `dxbh-evolution-mail` |
| GApplication id / desktop id / icon / D-Bus name | `org.dxbh.EvolutionMail` |
| Wrapper | `~/.local/bin/evolution-mail` |
| Control script | `bin/evolution-mail-ctl` |
| User units | `dxbh-evolution-mail.service`, `dxbh-evolution-mail-reaper.{path,service}` |
| GSettings schema / path | `org.dxbh.EvolutionMail` at `/org/dxbh/evolution-mail/` |
| Upstream version | `3.62.2` for evolution, evolution-data-server, evolution-ews (`upstream/lock.json`) |

## Paths

| Purpose | Path |
|---|---|
| Prefix | `~/.local/opt/dxbh-evolution-mail/<lockhash>/`, `current` symlink |
| Sources | `~/.local/src/dxbh-evolution-mail/` |
| Build tree | `~/.cache/dxbh-evolution-mail/build/` |
| State | `~/.local/state/dxbh-evolution-mail/` (`install.json` inventory) |
| Reaper bundle | `~/.local/state/dxbh-evolution-mail/reaper/` (`reap`, copy of `install.json`, path constants) |
| Set-aside user files | `~/.local/state/dxbh-evolution-mail-backup/<original path>[.N]` (`backup` entries in `install.json`) |
| Runtime state | `$XDG_RUNTIME_DIR/dxbh-evolution-mail/state.json`, mode 0600 |
| Hermetic runtime state | `$XDG_RUNTIME_DIR/dxbh-evolution-mail-test-<pid>/state.json`; override with `DXBH_EVOLUTION_MAIL_STATE_DIR` |

`lockhash` = SHA-256 over `upstream/lock.json`, every `patches/*/series` and
patch file, `modules/dxbh-omarchy/**` sources, and the pinned CMake flag
strings (§8.E).

## `state.json` v1

Written by the module (Bridge), read by the Service.

```json
{
  "schema": 1,
  "running": true,
  "pid": 12345,
  "updatedAt": "2026-11-29T13:50:00Z",
  "unreadTotal": 3,
  "accounts": [ { "uid": "…", "name": "Work", "unread": 2 } ],
  "recent": [
    { "folderUri": "folder://…", "uid": "…", "messageId": "<…>",
      "from": "…", "subject": "…", "date": "2026-11-29T13:49:00Z" }
  ]
}
```

- `recent` holds at most 5 entries and is present only when `bar-show-preview`
  is true; otherwise it is `[]`.
- File mode 0600; written atomically (temp file + rename).

## D-Bus Bridge

Name `org.dxbh.EvolutionMail`, object `/org/dxbh/EvolutionMail/Bridge`,
interface `org.dxbh.EvolutionMail.Bridge`.

| Member | Signature |
|---|---|
| `OpenMessage` | `(s folderUri, s uid) → ()` |
| `CheckMail` | `() → ()` |
| `Present` | `() → ()` |
| property `ActiveTheme` | `s` (read) |
| property `Version` | `s` (read) |

Debug-only, bound only when `DXBH_EVOLUTION_MAIL_DEBUG=1`:
`SelectedMessage`, `LastNotification`, `AllowSite(s)`, `IsSiteAllowed(s)`,
`InjectLocalMessage(s path)`.

## App action

`open-message`, parameter type `(ss)` = `(folderUri, uid)`. Notification
default action: `app.open-message(('<folderUri>','<uid>'))`.

`folder:URI?uid=N` URIs select and show message `N` (patch 0003).

## Coexistence (§8.C, §8.P)

- Claim `org.dxbh.EvolutionMail` first, then own `org.gnome.Evolution` as a
  forwarder (Present / Open / mailto → our instance).
- Guard: `org.gnome.Evolution` is ours iff the same unique name also owns
  `org.dxbh.EvolutionMail`; otherwise refuse to start (exit 6).
- `SystemdService=dxbh-evolution-mail.service` lives in the D-Bus service file,
  not the desktop file. Desktop file: `DBusActivatable=true`,
  `Exec=evolution-mail %U`.

## GSettings keys (`org.dxbh.EvolutionMail`)

| Key | Type | Notes |
|---|---|---|
| `theme` | enum `auto` \| `daylight` \| `nightfall` \| `harbor` \| `ink-bone` \| `signal` | `auto` follows `omarchy-color-scheme` |
| `accent-source` | enum `omarchy` \| `custom` | |
| `accent-custom` | `s` (color) | |
| `omarchy-accent` | `s` (color) | written by the Service from `Commons.Color.accent` |
| `omarchy-mono-font` | `s` | written by the Service from `Style.fontFamily` |
| `omarchy-color-scheme` | `s` | mirrored from `org.gnome.desktop.interface color-scheme` |
| `ui-font` | `s` | empty = system sans |
| `mono-font` | `s` | empty = `omarchy-mono-font` |
| `density` | enum | |
| `keep-running` | `b` | |
| `notify-sound` | `b` | |
| `notify-sound-name` | `s` | |
| `bar-show-preview` | `b` | gates `state.json.recent` |

The panel writes through `evolution-mail-ctl prefs set`; the Evolution
Appearance page writes directly. Both sides watch for changes; no copy loop.
`shell.json` holds only bar placement.

## Theme tokens

CSS uses only `@dx_*` color tokens (`data/themes/base.css`); each theme file is
`@define-color` lines only. Accent is a second CSS provider. Exact token list is
defined by S4 in `docs/DESIGN.md` and must be a superset used by base.css.

## CLI: `bin/evolution-mail-ctl`

| Subcommand | Owner |
|---|---|
| `status` | S1 |
| `doctor [--json] [--unmask-eds --yes]` | S1 |
| `bootstrap [--with-tests]` | S1 |
| `deps` | S1 |
| `fetch` | S1 |
| `patch` | S1 |
| `build [--component C]` | S1 |
| `activate` | S1 |
| `open` | S1 |
| `open-message --folder-uri U --uid N` | S1 |
| `compose` | S1 |
| `check-mail` | S1 |
| `prefs get\|set\|list` | S1 |
| `rollback` | S1 |
| `teardown [--yes]` | S1 |
| `reap` | S1 |
| `patches-check` | S1 |
| `dev …` (only with `DXBH_EVOLUTION_MAIL_DEV=1`) | S1; `dev simulate-new-mail` by S3 |

## Exit codes

| Code | Meaning |
|---|---|
| 0 | ok |
| 2 | needs dependencies |
| 3 | build failed |
| 4 | version skew (prefix vs lock) |
| 5 | masked EDS units (prompt required to unmask) |
| 6 | conflict with packaged Evolution (guard refused) |
| 7 | tests skipped for missing display (not a bootstrap failure) |

## Build flags (pinned)

- EDS: `-DENABLE_GOA=OFF -DENABLE_GOOGLE=ON -DENABLE_OAUTH2_WEBKITGTK=ON -DENABLE_OAUTH2_WEBKITGTK4=OFF -DENABLE_WEATHER=OFF -DWITH_PHONENUMBER=OFF -DWITH_LIBDB=OFF -DENABLE_INTROSPECTION=OFF -DENABLE_VALA_BINDINGS=OFF`
- Evolution: `-DENABLE_WEATHER=OFF -DENABLE_PST_IMPORT=OFF -DENABLE_TEXT_HIGHLIGHT=OFF -DWITH_HELP=OFF`, plus `-DOVERRIDE_APPLICATION_ID=org.dxbh.EvolutionMail`
- EWS: enabled; `libmspack` required.

`doctor` derives the missing-deps list from these flags.

## Make targets

`validate`, `lint`, `test`, `test-qml`, `test-shell`, `test-css`,
`patches-check`, `build`, `ctest`. Slices add recipes only in their own
`make/sN.mk` using double-colon rules (`test-shell:: …`); nobody but S0 edits
`Makefile`.
