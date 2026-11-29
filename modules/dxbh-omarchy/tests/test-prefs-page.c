/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-prefs-page.h"
#include "dx-theme.h"
#include "dx-test-util.h"

static void
test_page (void)
{
	g_autoptr (GSettings) settings = NULL;
	g_autoptr (DxTheme) theme = NULL;
	g_autofree gchar *dir = NULL;
	g_autofree gchar *value = NULL;
	GtkWidget *page, *w, *omarchy;
	GdkRGBA rgba = { 0.0, 0x68 / 255.0, 0xd6 / 255.0, 1.0 };

	if (!dx_test_have_display ()) {
		g_test_skip ("no display");
		return;
	}

	settings = dx_test_settings ();
	dir = dx_theme_find_dir (NULL);
	theme = dx_theme_new (settings, dir);
	page = g_object_ref_sink (dx_prefs_page_new (settings, G_OBJECT (theme)));

	/* Theme combo <-> key, both directions. */
	w = dx_prefs_page_find (page, "theme");
	g_assert_nonnull (w);
	g_assert_cmpstr (gtk_combo_box_get_active_id (GTK_COMBO_BOX (w)), ==, "auto");
	gtk_combo_box_set_active_id (GTK_COMBO_BOX (w), "sandstone");
	value = g_settings_get_string (settings, "theme");
	g_assert_cmpstr (value, ==, "sandstone");
	g_settings_set_string (settings, "theme", "graphite");
	g_assert_cmpstr (gtk_combo_box_get_active_id (GTK_COMBO_BOX (w)), ==, "graphite");

	/* Status label follows the resolved theme and carries .dx-status-ok. */
	w = dx_prefs_page_find (page, "status");
	g_assert_nonnull (w);
	g_assert_cmpstr (gtk_label_get_text (GTK_LABEL (w)), ==, "Active theme: Graphite");
	g_assert_true (gtk_style_context_has_class (gtk_widget_get_style_context (w), "dx-status-ok"));

	/* Density. */
	w = dx_prefs_page_find (page, "density");
	gtk_combo_box_set_active_id (GTK_COMBO_BOX (w), "compact");
	g_clear_pointer (&value, g_free);
	value = g_settings_get_string (settings, "density");
	g_assert_cmpstr (value, ==, "compact");

	/* Accent: radio + colour button. */
	w = dx_prefs_page_find (page, "accent-source");
	omarchy = dx_prefs_page_find (page, "accent-omarchy");
	g_assert_true (gtk_toggle_button_get_active (GTK_TOGGLE_BUTTON (omarchy)));
	gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (w), TRUE);
	g_clear_pointer (&value, g_free);
	value = g_settings_get_string (settings, "accent-source");
	g_assert_cmpstr (value, ==, "custom");
	gtk_color_chooser_set_rgba (GTK_COLOR_CHOOSER (dx_prefs_page_find (page, "accent-custom")), &rgba);
	g_clear_pointer (&value, g_free);
	value = g_settings_get_string (settings, "accent-custom");
	g_assert_cmpstr (value, ==, "#0068d6");
	gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (omarchy), TRUE);
	g_clear_pointer (&value, g_free);
	value = g_settings_get_string (settings, "accent-source");
	g_assert_cmpstr (value, ==, "omarchy");
	g_settings_set_string (settings, "accent-source", "custom");
	g_assert_true (gtk_toggle_button_get_active (GTK_TOGGLE_BUTTON (w)));

	/* Fonts: family only in the key. */
	gtk_font_chooser_set_font (GTK_FONT_CHOOSER (dx_prefs_page_find (page, "ui-font")), "Cantarell Bold 13");
	g_clear_pointer (&value, g_free);
	value = g_settings_get_string (settings, "ui-font");
	g_assert_cmpstr (value, ==, "Cantarell");

	/* Toggles. */
	gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (dx_prefs_page_find (page, "bar-show-preview")), FALSE);
	g_assert_false (g_settings_get_boolean (settings, "bar-show-preview"));
	g_settings_set_boolean (settings, "notify-sound", FALSE);
	g_assert_false (gtk_toggle_button_get_active (GTK_TOGGLE_BUTTON (dx_prefs_page_find (page, "notify-sound"))));
	g_assert_false (gtk_widget_get_sensitive (dx_prefs_page_find (page, "notify-sound-name")));
	gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (dx_prefs_page_find (page, "keep-running")), FALSE);
	g_assert_false (g_settings_get_boolean (settings, "keep-running"));

	gtk_widget_destroy (page);
	g_object_unref (page);
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/prefs-page/bindings", test_page);

	return g_test_run ();
}
