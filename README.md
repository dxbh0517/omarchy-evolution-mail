# Evolution Mail for Omarchy

`dxbh.evolution-mail` is an Omarchy shell plugin. It builds a patched GNOME
Evolution 3.62.2 stack (Evolution, Evolution Data Server and Evolution EWS, all
at 3.62.2) into your home folder and adds:

- an Apple Mail–style layout (All Inboxes, All Sent, icon rail, three-line
  message rows, a compact reader and a My Day column);
- its own themes: `daylight`, `nightfall`, `graphite` and `sandstone`, plus
  `auto` to follow the system light/dark setting, with the Omarchy accent;
- a **Mail** bar widget with an unread badge, a sound on new mail and
  click-through to the message.

Nothing is installed into `/usr`. Packaged Evolution, if present, is left alone.

> Status: early development. The bar widget is a placeholder until the
> bootstrap and module land. There is no `preview.png` yet; it will be a real
> bar and panel screenshot, added once the integrated build runs.

## Install

```sh
omarchy plugin add https://github.com/dxbh0517/omarchy-evolution-mail --enable
```

## First run

1. Click the **Mail** icon in the bar and choose **Set up Mail**.
2. A floating terminal opens and runs `evolution-mail-ctl bootstrap`. It may
   ask for `sudo` to install missing build dependencies through `omarchy pkg add`.
3. The bootstrap downloads the three 3.62.2 tarballs, checks them against the
   sha256 values pinned in [`upstream/lock.json`](upstream/lock.json), applies
   the patch series, and builds everything into
   `~/.local/opt/dxbh-evolution-mail/`.
4. When it finishes, open Mail from the bar or run `evolution-mail`, then add
   your accounts in Evolution as usual.

If the Evolution Data Server user units are masked, setup stops and shows which
ones; nothing is unmasked without your explicit confirmation.

## Privacy

Mail, contacts, calendars and credentials stay in Evolution's own storage and
your keyring. The bar only reads unread counts (and, if you turn on
`bar-show-preview`, sender and subject of up to five recent messages) from a
private runtime file. Remote images stay blocked until you allow a sender or
domain. Details: `docs/PRIVACY.md`.

## Remove

```sh
omarchy plugin remove dxbh.evolution-mail
```

Removing the plugin folder triggers a self-contained reaper that stops our
services and deletes every file the plugin recorded in its install inventory.

**Removed:** the build prefix `~/.local/opt/dxbh-evolution-mail/`, the sources
in `~/.local/src/dxbh-evolution-mail/`, the build tree in
`~/.cache/dxbh-evolution-mail/`, the `~/.local/bin/evolution-mail` wrapper, our
desktop file, icon, D-Bus service files and user units, the state folder
`~/.local/state/dxbh-evolution-mail/`, and the dconf path
`/org/dxbh/evolution-mail/`.

**Kept:** your mail, contacts and calendar data (`~/.config/evolution`,
`~/.local/share/evolution`, `~/.cache/evolution`), the keyring, and
`/org/gnome/evolution/*` settings.

To tear down by hand without removing the plugin:
`evolution-mail-ctl teardown --yes`. To go back to the previous build:
`evolution-mail-ctl rollback`.

## License

QML, scripts and data: MIT ([LICENSE](LICENSE)). The Evolution module and the
patch series: LGPL-2.1-or-later ([COPYING.LGPL](COPYING.LGPL)).
