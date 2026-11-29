/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-test-util.h"

#include <gtk/gtk.h>
#include <glib/gstdio.h>

static GTestDBus *test_bus;

GSettings *
dx_test_settings (void)
{
	GSettings *settings = g_settings_new ("org.dxbh.EvolutionMail");
	g_autoptr (GSettingsSchema) schema = NULL;
	g_auto (GStrv) keys = NULL;
	guint i;

	g_object_get (settings, "settings-schema", &schema, NULL);
	keys = g_settings_schema_list_keys (schema);
	for (i = 0; keys[i]; i++)
		g_settings_reset (settings, keys[i]);

	return settings;
}

gboolean
dx_test_bus_up (void)
{
	g_autofree gchar *daemon = g_find_program_in_path ("dbus-daemon");

	if (test_bus)
		return TRUE;
	if (!daemon)
		return FALSE;

	test_bus = g_test_dbus_new (G_TEST_DBUS_NONE);
	g_test_dbus_up (test_bus);

	return TRUE;
}

void
dx_test_bus_down (void)
{
	if (!test_bus)
		return;

	g_test_dbus_down (test_bus);
	g_clear_object (&test_bus);
}

GDBusConnection *
dx_test_bus_connect (void)
{
	GError *error = NULL;
	GDBusConnection *connection;

	g_assert_nonnull (test_bus);
	connection = g_dbus_connection_new_for_address_sync (g_test_dbus_get_bus_address (test_bus),
		G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT | G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION,
		NULL, NULL, &error);
	g_assert_no_error (error);

	return connection;
}

static gboolean
timeout_cb (gpointer user_data)
{
	*(gboolean *) user_data = TRUE;

	return G_SOURCE_REMOVE;
}

gboolean
dx_test_wait_flag (gboolean *flag,
		   guint timeout_ms)
{
	gboolean timed_out = FALSE;
	guint id = g_timeout_add (timeout_ms, timeout_cb, &timed_out);

	while (!*flag && !timed_out)
		g_main_context_iteration (NULL, TRUE);

	if (!timed_out)
		g_source_remove (id);

	return *flag;
}

gchar *
dx_test_tmpdir (void)
{
	GError *error = NULL;
	gchar *dir = g_dir_make_tmp ("dxbh-omarchy-test-XXXXXX", &error);

	g_assert_no_error (error);

	return dir;
}

void
dx_test_rm_rf (const gchar *path)
{
	GDir *dir;
	const gchar *name;

	if (!path)
		return;

	if (g_file_test (path, G_FILE_TEST_IS_DIR) && !g_file_test (path, G_FILE_TEST_IS_SYMLINK)) {
		dir = g_dir_open (path, 0, NULL);
		while (dir && (name = g_dir_read_name (dir))) {
			g_autofree gchar *child = g_build_filename (path, name, NULL);

			dx_test_rm_rf (child);
		}
		if (dir)
			g_dir_close (dir);
		g_rmdir (path);
	} else {
		g_unlink (path);
	}
}

gboolean
dx_test_have_display (void)
{
	static gint have = -1;

	if (have < 0)
		have = gtk_init_check (NULL, NULL) ? 1 : 0;

	return have == 1;
}
