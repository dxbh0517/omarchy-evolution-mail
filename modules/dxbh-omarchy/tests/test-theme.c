/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-theme.h"
#include "dx-contrast.h"
#include "dx-test-util.h"

#include <string.h>

static void
test_resolve (void)
{
	g_assert_cmpstr (dx_theme_resolve ("auto", "prefer-dark"), ==, "nightfall");
	g_assert_cmpstr (dx_theme_resolve ("auto", "default"), ==, "daylight");
	g_assert_cmpstr (dx_theme_resolve ("auto", "prefer-light"), ==, "daylight");
	g_assert_cmpstr (dx_theme_resolve ("auto", NULL), ==, "daylight");
	g_assert_cmpstr (dx_theme_resolve ("signal", "default"), ==, "signal");
	g_assert_cmpstr (dx_theme_resolve ("ink-bone", "prefer-dark"), ==, "ink-bone");
	g_assert_cmpstr (dx_theme_resolve ("harbor", "default"), ==, "harbor");
	g_assert_cmpstr (dx_theme_resolve ("graphite", "default"), ==, "signal");
	g_assert_cmpstr (dx_theme_resolve ("sandstone", "prefer-dark"), ==, "ink-bone");
	g_assert_cmpstr (dx_theme_resolve ("bogus", "prefer-dark"), ==, "nightfall");
	g_assert_true (dx_theme_is_known ("daylight"));
	g_assert_true (dx_theme_is_known ("harbor"));
	g_assert_false (dx_theme_is_known ("auto"));
	g_assert_false (dx_theme_is_known ("graphite"));
}

static void
test_density (void)
{
	g_assert_cmpstr (dx_density_class ("compact"), ==, "dx-density-compact");
	g_assert_cmpstr (dx_density_class ("comfortable"), ==, "dx-density-comfortable");
	g_assert_null (dx_density_class ("standard"));
	g_assert_null (dx_density_class (NULL));
}

static void
test_tokens (void)
{
	g_autofree gchar *dir = dx_theme_find_dir (NULL);
	const gchar *names[] = { DX_THEME_NAMES };
	guint i;

	g_assert_nonnull (dir);
	for (i = 0; i < G_N_ELEMENTS (names); i++) {
		g_autofree gchar *file = g_strconcat (names[i], ".css", NULL);
		g_autofree gchar *path = g_build_filename (dir, file, NULL);
		g_autofree gchar *view = dx_theme_read_token (path, "dx_view_bg");
		g_autofree gchar *accent = dx_theme_read_token (path, "dx_accent");
		g_autofree gchar *missing = dx_theme_read_token (path, "dx_view");

		g_assert_true (dx_color_parse (view, NULL));
		g_assert_true (dx_color_parse (accent, NULL));
		g_assert_null (missing);
	}
}

static void
test_fonts_css (void)
{
	g_autofree gchar *none = dx_theme_fonts_css ("", NULL);
	g_autofree gchar *both = dx_theme_fonts_css ("Inter", "JetBrainsMono Nerd Font");
	g_autofree gchar *evil = dx_theme_fonts_css ("x\"; } * { color: red", "");

	g_assert_cmpstr (none, ==, "");
	g_assert_nonnull (strstr (both, "font-family: \"Inter\""));
	g_assert_nonnull (strstr (both, "font-family: \"JetBrainsMono Nerd Font\", monospace"));
	/* Quotes, braces and semicolons are dropped: one rule, one block. */
	g_assert_cmpstr (evil, ==, "window, window * { font-family: \"x  *  color: red\"; }\n");
}

static void
active_notify_cb (GObject *object,
		  GParamSpec *pspec,
		  gpointer user_data)
{
	(*(guint *) user_data)++;
}

