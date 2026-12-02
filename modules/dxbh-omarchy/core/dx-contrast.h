/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* WCAG colour helpers and the runtime accent stylesheet (docs/DESIGN.md
 * "Load order and accent"). Pure GLib; no GTK. */
#pragma once

#include <glib.h>

G_BEGIN_DECLS

typedef struct {
	guint8 r, g, b;
} DxRgb;

/* Accepts "#rgb", "#rrggbb", "rrggbb" (any case, surrounding blanks). */
gboolean	dx_color_parse		(const gchar *text,
					 DxRgb *out);
/* "#rrggbb" in lower case, or NULL when @text is not a colour. */
gchar *		dx_color_normalize	(const gchar *text);
gchar *		dx_color_to_hex		(const DxRgb *rgb);
/* WCAG 2.x relative luminance, 0..1. */
gdouble		dx_color_luminance	(const DxRgb *rgb);
/* WCAG 2.x contrast ratio, 1..21. */
gdouble		dx_color_contrast	(const DxRgb *a,
					 const DxRgb *b);
/* "#000000" or "#ffffff", whichever contrasts more with @accent. */
const gchar *	dx_color_on_accent	(const DxRgb *accent);

/* Contrast needed before the accent may also drive dx_focus_ring and
 * dx_unread (non-text UI, WCAG 1.4.11). */
#define DX_ACCENT_MIN_UI_CONTRAST 3.0

/* @define-color lines for the accent provider. Always redefines dx_accent
 * and dx_on_accent; dx_focus_ring and dx_unread only when the accent has at
 * least 3:1 against @view_bg (else the theme keeps its own values), and
 * dx_selected_bg as a tint of the accent over @view_bg when it is known. NULL
 * when @accent is not a colour, so the theme accent stays. */
gchar *		dx_accent_css		(const gchar *accent,
					 const gchar *view_bg);

G_END_DECLS
