# Evolution Mail for Omarchy

![Evolution Mail for Omarchy: inbox with category tabs, Bundles and a message open](preview.png)

`io.github.dxbh0517.evolution-mail` is an Omarchy shell plugin. It builds a patched GNOME
Evolution 3.62.2 stack (Evolution, Evolution Data Server and Evolution EWS, all
at 3.62.2) into your home folder and adds:

- a modern mail layout: All Inboxes, category tabs (Primary, Transactions,
  Updates, Promotions) with Bundles, three-line rows with avatars, a clean
  reader with quick reply, a top bar with search, and a My Day column;
- its own themes: `daylight`, `nightfall`, `harbor`, `ink-bone` and `signal`,
  plus `auto` to follow the system light/dark setting, with the Omarchy accent;
- a **Mail** bar widget with an unread count, a sound on new mail and
  click-through to the message.

Nothing is installed into `/usr`, and packaged Evolution's own files are not
touched. While the plugin is active, though, its build takes over the
Evolution launcher and the Evolution Data Server user services in your home
folder (see *Files in your home* below); removing the plugin hands them back.

## Install

```sh
omarchy plugin add https://github.com/dxbh0517/omarchy-evolution-mail --enable
```

This clones the plugin into
`~/.config/omarchy/plugins/io.github.dxbh0517.evolution-mail/` and adds the
**Mail** widget to the right of the bar. Then follow *First run* below.

## Dependencies

- Omarchy 4.5 or newer (`omarchy-shell`, `omarchy pkg`).
- Build tools and libraries for Evolution 3.62.2. `evolution-mail-ctl doctor`
  lists what is missing; setup installs it with `omarchy pkg add`:
  `cmake ninja gcc gperf pkgconf gettext glib2 glib2-devel git jq curl xz libical libsoup3
  json-glib libsecret nss sqlite libxml2 krb5 gtk3 libcanberra libldap
  webkit2gtk-4.1 gspell gnome-autoar gnome-desktop gsettings-desktop-schemas
  shared-mime-info libnotify gcr cmark libytnef libmspack`.
  With `--with-tests` also `uhttpmock shellcheck`.
- About 1.1 GB of disk (sources ~290 MB, build tree ~650 MB, installed build
  ~160 MB), and 10–20 minutes for the first build. Activating a new build
  removes older ones, keeping the active and the previous build and any
  build Evolution is still running from.

## First run

1. Click the **Mail** icon in the bar and choose **Set up Mail**.
2. A floating terminal opens and runs `evolution-mail-ctl bootstrap`. It may
   ask for `sudo` to install missing build dependencies through `omarchy pkg add`.
3. The bootstrap downloads the three 3.62.2 tarballs, checks them against the
   sha256 values pinned in [`upstream/lock.json`](upstream/lock.json), applies
   the patch series, and builds everything into
   `~/.local/opt/dxbh-evolution-mail/`. Downloads are capped at 64 MiB per
   archive and 30 minutes in total, and a stalled transfer is aborted after
   60 seconds; partial files are removed.
4. When it finishes, open Mail from the bar or run `evolution-mail`, then add
   your accounts in Evolution as usual.

If the Evolution Data Server user units are masked, setup stops and shows which
ones; nothing is unmasked without your explicit confirmation.

## Files in your home

Activation writes these user-level overrides, which take precedence over the
packaged Evolution while the plugin is active:

- `~/.local/share/applications/org.gnome.Evolution.desktop`
- `~/.config/systemd/user/evolution-*.service` (plus a `dxbh-evolution-mail.conf`
  drop-in for each)
- `~/.local/share/dbus-1/services/org.gnome.evolution.dataserver.*.service`

If you already have your own file at one of these paths, it is not
overwritten: it is moved to `~/.local/state/dxbh-evolution-mail-backup/`
(the setup log names each one) and put back when the plugin is removed. The
same goes for a file of ours that you edited: the next activation sets your
edit aside instead of overwriting it.
Restoring never overwrites anything: if the original name is taken again it
goes next to it as `<name>.orig-before-dxbh-evolution-mail`, and if that is
taken too it stays in the backup folder, which removal then keeps.

## Usage

- **Bar widget:** left click toggles the Mail panel (recent unread, Compose,
  Check Mail, Open Mail); middle click checks mail; right click opens Mail.
  On a vertical bar the unread count becomes a dot.
- **App:** `evolution-mail` (or the Mail icon in the app launcher). Category
  tabs filter the inbox; hovering a message shows read and flag buttons;
  **Load images** under the date loads blocked images once or always for a
  sender or domain.
- **Settings:** the panel's settings page picks the theme, accent and fonts.
- **CLI:** `evolution-mail-ctl status | doctor | build | activate | rollback | teardown`
  (`evolution-mail-ctl --help` lists everything).

## Privacy

Mail, contacts, calendars and credentials stay in Evolution's own storage and
your keyring. The bar only reads unread counts (and, if you turn on
`bar-show-preview`, sender and subject of up to five recent messages) from a
private runtime file. Remote images stay blocked until you allow a sender or
domain. Details: `docs/PRIVACY.md`.

## Update

```sh
omarchy plugin update io.github.dxbh0517.evolution-mail
```

This fetches and fast-forward merges the plugin folder in place; nothing is
rebuilt on its own. If the update changed the pinned upstream sources
([`upstream/lock.json`](upstream/lock.json)), the doctor reports a **rebuild
available** and the Mail panel offers it — or run:

```sh
evolution-mail-ctl bootstrap   # deps check → fetch → patch → build → activate
```

Activating a new build keeps the previous one, so if the new build misbehaves
you can go back with `evolution-mail-ctl rollback`. Your mail, accounts and
settings live in Evolution's own storage and are untouched by updates.

## Remove

```sh
omarchy plugin remove io.github.dxbh0517.evolution-mail
```

Removing the plugin folder triggers a self-contained reaper that stops our
services and deletes every file the plugin recorded in its install inventory,
except files you edited since install, which are kept. A kept unit or D-Bus
file that would still start the removed build is renamed to
`*.disabled-by-dxbh-evolution-mail`.

**Removed:** the build prefix `~/.local/opt/dxbh-evolution-mail/`, the sources
in `~/.local/src/dxbh-evolution-mail/`, the build tree in
`~/.cache/dxbh-evolution-mail/`, the `~/.local/bin/evolution-mail` wrapper, our
desktop file, icon, D-Bus service files and user units (any file of yours that
they replaced is put back first), the state folder
`~/.local/state/dxbh-evolution-mail/`, and the dconf path
`/org/dxbh/evolution-mail/`.

**Kept:** your mail, contacts and calendar data (`~/.config/evolution`,
`~/.local/share/evolution`, `~/.cache/evolution`), the keyring, and
`/org/gnome/evolution/*` settings.

To tear down by hand without removing the plugin:
`evolution-mail-ctl teardown --yes`. To go back to the previous build:
`evolution-mail-ctl rollback`.

## License

`MIT AND LGPL-2.1-or-later`, declared per path in [REUSE.toml](REUSE.toml).
QML, scripts and data: MIT ([LICENSE](LICENSE)).
The Evolution module and the patch series: LGPL-2.1-or-later
([COPYING.LGPL](COPYING.LGPL), full text in
[LICENSES/LGPL-2.1-or-later.txt](LICENSES/LGPL-2.1-or-later.txt)).
