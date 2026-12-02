/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-theme.h"
#include "dx-contrast.h"

#include <string.h>

struct _DxTheme {
	GObject parent;

	GSettings *settings;
	gchar *themes_dir;
	gchar *active;
	gchar *accent_css;
	gchar *fonts_css;

	GdkScreen *screen;
	GtkCssProvider *palette;
	GtkCssProvider *base;
	GtkCssProvider *accent;
	GtkCssProvider *fonts;
	GtkCssProvider *bridge;

	GSList *windows; /* GtkWidget *, weak */
	gulong changed_id;
};

enum {
	PROP_0,
	PROP_ACTIVE_THEME,
	N_PROPS
};

static GParamSpec *properties[N_PROPS];

G_DEFINE_TYPE (DxTheme, dx_theme, G_TYPE_OBJECT)

static const gchar *known_themes[] = { DX_THEME_NAMES, NULL };

/* Evolution's canvas widgets (message list, calendar, To Do bar) and the
 * mail preview's injected CSS look up GTK's named theme colours with
 * gtk_style_context_lookup_color(), not CSS selectors. Point those names at
 * our tokens so every surface follows the palette, not the desktop's
 * Adwaita-dark. Lives here, not in base.css: base.css holds rules only. */
static const gchar named_color_bridge[] =
	"@define-color theme_bg_color @dx_window_bg;\n"
	"@define-color theme_fg_color @dx_text;\n"
	"@define-color theme_base_color @dx_view_bg;\n"
	"@define-color theme_text_color @dx_text;\n"
	"@define-color theme_selected_bg_color @dx_selected_bg;\n"
	"@define-color theme_selected_fg_color @dx_selected_fg;\n"
	"@define-color theme_unfocused_bg_color @dx_window_bg;\n"
	"@define-color theme_unfocused_fg_color @dx_text;\n"
	"@define-color theme_unfocused_base_color @dx_view_bg;\n"
	"@define-color theme_unfocused_text_color @dx_text;\n"
	"@define-color theme_unfocused_selected_bg_color @dx_selected_bg;\n"
	"@define-color theme_unfocused_selected_fg_color @dx_selected_fg;\n"
	"@define-color insensitive_fg_color @dx_text_secondary;\n"
	"@define-color borders @dx_border;\n"
	"@define-color unfocused_borders @dx_border;\n";

const gchar *
dx_theme_get_named_color_bridge (void)
{
	return named_color_bridge;
}

gboolean
dx_theme_is_known (const gchar *name)
{
	return name && g_strv_contains (known_themes, name);
}

const gchar *
dx_theme_resolve (const gchar *theme,
		  const gchar *color_scheme)
{
	guint i;

	for (i = 0; known_themes[i]; i++) {
		if (g_strcmp0 (theme, known_themes[i]) == 0)
			return known_themes[i];
	}

	/* Renamed palettes from the first four-theme set. */
	if (g_strcmp0 (theme, "graphite") == 0)
		return "signal";
	if (g_strcmp0 (theme, "sandstone") == 0)
		return "ink-bone";

	/* "auto" (or anything unknown) follows the desktop. */
	if (color_scheme && (g_str_equal (color_scheme, "prefer-dark") || g_str_equal (color_scheme, "dark")))
		return "nightfall";

	return "daylight";
}

const gchar *
dx_density_class (const gchar *density)
{
	if (g_strcmp0 (density, "compact") == 0)
		return "dx-density-compact";
	if (g_strcmp0 (density, "comfortable") == 0)
		return "dx-density-comfortable";

	return NULL;
}

gchar *
dx_theme_read_token (const gchar *css_path,
		     const gchar *token)
{
	g_autofree gchar *contents = NULL;
	g_auto (GStrv) lines = NULL;
	gsize tlen;
	guint i;

	g_return_val_if_fail (token != NULL, NULL);

	if (!css_path || !g_file_get_contents (css_path, &contents, NULL, NULL))
		return NULL;

	tlen = strlen (token);
	lines = g_strsplit (contents, "\n", -1);
	for (i = 0; lines[i]; i++) {
		const gchar *p = lines[i];
		const gchar *end;

		while (g_ascii_isspace (*p))
			p++;
		if (!g_str_has_prefix (p, "@define-color"))
			continue;
		p += strlen ("@define-color");
		if (!g_ascii_isspace (*p))
			continue;
		while (g_ascii_isspace (*p))
			p++;
		if (strncmp (p, token, tlen) != 0 || !g_ascii_isspace (p[tlen]))
			continue;
		p += tlen;
		while (g_ascii_isspace (*p))
			p++;
		end = strchr (p, ';');
		if (!end)
			continue;

		return g_strstrip (g_strndup (p, end - p));
	}

	return NULL;
}

