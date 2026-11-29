# dxbh-omarchy module

Out-of-tree Evolution module (slice S3, LGPL-2.1-or-later). The patch series
adds generic hooks; everything Omarchy-specific lives here. Interfaces are
frozen in `docs/CONTRACT.md`.

| Piece | Where | What it does |
|---|---|---|
| Theme loader | `core/dx-theme.c` | `<theme>.css` + `base.css` at APPLICATION priority, accent and font providers at +1, live reload on GSettings changes, `.dx-density-*` on every toplevel |
| Accent | `core/dx-contrast.c` | `dx_accent`/`dx_on_accent` (black or white by WCAG contrast); `dx_focus_ring`/`dx_unread` only when the accent has ≥ 3:1 on `dx_view_bg` |
| Bridge | `core/dx-bridge.c` | `org.dxbh.EvolutionMail.Bridge` at `/org/dxbh/EvolutionMail/Bridge`; debug members only with `DXBH_EVOLUTION_MAIL_DEBUG=1` |
| state.json | `core/dx-state.c` | v1 shape, `recent` ≤ 5 and only with `bar-show-preview`, 0600 temp file + rename, `DXBH_EVOLUTION_MAIL_STATE_DIR` |
| Notify + sound | `core/dx-notify.c` | GNotification with default action `app.open-message((folderUri, uid))`, libcanberra event `notify-sound-name` |
| open-message | `core/dx-open-message.c` | `(ss)` app action → `folder:URI?uid=N` (patch 0003) |
| Guard | `core/dx-guard.c`, `tools/` | `org.gnome.Evolution` is ours iff its owner also owns `org.dxbh.EvolutionMail`; foreign owner → exit 6 |
| Forwarder | `core/dx-forwarder.c` | owns `org.gnome.Evolution` after the app name and forwards `org.freedesktop.Application`, `org.gtk.Application`, `org.gtk.Actions` to us |
| Remote domain | `core/dx-domain.c` | registrable domain via libsoup's PSL; unknown TLD → last two labels; bare suffix → none |
| Appearance page | `core/dx-prefs-page.c` | "Mail Appearance" page writing `org.dxbh.EvolutionMail` directly |
| Evolution glue | `module/` | EExtension on EShell / EShellWindow; MailFolderCache → unread + new mail; keep-running binding; prefs page registration; `InjectLocalMessage` |

`core/` needs only GLib, GTK 3, libsoup 3 and libcanberra, so it builds and
its GTests run on any machine. `module/` needs `evolution-shell-3.0` and
`evolution-mail-3.0` from the private prefix; without them CMake builds core,
tools and tests and skips the module with a warning
(`-DDX_REQUIRE_EVOLUTION=ON` makes that fatal).

```bash
make module-check         # build/dxbh-omarchy: core + tests (+ module when the prefix has Evolution)
make schemas-check
make test-integration-s3  # SKIP until the patched stack is in the prefix (M2)
```

Installed into the prefix: `lib/evolution/modules/module-dxbh-omarchy.so`,
`share/dxbh-evolution-mail/themes/*.css`,
`share/glib-2.0/schemas/{org.dxbh.EvolutionMail.gschema.xml,90_dxbh.gschema.override}`,
`libexec/dxbh-evolution-mail/dxbh-evolution-mail-guard`.

## Status (2026-11-29)

- **core + tools + 10 GTest suites:** compiled and passing on this machine
  (live private-bus tests for guard, forwarder and Bridge; GTK tests for the
  theme providers and the preferences page on the Wayland session).
- **module/ (Evolution glue): not compiled yet.** EDS cannot configure here
  (`libical-glib`, `libcmark`, `libytnef`, `libmspack` missing; installing
  them needs sudo), so there are no EDS or Evolution development files. The
  glue was written against the patched 3.62.2 tree; first compile is at
  milestone M2. Expect small fixes there.

## Known gaps

- `recent[].messageId` is empty for mail announced by `MailFolderCache`
  (the signal carries uid, sender and subject only); it is filled for
  `InjectLocalMessage`.
- The forwarder does not relay `org.gtk.Actions.Changed` signals; a remote
  started from the packaged binary only needs one-shot calls.
- Sound has no do-not-disturb check (PLAN §8.M): it follows `notify-sound`.
- `contacts_open.sh` checks the window title only under Hyprland;
  `myday_local_cal.sh` asserts the data path (our EDS serves today's event
  and the mail window opened the calendar) and leaves the visual check of the
  column to S7 (screenshot when `grim` is present).
- `image_domain.sh` points both the EDS proxy source and the session proxy
  (GSettings + `http_proxy`) at the logging proxy; which one WebKit's network
  process honours is confirmed at M2.
