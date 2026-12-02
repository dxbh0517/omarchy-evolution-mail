# Design

Owned by slice S4. This file defines the theme tokens, the style hooks that
`base.css` targets, and the acceptance criteria that S7 records pass/fail
against (screenshots in `docs/screenshots/`, synthetic data only). A design
review (Impeccable critique or council design pass) is required before S7
sign-off.

## Principles

- **Apple Mail–inspired, not a copy.** A quiet icon rail, a sectioned mailbox
  sidebar, a three-line message list and a reader with a compact header. Our
  own palettes, icons and spacing; no Apple assets or marks.
- **Flat, layered surfaces.** GTK 3 has no backdrop blur (PLAN risk 9), so
  depth comes from slightly different surface tones and 1px separators. No
  gradients anywhere, and no purple-to-blue washes.
- **Tokens only.** `data/themes/base.css` holds every rule and refers only to
  `@dx_*` colour tokens. Each theme file is `@define-color` lines only.
  `tests/css/run` enforces both.
- **System fonts.** The UI follows the fontconfig sans (or `ui-font`), mail
  bodies and code use `mono-font` / `omarchy-mono-font`. No font files ship.
- **Accessible by default.** WCAG 2.x AA for all text pairs (4.5:1) and
  controls (3:1) in every theme, keyboard focus always visible, motion
  optional.

## Themes

| Theme | Kind | Character | View | Text | Accent |
|---|---|---|---|---|---|
| `daylight` | light | Clear Day. Cool greys, system blue. | `#ffffff` | `#1d1d1f` | `#0068d6` |
| `nightfall` | dark | Night Desk. Layered charcoal, soft blue. | `#18181b` | `#f5f5f7` | `#2a72e0` |
| `harbor` | light | Mist blue-grey, teal accent. | `#fbfcfd` | `#15252b` | `#0f7a72` |
| `ink-bone` | light | Warm paper, ink charcoal, amber unread. | `#faf8f5` | `#1f1b16` | `#2f3b48` |
| `signal` | dark | Near-black graphite, silver chrome, amber unread. | `#171717` | `#fafafa` | `#e8e8e8` |

`auto` is not a palette: it picks `daylight` or `nightfall` from
`omarchy-color-scheme` (CONTRACT, GSettings `theme`). Former `graphite`
maps to `signal`; former `sandstone` maps to `ink-bone`.

### Load order and accent

`modules/dxbh-omarchy/theme.c` (S3) loads, at `GTK_STYLE_PROVIDER_PRIORITY_APPLICATION`:

1. `data/themes/<theme>.css` — palette.
2. `data/themes/base.css` — rules.
3. An accent provider at priority + 1 that redefines `dx_accent`,
   `dx_on_accent`, `dx_focus_ring` and `dx_unread` from `accent-source`
   (`omarchy` → `omarchy-accent`, `custom` → `accent-custom`).
   `dx_on_accent` is `#000000` or `#ffffff`, whichever has the higher WCAG
   contrast on the accent. When the accent itself is under 3:1 against
   `dx_view_bg`, `dx_focus_ring` and `dx_unread` keep the theme's values.

Each theme file also carries a default for those four tokens, so the theme
renders correctly without the accent provider.

A fourth provider, the named-colour bridge (constant CSS in
`core/dx-theme.c`), maps GTK's `theme_base_color`, `theme_text_color`,
`theme_selected_bg_color` and the other `theme_*` names onto our tokens.
Evolution's canvas widgets (message list, calendar, My Day) and the mail
preview's injected CSS read colours with `gtk_style_context_lookup_color()`,
not CSS selectors, so without the bridge they keep the desktop's
Adwaita-dark colours under a light palette. The preview also uses
`theme_base_color` against `theme_fg_color` to choose its light or dark
color scheme. The module also sets `gtk-theme-name` to `Adwaita` or
`Adwaita-dark`, following the luminance of the palette's `dx_view_bg`, so
stock widgets land on the same side.

### Reduced motion

