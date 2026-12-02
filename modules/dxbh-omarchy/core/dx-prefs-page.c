/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-prefs-page.h"
#include "dx-contrast.h"

#include <glib/gi18n-lib.h>

static const struct {
	const gchar *id;
	const gchar *label;
} themes[] = {
	{ "auto", N_("Automatic (follow Omarchy light/dark)") },
	{ "daylight", N_("Clear Day") },
	{ "nightfall", N_("Night Desk") },
	{ "harbor", N_("Harbor") },
	{ "ink-bone", N_("Ink & Bone") },
	{ "signal", N_("Signal") }
}, densities[] = {
	{ "compact", N_("Compact") },
	{ "standard", N_("Standard") },
	{ "comfortable", N_("Comfortable") }
};

/* ---- mappings ---------------------------------------------------------- */

static gboolean
color_get_mapping (GValue *value,
		   GVariant *variant,
		   gpointer user_data)
{
	DxRgb rgb;
	GdkRGBA rgba = { 0.5, 0.5, 0.5, 1.0 };

	if (dx_color_parse (g_variant_get_string (variant, NULL), &rgb)) {
		rgba.red = rgb.r / 255.0;
		rgba.green = rgb.g / 255.0;
		rgba.blue = rgb.b / 255.0;
	}
	g_value_set_boxed (value, &rgba);

	return TRUE;
}

static GVariant *
color_set_mapping (const GValue *value,
		   const GVariantType *expected_type,
		   gpointer user_data)
{
	const GdkRGBA *rgba = g_value_get_boxed (value);
	DxRgb rgb;
	g_autofree gchar *hex = NULL;

	if (!rgba)
		return g_variant_new_string ("");

	rgb.r = (guint8) CLAMP (rgba->red * 255.0 + 0.5, 0, 255);
	rgb.g = (guint8) CLAMP (rgba->green * 255.0 + 0.5, 0, 255);
	rgb.b = (guint8) CLAMP (rgba->blue * 255.0 + 0.5, 0, 255);
	hex = dx_color_to_hex (&rgb);

	return g_variant_new_string (hex);
}

static gboolean
custom_active_get_mapping (GValue *value,
			   GVariant *variant,
			   gpointer user_data)
{
	g_value_set_boolean (value, g_strcmp0 (g_variant_get_string (variant, NULL), "custom") == 0);

	return TRUE;
}

static GVariant *
custom_active_set_mapping (const GValue *value,
			   const GVariantType *expected_type,
			   gpointer user_data)
{
	return g_variant_new_string (g_value_get_boolean (value) ? "custom" : "omarchy");
}

static gboolean
omarchy_active_get_mapping (GValue *value,
			    GVariant *variant,
			    gpointer user_data)
{
	g_value_set_boolean (value, g_strcmp0 (g_variant_get_string (variant, NULL), "custom") != 0);

	return TRUE;
}

static GVariant *
omarchy_active_set_mapping (const GValue *value,
			    const GVariantType *expected_type,
			    gpointer user_data)
{
	/* Only the button that became active writes. */
	if (!g_value_get_boolean (value))
		return NULL;

	return g_variant_new_string ("omarchy");
}

/* Font buttons hold "Family Size"; the keys hold a family only. */
static gboolean
font_get_mapping (GValue *value,
		  GVariant *variant,
		  gpointer user_data)
{
	const gchar *family = g_variant_get_string (variant, NULL);
	const gchar *fallback = user_data;

	g_value_take_string (value, g_strdup_printf ("%s 11", *family ? family : fallback));

	return TRUE;
}

static GVariant *
font_set_mapping (const GValue *value,
		  const GVariantType *expected_type,
		  gpointer user_data)
{
	const gchar *font = g_value_get_string (value);
	PangoFontDescription *desc;
	GVariant *out;

	if (!font)
		return g_variant_new_string ("");

	desc = pango_font_description_from_string (font);
	out = g_variant_new_string (pango_font_description_get_family (desc) ?
		pango_font_description_get_family (desc) : "");
	pango_font_description_free (desc);

	return out;
}

