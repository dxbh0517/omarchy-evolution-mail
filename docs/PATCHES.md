# Patches

Owned by slice S2. The plugin builds Evolution 3.62.2 from the release
tarball pinned in `upstream/lock.json` and applies a small patch series on
top. Patches only add generic hooks and layout options to upstream files;
policy and Omarchy-specific behaviour live in the out-of-tree module
`modules/dxbh-omarchy/` (S3). Source: PLAN.md §2 "Patch series v1", §6
"Patch layout", §8.H.

## Layout

```
patches/evolution/series                 patch file names, in order ('#' = comment)
patches/evolution/NNNN-slug.patch        git format-patch output
patches/evolution-data-server/series     empty in v1
patches/evolution-ews/series             empty in v1
scripts/dev/patches-lib.sh               shared helpers (sourced)
scripts/dev/patches-import               pristine tarball + series -> working tree
scripts/dev/patches-export               working tree -> patches/<component>/
scripts/dev/patches-check                series applies to the pristine tarball
scripts/dev/patches-rebase               move the series to a new release
```

Patches are applied with `git apply --index`, in `series` order, to a scratch
git repo unpacked from the sha256-verified tarball. Not quilt, and never a
live git checkout, so `make patches-check` tests exactly what the bootstrap
(S1, `evolution-mail-ctl patch`) does.

Every patch message ends with these trailers:

```
Upstream-Status: Pending | Inappropriate [reason] | Submitted [url] | Accepted
Covers: <PLAN.md / DESIGN.md / CONTRACT items it implements>
Patch-Name: <slug used for the file name>
```

`patches-check` fails a patch without `Upstream-Status:` or `Covers:`.

**Size budget:** each patch changes at most 400 lines in upstream files (files in the pristine tarball; files our patches add are exempt)
(added + removed, `git apply --numstat`). `patches-export` fails when a
patch is over (`DXP_MAX_LINES` overrides). New logic goes into the module.

## Workflow

```bash
# 1. Working tree: ~/.cache/dxbh-evolution-mail/dev/evolution-3.62.2
scripts/dev/patches-import [--component evolution] [--force]

# 2. Edit there; one commit per patch. `git commit --amend`, `git rebase`
#    (non-interactive, e.g. --exec or fixup! + --autosquash) as usual.
#    Give new commits a "Patch-Name: slug" trailer.

# 3. Regenerate patches/evolution/*.patch and series
scripts/dev/patches-export

# 4. Verify against the pristine tarball
make patches-check            # or scripts/dev/patches-check --component evolution
```

Export is reproducible: zero commit ids, full blob ids, no signature, fixed
identity (`dxbh evolution-mail <noreply@dxbh.invalid>`), committer date =
author date. `import` followed by `export` with no edits is byte-identical,
which matters because patch bytes feed the prefix `lockhash` (§8.E).

### Rebasing onto a new release

```bash
scripts/dev/patches-rebase --dry-run --url <new tarball url> --sha256 <sum>
scripts/dev/patches-rebase --url <new tarball url> --sha256 <sum>
# then: update upstream/lock.json (url, sha256, git_tag, git_commit),
#       scripts/dev/patches-export --dir ~/.cache/dxbh-evolution-mail/dev/evolution-<new>
#       make patches-check
```

The rebase builds old pristine + series and the new pristine as sibling
commits, then runs `git rebase --onto upstream/<new> upstream/<old>`, so
conflicts get a real three-way merge. `--dry-run` reports `clean` or
`CONFLICT` per patch and changes nothing. Checked on 2026-11-29: all eleven
patches apply cleanly to 3.62.1 as well as 3.62.2.

The `upstream/evolution` submodule (S0, `update = none`) is only for reading
upstream history; the scripts never use it.

## Series v1 (`patches/evolution/`)

Lines = added + removed in upstream files.