static gboolean
dir_has_base (const gchar *dir)
{
	g_autofree gchar *base = NULL;

	if (!dir || !*dir)
		return FALSE;

	base = g_build_filename (dir, "base.css", NULL);

	return g_file_test (base, G_FILE_TEST_IS_REGULAR);
}

gchar *
dx_theme_find_dir (const gchar *compiled_dir)
{
	const gchar *env = g_getenv ("DXBH_EVOLUTION_MAIL_THEMES_DIR");
	const gchar * const *dirs;
	guint i;

	if (dir_has_base (env))
		return g_strdup (env);
	if (dir_has_base (compiled_dir))
		return g_strdup (compiled_dir);

	dirs = g_get_system_data_dirs ();
	for (i = 0; dirs && dirs[i]; i++) {
		g_autofree gchar *d = g_build_filename (dirs[i], "dxbh-evolution-mail", "themes", NULL);

		if (dir_has_base (d))
			return g_steal_pointer (&d);
	}

	return NULL;
}

/* Font family names go inside a CSS string; drop what could end it. */
static gchar *
css_family (const gchar *family)
{
	GString *out = g_string_new (NULL);
	const gchar *p;

	for (p = family; p && *p; p++) {
		if (*p == '"' || *p == '\\' || *p == ';' || *p == '{' || *p == '}' || *p == '\n' || *p == '\r')
			continue;
		g_string_append_c (out, *p);
	}
	g_strstrip (out->str);
	out->len = strlen (out->str);

	return g_string_free (out, FALSE);
}

gchar *
dx_theme_fonts_css (const gchar *ui_font,
		    const gchar *mono_font)
{
	g_autofree gchar *ui = css_family (ui_font);
	g_autofree gchar *mono = css_family (mono_font);
	GString *css = g_string_new (NULL);

	if (*ui)
		g_string_append_printf (css, "window, window * { font-family: \"%s\"; }\n", ui);
	if (*mono)
		g_string_append_printf (css,
			".monospace, textview.monospace, .dx-mono { font-family: \"%s\", monospace; }\n", mono);

	return g_string_free (css, FALSE);
}

/* ------------------------------------------------------------------------ */

static gchar *
theme_path (DxTheme *theme,
	    const gchar *file)
{
	return theme->themes_dir ? g_build_filename (theme->themes_dir, file, NULL) : NULL;
}

static void
load_provider (GtkCssProvider *provider,
	       const gchar *path,
	       const gchar *data)
{
	GError *error = NULL;

	if (path)
		gtk_css_provider_load_from_path (provider, path, &error);
	else
		gtk_css_provider_load_from_data (provider, data ? data : "", -1, &error);

	if (error) {
		g_warning ("dxbh-omarchy: failed to load %s: %s", path ? path : "generated CSS", error->message);
		g_clear_error (&error);
	}
}

static gchar *
current_accent (DxTheme *theme)
{
	g_autofree gchar *source = g_settings_get_string (theme->settings, "accent-source");
	const gchar *key = g_strcmp0 (source, "custom") == 0 ? "accent-custom" : "omarchy-accent";

	return g_settings_get_string (theme->settings, key);
}

static void
update_accent (DxTheme *theme)
{
	g_autofree gchar *accent = current_accent (theme);
	g_autofree gchar *palette = NULL;
	g_autofree gchar *view_bg = NULL;

	if (theme->active) {
		g_autofree gchar *file = g_strconcat (theme->active, ".css", NULL);
		palette = theme_path (theme, file);
	}
	view_bg = dx_theme_read_token (palette, "dx_view_bg");

	g_free (theme->accent_css);
	theme->accent_css = dx_accent_css (accent, view_bg);

	if (theme->accent)
		load_provider (theme->accent, NULL, theme->accent_css);
}

static void
update_fonts (DxTheme *theme)
{
	g_autofree gchar *ui = g_settings_get_string (theme->settings, "ui-font");
	g_autofree gchar *mono = g_settings_get_string (theme->settings, "mono-font");

	if (!*mono) {
		g_free (mono);
		mono = g_settings_get_string (theme->settings, "omarchy-mono-font");
	}

	g_free (theme->fonts_css);
	theme->fonts_css = dx_theme_fonts_css (ui, mono);

	if (theme->fonts)
		load_provider (theme->fonts, NULL, theme->fonts_css);
}

gboolean
dx_theme_palette_is_dark (DxTheme *theme)
{
	g_autofree gchar *file = NULL;
	g_autofree gchar *path = NULL;
	g_autofree gchar *view_bg = NULL;
	DxRgb rgb;

	g_return_val_if_fail (DX_IS_THEME (theme), FALSE);

	if (!theme->active)
		return FALSE;

	file = g_strconcat (theme->active, ".css", NULL);
	path = theme_path (theme, file);
	view_bg = dx_theme_read_token (path, "dx_view_bg");

	return view_bg && dx_color_parse (view_bg, &rgb) && dx_color_luminance (&rgb) < 0.18;
}