static gboolean
active_theme_to_label (GBinding *binding,
		       const GValue *from,
		       GValue *to,
		       gpointer user_data)
{
	const gchar *name = g_value_get_string (from);
	g_autofree gchar *title = NULL;

	if (!name || !*name)
		return FALSE;

	title = g_strdup (name);
	title[0] = g_ascii_toupper (title[0]);
	g_value_take_string (to, g_strdup_printf (_("Active theme: %s"), title));

	return TRUE;
}

/* ---- layout ------------------------------------------------------------ */

static void
add_heading (GtkGrid *grid,
	     gint *row,
	     const gchar *text)
{
	GtkWidget *label = gtk_label_new (NULL);
	g_autofree gchar *markup = g_markup_printf_escaped ("<b>%s</b>", text);

	gtk_label_set_markup (GTK_LABEL (label), markup);
	gtk_widget_set_halign (label, GTK_ALIGN_START);
	if (*row > 0)
		gtk_widget_set_margin_top (label, 12);
	gtk_grid_attach (grid, label, 0, (*row)++, 2, 1);
}

static void
add_row (GtkGrid *grid,
	 gint *row,
	 const gchar *text,
	 GtkWidget *widget)
{
	if (text) {
		GtkWidget *label = gtk_label_new_with_mnemonic (text);

		gtk_widget_set_halign (label, GTK_ALIGN_START);
		gtk_widget_set_margin_start (label, 12);
		gtk_label_set_mnemonic_widget (GTK_LABEL (label), widget);
		gtk_grid_attach (grid, label, 0, *row, 1, 1);
		gtk_widget_set_halign (widget, GTK_ALIGN_START);
		gtk_grid_attach (grid, widget, 1, (*row)++, 1, 1);
	} else {
		gtk_widget_set_margin_start (widget, 12);
		gtk_widget_set_halign (widget, GTK_ALIGN_START);
		gtk_grid_attach (grid, widget, 0, (*row)++, 2, 1);
	}
}

static GtkWidget *
named (GtkWidget *widget,
       const gchar *key)
{
	g_autofree gchar *name = g_strconcat ("dx-pref-", key, NULL);

	gtk_widget_set_name (widget, name);

	return widget;
}

static void
reset_clicked_cb (GtkButton *button,
		  GSettings *settings)
{
	const gchar *key = g_object_get_data (G_OBJECT (button), "dx-key");

	g_settings_reset (settings, key);
}

static GtkWidget *
font_row (GSettings *settings,
	  const gchar *key,
	  const gchar *fallback)
{
	GtkWidget *box = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 6);
	GtkWidget *button = named (gtk_font_button_new (), key);
	GtkWidget *reset = gtk_button_new_with_mnemonic (_("_System"));

	gtk_font_chooser_set_level (GTK_FONT_CHOOSER (button), GTK_FONT_CHOOSER_LEVEL_FAMILY);
	gtk_font_button_set_use_font (GTK_FONT_BUTTON (button), TRUE);
	g_settings_bind_with_mapping (settings, key, button, "font", G_SETTINGS_BIND_DEFAULT,
		font_get_mapping, font_set_mapping, (gpointer) fallback, NULL);

	gtk_widget_set_tooltip_text (reset, _("Follow the system font"));
	g_object_set_data_full (G_OBJECT (reset), "dx-key", g_strdup (key), g_free);
	g_signal_connect_object (reset, "clicked", G_CALLBACK (reset_clicked_cb), settings, 0);

	gtk_box_pack_start (GTK_BOX (box), button, FALSE, FALSE, 0);
	gtk_box_pack_start (GTK_BOX (box), reset, FALSE, FALSE, 0);

	return box;
}

