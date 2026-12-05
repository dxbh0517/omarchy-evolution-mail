# Privacy

`io.github.dxbh0517.evolution-mail` is a local build of GNOME Evolution plus a bar widget.
It has no telemetry, no analytics and no server of its own. This page lists
everything the plugin reads, writes and sends, and what it leaves alone.

## Where your mail lives

Mail, contacts, calendars and account settings stay in Evolution's own
storage, exactly as with a packaged Evolution:

- `~/.config/evolution/`, `~/.local/share/evolution/`, `~/.cache/evolution/`
- passwords and OAuth tokens in your keyring (libsecret / GNOME Keyring)
- Evolution's own settings under dconf `/org/gnome/evolution/`

The plugin never copies these anywhere, and removing the plugin never deletes
them.

## What the bar can see

The bar does not open your mailbox. It reads one file that Evolution Mail
writes: `$XDG_RUNTIME_DIR/dxbh-evolution-mail/state.json`.

- It lives in the per-user runtime directory (a tmpfs cleared at logout),
  with mode `0600`, and is replaced atomically.
- By default it holds only whether the app is running, its PID, a timestamp,
  the total unread count and an unread count and display name per account.
- **Sender and subject** of up to five recent unread messages are added
  only when you turn on **Show preview in the bar** (`bar-show-preview`).
  With it off, `recent` is always empty and nothing about individual
  messages leaves the Evolution process.
- No message bodies, addresses beyond the sender shown in the preview,
  attachments or credentials are ever written to it.

The Omarchy shell's own IPC target (`dxbh-evolution-mail`) answers only with
the badge text, install state, theme name and a status summary.

## Network access

| What | When | To |
|---|---|---|
| Upstream source tarballs | Setup and rebuild only | `download.gnome.org` over HTTPS, checked against the sha256 in `upstream/lock.json` |
| Build dependencies | Setup, only if missing | Arch repositories through `omarchy pkg add` (asks for `sudo`) |
| Your mail accounts | While Evolution Mail runs | The servers you configure (IMAP/SMTP, Google, Microsoft 365, EWS) |

Nothing else. The bar widget and the control script make no network
requests of their own outside setup.

**OAuth.** Google and Microsoft 365 sign-in use the default client IDs that
ship with upstream Evolution Data Server and Evolution EWS. No client secrets
are kept in this repository. Google may warn about the app on first sign-in,
and some Microsoft 365 tenants need admin consent.

## Remote content in messages

Remote images stay blocked, as in upstream Evolution. Loading them is a
choice per message, per sender or per domain. **Always load from ‹domain›**
(patch 0008) adds the sender's registrable domain to Evolution's existing
allowlist in `~/.config/evolution/mail/remote-content.db`, so images from
subdomains of that site load too. You can review and remove entries in
Evolution's preferences. A remote image can tell the sender when you opened a
message; only allow domains you trust.

## Notifications

New-mail notifications show sender and subject through the desktop
notification service, like any mail client. The sound follows the
`notify-sound` setting. In v1 the module does not see Omarchy's Do Not
Disturb, so turn the sound off in Mail settings if you need silence.

## Files outside the plugin folder

Everything the plugin writes outside its own folder is listed in
`~/.local/state/dxbh-evolution-mail/install.json` (files with a sha256) and
removed on teardown: the build prefix, sources and build tree, the
`~/.local/bin/evolution-mail` wrapper, desktop file, icon, D-Bus service files,
user units, the state folder and the dconf path `/org/dxbh/evolution-mail/`.
A file you edited after install is kept. Your own files that activation set
aside are put back from `~/.local/state/dxbh-evolution-mail-backup/`; any that
cannot be put back without overwriting something stay there (see README →
*Files in your home*).
None of these contain mail. See README → *Remove* for the full list of what
is removed and what is kept.

## Tests and fixtures

Tests never touch real mail. `scripts/test-session` runs them with a
temporary `HOME`, a keyfile GSettings backend and a private D-Bus session.
Account fixtures use `.invalid` hosts, and integration tests assert that
the Outbox stays empty. Screenshots in `docs/screenshots/` use synthetic
data only.
