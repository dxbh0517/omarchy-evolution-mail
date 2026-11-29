/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* "Mail Appearance" preferences page. Writes org.dxbh.EvolutionMail
 * directly (docs/CONTRACT.md); the bar panel sees changes through
 * `gsettings monitor`, so there is no copy loop. */
#pragma once

#include <gtk/gtk.h>

G_BEGIN_DECLS

/* @theme: optional object with a string "active-theme" property (DxTheme)
 * shown in the status line. Widgets carry names "dx-pref-<key>" so tests
 * can find them. */
GtkWidget *	dx_prefs_page_new		(GSettings *settings,
						 GObject *theme);
/* Child named "dx-pref-<key>" (or any name) inside @page, or NULL. */
GtkWidget *	dx_prefs_page_find		(GtkWidget *page,
						 const gchar *name);

G_END_DECLS
