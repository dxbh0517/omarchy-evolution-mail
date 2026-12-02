/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-contrast.h"
#include "dx-test-util.h"

#include <string.h>

static void
test_parse (void)
{
	DxRgb rgb;
	g_autofree gchar *a = NULL, *b = NULL, *c = NULL;

	g_assert_true (dx_color_parse ("#0068D6", &rgb));
	g_assert_cmpuint (rgb.r, ==, 0x00);
	g_assert_cmpuint (rgb.g, ==, 0x68);
	g_assert_cmpuint (rgb.b, ==, 0xd6);
	g_assert_true (dx_color_parse ("  fff ", &rgb));
	g_assert_cmpuint (rgb.r, ==, 255);
	g_assert_false (dx_color_parse ("", NULL));
	g_assert_false (dx_color_parse ("#12345", NULL));
	g_assert_false (dx_color_parse ("#gggggg", NULL));
	g_assert_false (dx_color_parse ("rgb(1,2,3)", NULL));
	g_assert_false (dx_color_parse (NULL, NULL));

	a = dx_color_normalize ("#ABC");
	g_assert_cmpstr (a, ==, "#aabbcc");
	b = dx_color_normalize ("66CCAA");
	g_assert_cmpstr (b, ==, "#66ccaa");
	c = dx_color_normalize ("nope");
	g_assert_null (c);
}

static void
test_ratio (void)
{
	DxRgb black = { 0, 0, 0 }, white = { 255, 255, 255 }, grey = { 0x76, 0x76, 0x76 };

	g_assert_cmpfloat_with_epsilon (dx_color_contrast (&black, &white), 21.0, 0.01);
	g_assert_cmpfloat_with_epsilon (dx_color_contrast (&white, &black), 21.0, 0.01);
	g_assert_cmpfloat_with_epsilon (dx_color_contrast (&white, &white), 1.0, 0.001);
	/* #767676 on white is the classic 4.54:1 */
	g_assert_cmpfloat_with_epsilon (dx_color_contrast (&grey, &white), 4.54, 0.01);
}

static void
test_on_accent (void)
{
	DxRgb light = { 0xd9, 0xd9, 0xd9 }, dark = { 0x0b, 0x1f, 0x3a }, blue = { 0x00, 0x68, 0xd6 },
	      yellow = { 0xff, 0xd6, 0x00 };

	g_assert_cmpstr (dx_color_on_accent (&light), ==, "#000000");
	g_assert_cmpstr (dx_color_on_accent (&dark), ==, "#ffffff");
	g_assert_cmpstr (dx_color_on_accent (&blue), ==, "#ffffff");
	g_assert_cmpstr (dx_color_on_accent (&yellow), ==, "#000000");
}

static void
test_accent_css (void)
{
	g_autofree gchar *ok = dx_accent_css ("#0068d6", "#ffffff");
	g_autofree gchar *weak = dx_accent_css ("#eeeeee", "#ffffff");
	g_autofree gchar *noview = dx_accent_css ("#0068d6", NULL);
	g_autofree gchar *bad = dx_accent_css ("", "#ffffff");

	g_assert_nonnull (strstr (ok, "@define-color dx_accent #0068d6;"));
	g_assert_nonnull (strstr (ok, "@define-color dx_on_accent #ffffff;"));
	g_assert_nonnull (strstr (ok, "@define-color dx_focus_ring #0068d6;"));
	g_assert_nonnull (strstr (ok, "@define-color dx_unread #0068d6;"));

	/* Under 3:1 on the view: the theme keeps its focus ring and unread dot. */
	g_assert_nonnull (strstr (weak, "@define-color dx_accent #eeeeee;"));
	g_assert_nonnull (strstr (weak, "@define-color dx_on_accent #000000;"));
	g_assert_null (strstr (weak, "dx_focus_ring"));
	g_assert_null (strstr (weak, "dx_unread"));

	/* Selection: 16% accent over a light view, 18% over a dark one. */
	g_assert_nonnull (strstr (ok, "@define-color dx_selected_bg #d6e7f8;"));
	{
		g_autofree gchar *dark = dx_accent_css ("#0068d6", "#2c2c2e");
		g_assert_nonnull (strstr (dark, "@define-color dx_selected_bg #24374c;"));
	}

	g_assert_null (strstr (noview, "dx_focus_ring"));
	g_assert_null (strstr (noview, "dx_selected_bg"));
	g_assert_null (bad);
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/contrast/parse", test_parse);
	g_test_add_func ("/contrast/ratio", test_ratio);
	g_test_add_func ("/contrast/on-accent", test_on_accent);
	g_test_add_func ("/contrast/accent-css", test_accent_css);

	return g_test_run ();
}