static GtkWidget *
combo_for (GSettings *settings,
	   const gchar *key,
	   gsize n,
	   const gchar *ids[],
	   const gchar *labels[])
{
	GtkWidget *combo = named (gtk_combo_box_text_new (), key);
	gsize i;

	for (i = 0; i < n; i++)
		gtk_combo_box_text_append (GTK_COMBO_BOX_TEXT (combo), ids[i], _(labels[i]));
	g_settings_bind (settings, key, combo, "active-id", G_SETTINGS_BIND_DEFAULT);

	return combo;
}

GtkWidget *
dx_prefs_page_new (GSettings *settings,
		   GObject *theme)
{
	GtkWidget *scrolled, *grid, *w, *custom, *omarchy, *color, *box;
	const gchar *ids[G_N_ELEMENTS (themes)], *labels[G_N_ELEMENTS (themes)];
	gint row = 0;
	gsize i;

	g_return_val_if_fail (G_IS_SETTINGS (settings), NULL);

	grid = gtk_grid_new ();
	gtk_grid_set_row_spacing (GTK_GRID (grid), 6);
	gtk_grid_set_column_spacing (GTK_GRID (grid), 12);
	g_object_set (grid, "margin", 12, NULL);

	/* Theme */
	add_heading (GTK_GRID (grid), &row, _("Theme"));
	for (i = 0; i < G_N_ELEMENTS (themes); i++) {
		ids[i] = themes[i].id;
		labels[i] = themes[i].label;
	}
	add_row (GTK_GRID (grid), &row, _("_Theme:"),
		combo_for (settings, "theme", G_N_ELEMENTS (themes), ids, labels));
	for (i = 0; i < G_N_ELEMENTS (densities); i++) {
		ids[i] = densities[i].id;
		labels[i] = densities[i].label;
	}
	add_row (GTK_GRID (grid), &row, _("_Density:"),
		combo_for (settings, "density", G_N_ELEMENTS (densities), ids, labels));

	if (theme && g_object_class_find_property (G_OBJECT_GET_CLASS (theme), "active-theme")) {
		w = named (gtk_label_new (NULL), "status");
		gtk_style_context_add_class (gtk_widget_get_style_context (w), "dx-status-ok");
		g_object_bind_property_full (theme, "active-theme", w, "label", G_BINDING_SYNC_CREATE,
			active_theme_to_label, NULL, NULL, NULL);
		add_row (GTK_GRID (grid), &row, NULL, w);
	}

	/* Accent */
	add_heading (GTK_GRID (grid), &row, _("Accent colour"));
	omarchy = named (gtk_radio_button_new_with_mnemonic (NULL, _("Follow the _Omarchy theme")), "accent-omarchy");
	custom = named (gtk_radio_button_new_with_mnemonic_from_widget (GTK_RADIO_BUTTON (omarchy), _("C_ustom:")),
		"accent-source");
	color = named (gtk_color_button_new (), "accent-custom");
	gtk_color_chooser_set_use_alpha (GTK_COLOR_CHOOSER (color), FALSE);
	g_settings_bind_with_mapping (settings, "accent-source", omarchy, "active", G_SETTINGS_BIND_DEFAULT,
		omarchy_active_get_mapping, omarchy_active_set_mapping, NULL, NULL);
	g_settings_bind_with_mapping (settings, "accent-source", custom, "active", G_SETTINGS_BIND_DEFAULT,
		custom_active_get_mapping, custom_active_set_mapping, NULL, NULL);
	g_settings_bind_with_mapping (settings, "accent-custom", color, "rgba", G_SETTINGS_BIND_DEFAULT,
		color_get_mapping, color_set_mapping, NULL, NULL);
	g_object_bind_property (custom, "active", color, "sensitive", G_BINDING_SYNC_CREATE);
	add_row (GTK_GRID (grid), &row, NULL, omarchy);
	box = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 6);
	gtk_box_pack_start (GTK_BOX (box), custom, FALSE, FALSE, 0);
	gtk_box_pack_start (GTK_BOX (box), color, FALSE, FALSE, 0);
	add_row (GTK_GRID (grid), &row, NULL, box);
	w = gtk_label_new (_("Text on the accent switches between black and white for contrast."));
	gtk_style_context_add_class (gtk_widget_get_style_context (w), "dim-label");
	gtk_label_set_xalign (GTK_LABEL (w), 0.0);
	gtk_label_set_line_wrap (GTK_LABEL (w), TRUE);
	add_row (GTK_GRID (grid), &row, NULL, w);

	/* Fonts */
	add_heading (GTK_GRID (grid), &row, _("Fonts"));
	add_row (GTK_GRID (grid), &row, _("_Interface:"), font_row (settings, "ui-font", "Sans"));
	add_row (GTK_GRID (grid), &row, _("_Monospace:"), font_row (settings, "mono-font", "Monospace"));

	/* Behaviour */
	add_heading (GTK_GRID (grid), &row, _("Behaviour"));
	w = named (gtk_check_button_new_with_mnemonic (_("_Keep running in the background when the window is closed")),
		"keep-running");
	g_settings_bind (settings, "keep-running", w, "active", G_SETTINGS_BIND_DEFAULT);
	add_row (GTK_GRID (grid), &row, NULL, w);

	w = named (gtk_check_button_new_with_mnemonic (_("Play a _sound for new mail")), "notify-sound");
	g_settings_bind (settings, "notify-sound", w, "active", G_SETTINGS_BIND_DEFAULT);
	add_row (GTK_GRID (grid), &row, NULL, w);
	box = named (gtk_entry_new (), "notify-sound-name");
	gtk_widget_set_tooltip_text (box, _("A sound theme event, such as message-new-email"));
	g_settings_bind (settings, "notify-sound-name", box, "text", G_SETTINGS_BIND_DEFAULT);
	g_settings_bind (settings, "notify-sound", box, "sensitive", G_SETTINGS_BIND_GET);
	add_row (GTK_GRID (grid), &row, _("Sound _event:"), box);

	w = named (gtk_check_button_new_with_mnemonic (_("Show sender and subject in the Omarchy _bar")),
		"bar-show-preview");
	g_settings_bind (settings, "bar-show-preview", w, "active", G_SETTINGS_BIND_DEFAULT);
	add_row (GTK_GRID (grid), &row, NULL, w);

	scrolled = gtk_scrolled_window_new (NULL, NULL);
	gtk_scrolled_window_set_policy (GTK_SCROLLED_WINDOW (scrolled), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
	gtk_widget_set_name (scrolled, "dx-prefs-page");
	gtk_container_add (GTK_CONTAINER (scrolled), grid);
	/* Keep the settings object alive as long as the page. */
	g_object_set_data_full (G_OBJECT (scrolled), "dx-settings", g_object_ref (settings), g_object_unref);
	gtk_widget_show_all (scrolled);

	return scrolled;
}

static void
find_cb (GtkWidget *widget,
	 gpointer user_data)
{
	gpointer *data = user_data;

	if (data[1])
		return;
	if (g_strcmp0 (gtk_widget_get_name (widget), data[0]) == 0) {
		data[1] = widget;
		return;
	}
	if (GTK_IS_CONTAINER (widget))
		gtk_container_forall (GTK_CONTAINER (widget), find_cb, data);
}

GtkWidget *
dx_prefs_page_find (GtkWidget *page,
		    const gchar *name)
{
	gpointer data[2] = { NULL, NULL };
	g_autofree gchar *full = NULL;

	g_return_val_if_fail (GTK_IS_WIDGET (page), NULL);

	full = g_str_has_prefix (name, "dx-") ? g_strdup (name) : g_strconcat ("dx-pref-", name, NULL);
	data[0] = full;
	find_cb (page, data);

	return data[1];
}