static void
test_live_settings (void)
{
	g_autoptr (GSettings) settings = dx_test_settings ();
	g_autofree gchar *dir = dx_theme_find_dir (NULL);
	g_autoptr (DxTheme) theme = NULL;
	guint notified = 0;

	theme = dx_theme_new (settings, dir);
	g_signal_connect (theme, "notify::active-theme", G_CALLBACK (active_notify_cb), &notified);

	g_assert_cmpstr (dx_theme_get_active (theme), ==, "daylight");
	g_assert_false (dx_theme_palette_is_dark (theme));
	g_settings_set_string (settings, "omarchy-color-scheme", "prefer-dark");
	g_assert_cmpstr (dx_theme_get_active (theme), ==, "nightfall");
	g_settings_set_string (settings, "theme", "signal");
	g_assert_cmpstr (dx_theme_get_active (theme), ==, "signal");
	g_assert_true (dx_theme_palette_is_dark (theme));
	g_assert_cmpuint (notified, ==, 2);

	/* Accent from Omarchy, then custom; contrast decides the focus ring. */
	g_assert_null (dx_theme_get_accent_css (theme));
	g_settings_set_string (settings, "omarchy-accent", "#66ccaa");
	g_assert_nonnull (strstr (dx_theme_get_accent_css (theme), "dx_accent #66ccaa"));
	g_assert_nonnull (strstr (dx_theme_get_accent_css (theme), "dx_focus_ring #66ccaa"));
	g_settings_set_string (settings, "accent-custom", "#151515");
	g_settings_set_string (settings, "accent-source", "custom");
	g_assert_nonnull (strstr (dx_theme_get_accent_css (theme), "dx_accent #151515"));
	g_assert_nonnull (strstr (dx_theme_get_accent_css (theme), "dx_on_accent #ffffff"));
	/* #151515 on signal's near-black view: under 3:1, keep theme ring */
	g_assert_null (strstr (dx_theme_get_accent_css (theme), "dx_focus_ring"));
	g_settings_set_string (settings, "accent-custom", "not a colour");
	g_assert_null (dx_theme_get_accent_css (theme));
}

static void
test_providers_and_density (void)
{
	g_autoptr (GSettings) settings = NULL;
	g_autofree gchar *dir = NULL;
	g_autoptr (DxTheme) theme = NULL;
	GtkWidget *window, *label;
	GtkStyleContext *ctx;
	GdkRGBA color;

	if (!dx_test_have_display ()) {
		g_test_skip ("no display");
		return;
	}

	settings = dx_test_settings ();
	dir = dx_theme_find_dir (NULL);
	theme = dx_theme_new (settings, dir);
	dx_theme_attach_screen (theme, gdk_screen_get_default ());

	window = gtk_window_new (GTK_WINDOW_TOPLEVEL);
	label = gtk_label_new ("x");
	gtk_container_add (GTK_CONTAINER (window), label);
	dx_theme_track_window (theme, window);
	ctx = gtk_widget_get_style_context (window);

	g_assert_false (gtk_style_context_has_class (ctx, "dx-density-compact"));
	g_settings_set_string (settings, "density", "compact");
	g_assert_true (gtk_style_context_has_class (ctx, "dx-density-compact"));
	g_settings_set_string (settings, "density", "comfortable");
	g_assert_false (gtk_style_context_has_class (ctx, "dx-density-compact"));
	g_assert_true (gtk_style_context_has_class (ctx, "dx-density-comfortable"));
	g_settings_set_string (settings, "density", "standard");
	g_assert_false (gtk_style_context_has_class (ctx, "dx-density-comfortable"));

	/* Named colours resolve through the screen providers, and the accent
	 * provider (priority + 1) wins over the palette. */
	g_assert_true (gtk_style_context_lookup_color (ctx, "dx_view_bg", &color));
	g_assert_cmpfloat_with_epsilon (color.red, 1.0, 0.001);
	g_settings_set_string (settings, "theme", "nightfall");
	g_assert_true (gtk_style_context_lookup_color (ctx, "dx_view_bg", &color));
	g_assert_cmpfloat_with_epsilon (color.red, 0x18 / 255.0, 0.001);
	/* Evolution's canvas widgets read GTK's names; they follow the palette. */
	g_assert_true (gtk_style_context_lookup_color (ctx, "theme_base_color", &color));
	g_assert_cmpfloat_with_epsilon (color.red, 0x18 / 255.0, 0.001);
	g_assert_true (gtk_style_context_lookup_color (ctx, "theme_selected_bg_color", &color));
	g_assert_true (strstr (dx_theme_get_named_color_bridge (), "theme_text_color @dx_text") != NULL);
	g_settings_set_string (settings, "omarchy-accent", "#ff0000");
	g_assert_true (gtk_style_context_lookup_color (ctx, "dx_accent", &color));
	g_assert_cmpfloat_with_epsilon (color.red, 1.0, 0.001);
	g_assert_cmpfloat_with_epsilon (color.green, 0.0, 0.001);

	gtk_widget_destroy (window);
	/* Window gone: further density changes must not touch it. */
	g_settings_set_string (settings, "density", "compact");
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/theme/resolve", test_resolve);
	g_test_add_func ("/theme/density", test_density);
	g_test_add_func ("/theme/tokens", test_tokens);
	g_test_add_func ("/theme/fonts-css", test_fonts_css);
	g_test_add_func ("/theme/live-settings", test_live_settings);
	g_test_add_func ("/theme/providers-and-density", test_providers_and_density);

	return g_test_run ();
}
