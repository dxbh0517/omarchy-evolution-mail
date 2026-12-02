/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Theme loader (docs/DESIGN.md "Load order and accent"):
 *   1. <theme>.css  palette            GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
 *   2. base.css     rules              GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
 *   3. accent       dx_accent & co.    GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1
 *   4. fonts        ui-font/mono-font  GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1
 * plus the .dx-density-* class on every tracked toplevel. Everything reloads
 * live on GSettings::changed. */
#pragma once

#include <gtk/gtk.h>

G_BEGIN_DECLS

#define DX_THEME_NAMES "daylight", "nightfall", "harbor", "ink-bone", "signal"

/* Palette for GSettings @theme ("auto" or a palette name) and the mirrored
 * desktop @color_scheme. Unknown names fall back like "auto". Static. */
const gchar *	dx_theme_resolve		(const gchar *theme,
						 const gchar *color_scheme);
gboolean	dx_theme_is_known		(const gchar *name);
/* "dx-density-compact", "dx-density-comfortable", or NULL (standard). */
const gchar *	dx_density_class		(const gchar *density);
/* Value of "@define-color @token …;" in a palette file, or NULL. */
gchar *		dx_theme_read_token		(const gchar *css_path,
						 const gchar *token);
/* Where the palette files live: $DXBH_EVOLUTION_MAIL_THEMES_DIR, then
 * @compiled_dir, then <XDG data dir>/dxbh-evolution-mail/themes. NULL when
 * none holds base.css. */
gchar *		dx_theme_find_dir		(const gchar *compiled_dir);
/* CSS for the font provider; empty string when both fonts follow the system. */
gchar *		dx_theme_fonts_css		(const gchar *ui_font,
						 const gchar *mono_font);

#define DX_TYPE_THEME (dx_theme_get_type ())
G_DECLARE_FINAL_TYPE (DxTheme, dx_theme, DX, THEME, GObject)

/* @settings: org.dxbh.EvolutionMail. */
DxTheme *	dx_theme_new			(GSettings *settings,
						 const gchar *themes_dir);
/* Resolved palette name; property "active-theme" notifies on change. */
const gchar *	dx_theme_get_active		(DxTheme *theme);
const gchar *	dx_theme_get_themes_dir		(DxTheme *theme);
/* Accent CSS currently loaded (NULL when the theme accent is used). */
const gchar *	dx_theme_get_accent_css		(DxTheme *theme);
gboolean	dx_theme_palette_is_dark	(DxTheme *theme);
const gchar *	dx_theme_get_named_color_bridge	(void);
/* Install the providers on @screen (once). */
void		dx_theme_attach_screen		(DxTheme *theme,
						 GdkScreen *screen);
/* Keep the density class of @toplevel in sync until it is destroyed. */
void		dx_theme_track_window		(DxTheme *theme,
						 GtkWidget *toplevel);

G_END_DECLS