| # | Patch | Lines | Files | Upstream-Status |
|---|---|---:|---|---|
| 0001 | `shell-derive-prgname-from-application-id` | 7 | `src/shell/main.c` | Pending |
| 0002 | `shell-keep-running-on-close-property-and-background-flag` | 129 | `src/shell/e-shell.[ch]` | Pending |
| 0003 | `mail-folder-uri-select-uid` | 180 | `src/modules/mail/e-mail-shell-backend.c` | Pending |
| 0004 | `mail-unified-all-inboxes-all-sent` | 125 | `mail-vfolder.[ch]`, `em-folder-tree-model.c`, mail schema | Inappropriate |
| 0005 | `mail-sidebar-sections-and-icon-rail` | 317 | `e-shell-switcher.[ch]`, `e-shell-view.c`, `em-folder-tree.[ch]`, `e-mail-shell-sidebar.c`, shell + mail schema | Inappropriate |
| 0006 | `message-list-three-line-rows-unread-margin` | 106 | `message-list.c`, mail schema | Inappropriate |
| 0007 | `mail-paned-view-responsive-collapse` | 169 | `e-mail-paned-view.[ch]`, mail schema | Pending |
| 0008 | `mail-display-allow-domain-action` | 187 | `e-mail-remote-content.[ch]`, `e-mail-remote-content-popover.c` | Pending |
| 0009 | `reader-compact-header` | 183 | `e-mail-formatter-enums.h`, `e-mail-formatter-headers.c`, `e-mail-request.c`, `e-mail-display.[ch]`, `e-mail-paned-view.c`, mail schema | Inappropriate |
| 0010 | `mail-view-my-day-column` | 63 | `e-mail-shell-content.c`, mail schema | Inappropriate |
| 0011 | `widget-names-and-style-classes-for-theming` | 170 | `e-misc-utils.[ch]`, `e-cell-text.[ch]`, `e-cell-toggle.[ch]`, `message-list.c`, `em-folder-tree.c`, `e-mail-paned-view.c`, `e-mail-remote-content-popover.c`, `e-mail-shell-content.c`, `e-mail-shell-sidebar.c`, `e-shell-switcher.c` | Pending |

### What each patch does

1. **prgname.** `g_set_prgname (APPLICATION_ID)` instead of the hard-coded
   `org.gnome.Evolution`, so `-DOVERRIDE_APPLICATION_ID=org.dxbh.EvolutionMail`
   pairs the Wayland app-id with our desktop file and icon.
2. **keep-running.** `EShell:keep-running` (+ `e_shell_{get,set}_keep_running`):
   while TRUE the app holds itself and closing the last visible shell window
   hides it; activation presents it again; explicit quits still quit.
   `--background` starts the primary instance with no window and
   keep-running on. The shell sets no policy.
3. **`folder:URI?uid=N`.** The existing `folder:` URI handler accepts a `uid`
   query parameter and selects that message once the folder's list is built
   (immediately if already shown; gives up after 60 s; no fallback message).
   `evolution 'folder://<store-uid>/<folder>?uid=<uid>'` opens one message.
4. **All Inboxes / All Sent.** Key `unified-mailboxes` (default true) creates
   two search folders with no conditions and feeds every Inbox / Sent folder
   into them as `MailFolderCache` reports it. Names are the stable,
   untranslated `MAIL_VFOLDER_UNIFIED_INBOXES` / `_SENT`
   (`mail_vfolder_is_unified_name()`). The Search Folders store sorts first.
5. **Rail + sections.** `EShellSwitcher:rail` (key `org.gnome.evolution.shell
   buttons-rail`, default true): one icon-only column at the leading edge of
   the side bar. `EMFolderTree:sectioned` (key `side-bar-sections`, default
   true): accounts render as small semibold section titles; unread counts
   move to a right-aligned cell.
6. **Three-line rows.** Key `message-list-three-line` (default true; read when
   the list is built): in the vertical layout each row is
   `[dot] sender … [clip] date` / subject / one-line preview. Unread is a dot
   in a fixed leading margin (`dx-mail-unread-symbolic` if the theme has it,
   else `mail-unread-symbolic`). `e-cell-vbox` is used as is.
7. **Responsive collapse.** `EMailPanedView:collapse-width` (key
   `paned-collapse-width`, default 760 px, 0 = off): below it a side-by-side
   layout shows stacked; back to side by side 48 px above it. Only the paned
   orientation changes, never the saved layout; done in an idle.
8. **Allow domain.** `e_mail_remote_content_has_site()` also matches parent
   domains down to two labels (`example.com` covers `cdn.example.com`, never a
   bare TLD), and flushes its per-host cache on add/remove.
   `e_mail_remote_content_dup_site_domain()` maps a host to its registrable
   domain via the public suffix list (`soup_tld_get_base_domain`);
   `e_mail_remote_content_set_domain_func()` lets the module replace it. The
   blocked-content popover gets an "Always load from ‹domain›" button (one
   domain) or menu items (several).
9. **Compact reader header.** Key `reader-compact-header` (default true): a GTK
   header above the preview (subject; "Sender · Date"), plus
   `E_MAIL_FORMATTER_HEADER_FLAG_COMPACT` / `e_mail_display_set_headers_compact()`
   so the in-page one-line short headers are left out. Full headers stay
   behind the expand button.
10. **My Day.** Key `to-do-bar-my-day` (default true; read when the mail view is
    built): the To Do Bar sits in a column titled "My Day" at the far right
    and lists today only; `to-do-bar-show-n-days` is ignored, not overwritten.
11. **Names and classes.** See the next section.