static void
update_palette (DxTheme *theme)
{
	g_autofree gchar *setting = g_settings_get_string (theme->settings, "theme");
	g_autofree gchar *scheme = g_settings_get_string (theme->settings, "omarchy-color-scheme");
	const gchar *resolved = dx_theme_resolve (setting, scheme);
	gboolean changed = g_strcmp0 (resolved, theme->active) != 0;

	if (changed) {
		g_free (theme->active);
		theme->active = g_strdup (resolved);
	}

	/* Reload even when unchanged: the file may have been edited. */
	if (theme->palette) {
		g_autofree gchar *file = g_strconcat (theme->active, ".css", NULL);
		g_autofree gchar *path = theme_path (theme, file);

		if (path)
			load_provider (theme->palette, path, NULL);
	}

	/* dx_focus_ring / dx_unread depend on the palette's view background. */
	update_accent (theme);

	/* Keep stock GTK widgets on the palette's side of light/dark: Omarchy
	 * often runs Adwaita-dark system-wide, which would leave buttons and
	 * entries dark under a light palette. Only with a real screen, so unit
	 * tests never touch the process GtkSettings. */
	if (theme->screen) {
		GtkSettings *gs = gtk_settings_get_for_screen (theme->screen);
		gboolean dark = dx_theme_palette_is_dark (theme);

		g_object_set (gs,
			"gtk-application-prefer-dark-theme", dark,
			"gtk-theme-name", dark ? "Adwaita-dark" : "Adwaita",
			NULL);
	}

	if (changed)
		g_object_notify_by_pspec (G_OBJECT (theme), properties[PROP_ACTIVE_THEME]);
}

static void
apply_density (DxTheme *theme,
	       GtkWidget *toplevel)
{
	g_autofree gchar *density = g_settings_get_string (theme->settings, "density");
	const gchar *want = dx_density_class (density);
	GtkStyleContext *context = gtk_widget_get_style_context (toplevel);

	if (g_strcmp0 (want, "dx-density-compact") != 0)
		gtk_style_context_remove_class (context, "dx-density-compact");
	if (g_strcmp0 (want, "dx-density-comfortable") != 0)
		gtk_style_context_remove_class (context, "dx-density-comfortable");
	if (want)
		gtk_style_context_add_class (context, want);
}

static void
update_density (DxTheme *theme)
{
	GSList *l;

	for (l = theme->windows; l; l = l->next)
		apply_density (theme, l->data);
}

static void
settings_changed_cb (GSettings *settings,
		     const gchar *key,
		     DxTheme *theme)
{
	if (g_str_equal (key, "theme") || g_str_equal (key, "omarchy-color-scheme"))
		update_palette (theme);
	else if (g_str_equal (key, "accent-source") || g_str_equal (key, "accent-custom") ||
		 g_str_equal (key, "omarchy-accent"))
		update_accent (theme);
	else if (g_str_equal (key, "ui-font") || g_str_equal (key, "mono-font") ||
		 g_str_equal (key, "omarchy-mono-font"))
		update_fonts (theme);
	else if (g_str_equal (key, "density"))
		update_density (theme);
}

static void
window_destroyed_cb (gpointer data,
		     GObject *where_the_object_was)
{
	DxTheme *theme = data;

	theme->windows = g_slist_remove (theme->windows, where_the_object_was);
}

static void
dx_theme_get_property (GObject *object,
		       guint prop_id,
		       GValue *value,
		       GParamSpec *pspec)
{
	DxTheme *theme = DX_THEME (object);

	switch (prop_id) {
	case PROP_ACTIVE_THEME:
		g_value_set_string (value, theme->active);
		break;
	default:
		G_OBJECT_WARN_INVALID_PROPERTY_ID (object, prop_id, pspec);
	}
}

static void
dx_theme_dispose (GObject *object)
{
	DxTheme *theme = DX_THEME (object);
	GSList *l;

	for (l = theme->windows; l; l = l->next)
		g_object_weak_unref (l->data, window_destroyed_cb, theme);
	g_clear_pointer (&theme->windows, g_slist_free);

	if (theme->screen) {
		GtkStyleProvider *providers[] = {
			GTK_STYLE_PROVIDER (theme->palette), GTK_STYLE_PROVIDER (theme->base),
			GTK_STYLE_PROVIDER (theme->accent), GTK_STYLE_PROVIDER (theme->fonts),
			GTK_STYLE_PROVIDER (theme->bridge)
		};
		guint i;

		for (i = 0; i < G_N_ELEMENTS (providers); i++)
			gtk_style_context_remove_provider_for_screen (theme->screen, providers[i]);
		g_clear_object (&theme->screen);
	}

	if (theme->settings && theme->changed_id)
		g_clear_signal_handler (&theme->changed_id, theme->settings);

	g_clear_object (&theme->palette);
	g_clear_object (&theme->base);
	g_clear_object (&theme->accent);
	g_clear_object (&theme->fonts);
	g_clear_object (&theme->bridge);
	g_clear_object (&theme->settings);

	G_OBJECT_CLASS (dx_theme_parent_class)->dispose (object);
}