GTK 3 CSS has no `@media (prefers-reduced-motion)`. `base.css` animates only
colour, for 120 ms. When `gtk-enable-animations` is false (GNOME "Reduce
animation", or `gsettings set org.gnome.desktop.interface enable-animations
false`), GTK disables every CSS transition, so nothing in the themes moves.

### Keyboard focus

GTK 3.24 supports `:focus-visible`. `base.css` removes the default dotted
outline on `:focus` and draws a 2px `dx_focus_ring` outline on
`:focus-visible`, so the ring appears for keyboard navigation and not for
pointer clicks. The focus ring is at least 3:1 against every pane it can sit
on.

## Tokens

The first column is parsed by `tests/css/run`: every theme must define exactly
these tokens, and `base.css` may use only these. Rows marked *accent* can be
overridden at runtime by the accent provider.

| Token | Role | Contrast rule |
|---|---|---|
| `dx_window_bg` | Window, header bar, notebook header | — |
| `dx_view_bg` | Message list, reader, text views | — |
| `dx_sidebar_bg` | Mailbox sidebar, My Day column | — |
| `dx_rail_bg` | Icon rail (Mail / Calendar / Contacts / Tasks) | — |
| `dx_raised_bg` | Entries, popovers, menus, remote-content bar | — |
| `dx_hover_bg` | Pointer hover on rows and buttons | — |
| `dx_selected_bg` | Selection while the list is not focused, checked buttons | — |
| `dx_text` | Primary text | ≥ 4.5 on every surface above |
| `dx_text_secondary` | Dates, previews, counts, section titles | ≥ 4.5 on every surface above |
| `dx_selected_fg` | Text on `dx_selected_bg` | ≥ 4.5 |
| `dx_link` | Links in UI labels | ≥ 4.5 on `dx_view_bg` |
| `dx_border` | Entry, popover, check and switch borders | decorative |
| `dx_separator` | Pane dividers and hairlines | decorative |
| `dx_accent` | *accent* — focused selection, default buttons, checked controls | ≥ 3 on view, sidebar, rail |
| `dx_on_accent` | *accent* — text on `dx_accent` | ≥ 4.5; the higher of black/white |
| `dx_focus_ring` | *accent* — `:focus-visible` outline | ≥ 3 on view, sidebar, raised |
| `dx_unread` | *accent* — unread dot in the message list | ≥ 3 on `dx_view_bg` |
| `dx_danger` | Error text, destructive buttons, error infobar | ≥ 4.5 on `dx_view_bg` |
| `dx_on_danger` | Text on `dx_danger` | ≥ 4.5 |
| `dx_warning` | Warning infobar text | ≥ 4.5 on `dx_raised_bg` |
| `dx_success` | Status text (sent, connected) | ≥ 4.5 on `dx_view_bg` |
| `dx_flag` | Flag glyph in the message list | ≥ 3 on `dx_view_bg` |
| `dx_tooltip_bg` | Tooltip surface (inverted) | — |
| `dx_tooltip_fg` | Tooltip text | ≥ 4.5 on `dx_tooltip_bg` |
| `dx_scrollbar` | Overlay scrollbar slider | decorative |
| `dx_shadow` | Popover / menu shadow (may be translucent) | — |

All tokens that take part in a contrast rule are opaque `#rrggbb`.

## Style hooks

Patch `0011-widget-names-and-style-classes-for-theming` (S2) adds these
style classes; patches 0005–0010 add the widgets they sit on. `base.css`
targets them plus stock GTK nodes (`headerbar`, `treeview.view`, `entry`,
`button`, `popover`, `menu`, `tooltip`, `infobar`, `notebook`,
`scrollbar`, `check`, `radio`, `switch`).

| Class | Widget | Patch |
|---|---|---|
| `.dx-rail` | Shell switcher turned icon rail | 0005 |
| `.dx-sidebar`, `.dx-sidebar-section`, `.dx-sidebar-count` | Mail shell sidebar, its section titles and unread counts | 0005 |
| `.dx-message-list`, `.dx-row-secondary`, `.dx-unread-dot`, `.dx-flag` | Message list and its three-line row parts | 0006 |
| `.dx-reader`, `.dx-reader-header`, `.dx-reader-subject`, `.dx-reader-meta` | Reader pane and compact header | 0009 |
| `.dx-remote-content-bar` | "Always load from ‹domain›" bar | 0008 |
| `.dx-reply-bar`, `.dx-reply-button`, `.dx-reply-menu-button` | "Reply ▾" under the message (main view and message window) | 0017 |
| `.dx-myday`, `.dx-myday-title`, `.dx-myday-time` | My Day column; rows without list colour fills (0018) | 0010, 0018 |
| `.dx-density-compact`, `.dx-density-comfortable` | Toplevel window, from GSettings `density` (set by the module) | 0011 |
| `.dx-status-ok` | Status labels | 0011 |

## Icons

- `data/icons/org.dxbh.EvolutionMail.svg` — app icon: a flat white envelope
  on a blue rounded tile with an amber unread dot. Original artwork.
  Installed to `~/.local/share/icons/hicolor/scalable/apps/`.
- `data/icons/symbolic/*-symbolic.svg` — 16px, single-colour `#2e3436`
  (recoloured by GTK): `org.dxbh.EvolutionMail` (envelope),
  `dx-mail-unread`, `dx-mail-compose`, `dx-mail-check`, `dx-mailbox-inbox`,
  `dx-mail-flag`. Installed to `hicolor/symbolic/apps/`.

## Acceptance criteria

S7 records each row as pass/fail with a screenshot path. Use synthetic
accounts and messages only (`tests/fixtures/eml/`).

### A. Layout: Apple Mail three-pane + rail

| # | Criterion |
|---|---|
| A1 | Left to right: icon rail, mailbox sidebar, message list, reader. My Day column, when enabled, sits at the far right. |
| A2 | The rail shows Mail, Calendar, Contacts and Tasks as icons; the active one uses `dx_selected_bg` with the icon in `dx_accent`. |
| A3 | The sidebar groups mailboxes under section titles (`.dx-sidebar-section`) with right-aligned unread counts. |
| A4 | Message rows show three lines (sender + date, subject, preview); unread rows carry a `dx_unread` dot in the leading margin. |
| A5 | The reader shows a compact header (subject, sender, date) above the body, separated by one hairline. |
| A6 | At narrow widths the panes collapse per patch 0007 without clipped text or a horizontal scrollbar in the list. |
| A7 | No gradients, no texture, no drop shadows on panes; only popovers and menus cast a shadow. |

### B. Each theme in its mode

For each of `daylight`, `nightfall`, `harbor`, `ink-bone`, `signal`:

| # | Criterion |
|---|---|
| B1 | `evolution-mail-ctl prefs set theme <name>` restyles the running window without a restart; `Bridge.ActiveTheme` reports `<name>`. |
| B2 | Light themes (`daylight`, `sandstone`) and dark themes (`nightfall`, `graphite`) have matching window, list, reader, menus, tooltips and dialogs: no light dialog inside a dark theme or the reverse. |
| B3 | Focused selection uses the accent with `dx_on_accent` text; unfocused selection uses `dx_selected_bg`. |
| B4 | With `accent-source=custom` and a very light and a very dark custom accent, text on the accent stays readable (black/white rule). |
| B5 | `theme=auto` follows `omarchy-color-scheme`: `prefer-dark` → `nightfall`, otherwise `daylight`. |
| B6 | `python3 -I tests/css/run data/themes` passes (parse, tokens, WCAG AA). |

### C. Bar panel states (plugin, S5)

The panel uses Omarchy's `Commons.Color` tokens, not these palettes, but it
must read as the same product: envelope icon, quiet surfaces, one accent.

| # | State | Criterion |
|---|---|---|
| C1 | setup | Consent text, disk/time note and one primary action. |
| C2 | building | Progress with the current step; no spinner-only state. |
| C3 | idle | Envelope icon, no badge; Open Mail and Check Mail available. |
| C4 | unread | Unread pill with the count; recent list only when `bar-show-preview` is on. |
| C5 | error | One-line cause and a single recovery action (e.g. Rebuild, Run doctor). |

### D. Keyboard focus (`:focus-visible`)

| # | Criterion |
|---|---|
| D1 | Tabbing through rail, sidebar, list, reader and header bar shows a 2px `dx_focus_ring` outline on every stop. |
| D2 | Clicking with the pointer does not show the ring. |
| D3 | The ring is visible on all four themes and with a custom accent. |

### E. Reduced motion

| # | Criterion |
|---|---|
| E1 | With `enable-animations=false`, hover and selection changes are instant; no transitions run. |
| E2 | With animations on, only colour transitions run, at 120 ms or less; nothing slides, scales or bounces. |
