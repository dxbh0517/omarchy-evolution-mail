/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-contrast.h"

#include <math.h>
#include <string.h>

static gint
hex_digit (gchar c)
{
	return g_ascii_xdigit_value (c);
}

gboolean
dx_color_parse (const gchar *text,
		DxRgb *out)
{
	g_autofree gchar *s = NULL;
	const gchar *p;
	gsize len, i;
	gint v[6];

	if (!text)
		return FALSE;

	s = g_strstrip (g_strdup (text));
	p = s;
	if (*p == '#')
		p++;
	len = strlen (p);
	if (len != 3 && len != 6)
		return FALSE;

	for (i = 0; i < len; i++) {
		v[i] = hex_digit (p[i]);
		if (v[i] < 0)
			return FALSE;
	}

	if (out) {
		if (len == 3) {
			out->r = (guint8) (v[0] * 17);
			out->g = (guint8) (v[1] * 17);
			out->b = (guint8) (v[2] * 17);
		} else {
			out->r = (guint8) (v[0] * 16 + v[1]);
			out->g = (guint8) (v[2] * 16 + v[3]);
			out->b = (guint8) (v[4] * 16 + v[5]);
		}
	}

	return TRUE;
}

gchar *
dx_color_to_hex (const DxRgb *rgb)
{
	g_return_val_if_fail (rgb != NULL, NULL);

	return g_strdup_printf ("#%02x%02x%02x", rgb->r, rgb->g, rgb->b);
}

gchar *
dx_color_normalize (const gchar *text)
{
	DxRgb rgb;

	if (!dx_color_parse (text, &rgb))
		return NULL;

	return dx_color_to_hex (&rgb);
}

static gdouble
channel (guint8 c)
{
	gdouble s = c / 255.0;

	return s <= 0.04045 ? s / 12.92 : pow ((s + 0.055) / 1.055, 2.4);
}

gdouble
dx_color_luminance (const DxRgb *rgb)
{
	g_return_val_if_fail (rgb != NULL, 0.0);

	return 0.2126 * channel (rgb->r) + 0.7152 * channel (rgb->g) + 0.0722 * channel (rgb->b);
}

gdouble
dx_color_contrast (const DxRgb *a,
		   const DxRgb *b)
{
	gdouble la, lb;

	g_return_val_if_fail (a != NULL && b != NULL, 1.0);

	la = dx_color_luminance (a);
	lb = dx_color_luminance (b);
	if (la < lb) {
		gdouble t = la;
		la = lb;
		lb = t;
	}

	return (la + 0.05) / (lb + 0.05);
}

const gchar *
dx_color_on_accent (const DxRgb *accent)
{
	static const DxRgb black = { 0, 0, 0 }, white = { 255, 255, 255 };

	g_return_val_if_fail (accent != NULL, "#ffffff");

	/* Ties go to white: it reads better on saturated mid tones. */
	return dx_color_contrast (accent, &black) > dx_color_contrast (accent, &white)
		? "#000000" : "#ffffff";
}

gchar *
dx_accent_css (const gchar *accent,
	       const gchar *view_bg)
{
	DxRgb acc, view;
	g_autofree gchar *hex = NULL;
	GString *css;

	if (!dx_color_parse (accent, &acc))
		return NULL;

	hex = dx_color_to_hex (&acc);
	css = g_string_new ("/* dxbh-omarchy accent provider (generated) */\n");
	g_string_append_printf (css, "@define-color dx_accent %s;\n", hex);
	g_string_append_printf (css, "@define-color dx_on_accent %s;\n", dx_color_on_accent (&acc));

	if (dx_color_parse (view_bg, &view) &&
	    dx_color_contrast (&acc, &view) >= DX_ACCENT_MIN_UI_CONTRAST) {
		g_string_append_printf (css, "@define-color dx_focus_ring %s;\n", hex);
		g_string_append_printf (css, "@define-color dx_unread %s;\n", hex);
	}

	/* One accent: the selection is a tint of it over the view, so a
	 * selected row never shows a second hue. Light views take less of the
	 * accent than dark ones so the row text keeps its contrast. */
	if (dx_color_parse (view_bg, &view)) {
		g_autofree gchar *tint = NULL;
		gdouble share = dx_color_luminance (&view) < 0.18 ? 0.18 : 0.16;
		DxRgb mix;

		mix.r = (guint8) (acc.r * share + view.r * (1.0 - share) + 0.5);
		mix.g = (guint8) (acc.g * share + view.g * (1.0 - share) + 0.5);
		mix.b = (guint8) (acc.b * share + view.b * (1.0 - share) + 0.5);
		tint = dx_color_to_hex (&mix);
		g_string_append_printf (css, "@define-color dx_selected_bg %s;\n", tint);
	}

	return g_string_free (css, FALSE);
}