static void
dx_theme_finalize (GObject *object)
{
	DxTheme *theme = DX_THEME (object);

	g_free (theme->themes_dir);
	g_free (theme->active);
	g_free (theme->accent_css);
	g_free (theme->fonts_css);

	G_OBJECT_CLASS (dx_theme_parent_class)->finalize (object);
}

static void
dx_theme_class_init (DxThemeClass *klass)
{
	GObjectClass *object_class = G_OBJECT_CLASS (klass);

	object_class->get_property = dx_theme_get_property;
	object_class->dispose = dx_theme_dispose;
	object_class->finalize = dx_theme_finalize;

	properties[PROP_ACTIVE_THEME] = g_param_spec_string (
		"active-theme", NULL, NULL, NULL,
		G_PARAM_READABLE | G_PARAM_EXPLICIT_NOTIFY | G_PARAM_STATIC_STRINGS);

	g_object_class_install_properties (object_class, N_PROPS, properties);
}

static void
dx_theme_init (DxTheme *theme)
{
}

DxTheme *
dx_theme_new (GSettings *settings,
	      const gchar *themes_dir)
{
	DxTheme *theme;

	g_return_val_if_fail (G_IS_SETTINGS (settings), NULL);

	theme = g_object_new (DX_TYPE_THEME, NULL);
	theme->settings = g_object_ref (settings);
	theme->themes_dir = g_strdup (themes_dir);
	theme->changed_id = g_signal_connect (settings, "changed", G_CALLBACK (settings_changed_cb), theme);

	update_palette (theme);
	update_fonts (theme);

	return theme;
}

const gchar *
dx_theme_get_active (DxTheme *theme)
{
	g_return_val_if_fail (DX_IS_THEME (theme), NULL);

	return theme->active;
}

const gchar *
dx_theme_get_themes_dir (DxTheme *theme)
{
	g_return_val_if_fail (DX_IS_THEME (theme), NULL);

	return theme->themes_dir;
}

const gchar *
dx_theme_get_accent_css (DxTheme *theme)
{
	g_return_val_if_fail (DX_IS_THEME (theme), NULL);

	return theme->accent_css;
}

void
dx_theme_attach_screen (DxTheme *theme,
			GdkScreen *screen)
{
	g_autofree gchar *base = NULL;

	g_return_if_fail (DX_IS_THEME (theme));
	g_return_if_fail (GDK_IS_SCREEN (screen));

	if (theme->screen)
		return;

	theme->screen = g_object_ref (screen);
	theme->palette = gtk_css_provider_new ();
	theme->base = gtk_css_provider_new ();
	theme->accent = gtk_css_provider_new ();
	theme->fonts = gtk_css_provider_new ();
	theme->bridge = gtk_css_provider_new ();

	/* Palette first so base.css resolves @dx_* when it is parsed. */
	update_palette (theme);
	base = theme_path (theme, "base.css");
	if (base)
		load_provider (theme->base, base, NULL);
	else
		g_warning ("dxbh-omarchy: no themes directory; the mail window keeps the GTK theme");
	update_accent (theme);
	update_fonts (theme);
	load_provider (theme->bridge, NULL, named_color_bridge);

	gtk_style_context_add_provider_for_screen (screen, GTK_STYLE_PROVIDER (theme->bridge),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
	gtk_style_context_add_provider_for_screen (screen, GTK_STYLE_PROVIDER (theme->palette),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
	gtk_style_context_add_provider_for_screen (screen, GTK_STYLE_PROVIDER (theme->base),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
	gtk_style_context_add_provider_for_screen (screen, GTK_STYLE_PROVIDER (theme->accent),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
	gtk_style_context_add_provider_for_screen (screen, GTK_STYLE_PROVIDER (theme->fonts),
		GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
}

void
dx_theme_track_window (DxTheme *theme,
		       GtkWidget *toplevel)
{
	g_return_if_fail (DX_IS_THEME (theme));
	g_return_if_fail (GTK_IS_WIDGET (toplevel));

	if (!g_slist_find (theme->windows, toplevel)) {
		theme->windows = g_slist_prepend (theme->windows, toplevel);
		g_object_weak_ref (G_OBJECT (toplevel), window_destroyed_cb, theme);
	}

	apply_density (theme, toplevel);
}