### Hooks the module (S3) uses

| Hook | From | Module use |
|---|---|---|
| `EShell:keep-running`, `--background` | 0002 | bind to GSettings `keep-running`; unit starts `evolution-mail --background` |
| `folder:URI?uid=N` via `e_shell_handle_uris()` | 0003 | `open-message (ss)` action, Bridge `OpenMessage`, notification default action |
| `e_mail_remote_content_add_site()` / `_has_site()` (subdomain aware) | 0008 | debug `AllowSite` / `IsSiteAllowed`; `image_domain.sh` (§8.P3) |
| `e_mail_remote_content_set_domain_func()` | 0008 | optional: `remote-domain.c` |
| `EShellSwitcher:rail`, `EMFolderTree:sectioned`, `EMailPanedView:collapse-width` | 0005, 0007 | plain properties; GSettings keys already bound, module may override |
| widget names / `.dx-*` classes | 0011 | `theme.c` CSS providers; module adds `.dx-density-*` to the toplevel and `.dx-status-ok` to its own status labels |

New GSettings keys (all in upstream schemas, so they compile into the
prefix): `org.gnome.evolution.shell buttons-rail`; `org.gnome.evolution.mail
unified-mailboxes`, `side-bar-sections`, `message-list-three-line`,
`paned-collapse-width`, `reader-compact-header`, `to-do-bar-my-day`.

## Style hooks (patch 0011)

Matches `docs/DESIGN.md` "Style hooks" (S4, commit c6ee22c). Widgets get the
class and, where useful, the same string as widget name (`#dx-…`).

| Class | Widget | Added by |
|---|---|---|
| `.dx-rail` | `EShellSwitcher` while `rail` is TRUE (name `dx-shell-switcher` always) | 0011 on 0005 |
| `.dx-sidebar` | `EMailShellSidebar` (contains the folder `treeview.view`) | 0011 |
| `.dx-sidebar-section` | colour of account rows when sectioned | 0011 on 0005, via style-class colour |
| `.dx-sidebar-count` | colour of the right-aligned unread count (`:selected` honoured) | 0011 on 0005, via style-class colour |
| `.dx-message-list` | scrolled window around the message list | 0011 |
| `.dx-row-secondary` | date, attachment icon and preview line of three-line rows | 0011 on 0006, via `e_cell_text/toggle_set_style_class` |
| `.dx-unread-dot` | unread margin icon (symbolic, recoloured with the class colour) | 0011 on 0006 |
| `.dx-flag` | flag column icon (recoloured when symbolic) | 0011 |
| `.dx-reader` | preview area (`EAttachmentBar`) | 0011 |
| `.dx-reader-header`, `.dx-reader-subject`, `.dx-reader-meta` | compact header box and its labels | 0011 on 0009 |
| `.dx-remote-content-bar` | blocked remote content popover (its allow button is `#dx-allow-domain-button`) | 0011 on 0008 |
| `.dx-myday`, `.dx-myday-title` | My Day column and title | 0011 on 0010 |
| `.dx-density-compact`, `.dx-density-comfortable` | toplevel window | module at run time (no patch needed) |
| `.dx-status-ok` | module's own status labels | module (no patch needed) |

"Via style-class colour" means the part has no CSS node of its own (a cell
renderer or `ECell`). `e_utils_get_style_class_color()` saves the widget's
style context, adds the class, reads `color`, and restores it. So
`.dx-sidebar .dx-sidebar-count { color: … }` works, but box properties
(padding, font-size, background) on those classes do not apply. Per-row
colours (labels, follow-up) and the selection colour still win.

## Known gaps

- **Not compiled yet.** This machine has no EDS 3.62 development files (the
  old prefix was torn down), so the series is checked for applying, not for
  building. First compile is at milestone M1/M2 (S1 builds EDS into the
  prefix, then the patched Evolution). Expect small fixes there.
- **`.dx-myday-time`** is not applied: the To Do Bar's times are cells in
  `EToDoPane`'s tree view, which the series does not touch. The theme still
  colours them through the tree view.
- **Box-model CSS on renderer classes** (`.dx-sidebar-section` padding,
  font-size; `.dx-unread-dot` min-size, border-radius) has no effect; size and
  weight come from 0005/0006 code.
- **Translations:** new UI strings ("My Day", "Always load from %s", …) have
  no `po/` updates. The unified search folder names are deliberately
  untranslated identifiers.
- **Restart-only keys:** `message-list-three-line` and `to-do-bar-my-day` take
  effect for views built after the change.
- **All Inboxes / All Sent** pick up a folder when `MailFolderCache` reports it
  available after the vfolder context loads; a store that loaded earlier is
  added on the next start (sources are saved).
