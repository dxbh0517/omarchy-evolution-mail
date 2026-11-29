/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-bridge.h"
#include "dx-test-util.h"

#include <string.h>

typedef struct {
	gchar *opened;
	guint checks;
	guint presents;
	gchar *theme;
	GPtrArray *sites;
	gboolean fail_check;
} Fake;

static gboolean
fake_open (const gchar *folder_uri,
	   const gchar *uid,
	   gpointer user_data,
	   GError **error)
{
	Fake *f = user_data;

	g_free (f->opened);
	f->opened = g_strdup_printf ("%s#%s", folder_uri, uid);

	return TRUE;
}

static gboolean
fake_check (gpointer user_data,
	    GError **error)
{
	Fake *f = user_data;

	f->checks++;
	if (f->fail_check) {
		g_set_error (error, G_IO_ERROR, G_IO_ERROR_NETWORK_UNREACHABLE, "offline");
		return FALSE;
	}

	return TRUE;
}

static void
fake_present (gpointer user_data)
{
	((Fake *) user_data)->presents++;
}

static gchar *
fake_theme (gpointer user_data)
{
	return g_strdup (((Fake *) user_data)->theme);
}

static GVariant *
fake_selected (gpointer user_data)
{
	return g_variant_new ("(ss)", "folder://local/dxbh-test", "5");
}

static GVariant *
fake_last (gpointer user_data)
{
	GVariantBuilder b;

	g_variant_builder_init (&b, G_VARIANT_TYPE_VARDICT);
	g_variant_builder_add (&b, "{sv}", "default-action",
		g_variant_new_string ("app.open-message(('folder://local/dxbh-test', '5'))"));

	return g_variant_builder_end (&b);
}

static void
fake_allow (const gchar *site,
	    gpointer user_data)
{
	g_ptr_array_add (((Fake *) user_data)->sites, g_strdup (site));
}

static gboolean
fake_is_allowed (const gchar *site,
		 gpointer user_data)
{
	Fake *f = user_data;
	guint i;

	for (i = 0; i < f->sites->len; i++) {
		if (g_str_equal (g_ptr_array_index (f->sites, i), site))
			return TRUE;
	}

	return FALSE;
}

static void
fake_inject (const gchar *path,
	     GDBusMethodInvocation *invocation,
	     gpointer user_data)
{
	g_dbus_method_invocation_return_value (invocation,
		g_variant_new ("(ss)", "folder://local/dxbh-test", "77"));
}

static const DxBridgeBackend backend = {
	fake_open, fake_check, fake_present, fake_theme,
	fake_selected, fake_last, fake_allow, fake_is_allowed, fake_inject
};

typedef struct {
	gboolean done;
	GVariant *reply;
	GError *error;
} Reply;

static void
reply_cb (GObject *source,
	  GAsyncResult *result,
	  gpointer user_data)
{
	Reply *r = user_data;

	r->reply = g_dbus_connection_call_finish (G_DBUS_CONNECTION (source), result, &r->error);
	r->done = TRUE;
}

static GVariant *
call (GDBusConnection *client,
      const gchar *dest,
      const gchar *iface,
      const gchar *method,
      GVariant *params,
      GError **error)
{
	Reply r = { FALSE, NULL, NULL };

	g_dbus_connection_call (client, dest, DX_BRIDGE_PATH, iface, method, params, NULL,
		G_DBUS_CALL_FLAGS_NONE, 5000, NULL, reply_cb, &r);
	g_assert_true (dx_test_wait_flag (&r.done, 6000));
	if (r.error)
		g_propagate_error (error, r.error);

	return r.reply;
}

typedef struct {
	gboolean seen;
	gchar *value;
} Changed;

static void
props_changed_cb (GDBusConnection *connection,
		  const gchar *sender,
		  const gchar *path,
		  const gchar *iface,
		  const gchar *signal,
		  GVariant *params,
		  gpointer user_data)
{
	Changed *c = user_data;
	g_autoptr (GVariant) dict = g_variant_get_child_value (params, 1);

	g_variant_lookup (dict, "ActiveTheme", "s", &c->value);
	c->seen = TRUE;
}

static void
run_bridge (gboolean debug)
{
	g_autoptr (GDBusConnection) server = NULL;
	g_autoptr (GDBusConnection) client = NULL;
	Fake fake = { NULL, 0, 0, g_strdup ("daylight"), g_ptr_array_new_with_free_func (g_free), FALSE };
	const gchar *dest;
	DxBridge *bridge;
	GError *error = NULL;
	GVariant *reply;
	Changed changed = { FALSE, NULL };
	guint sub;

	if (!dx_test_bus_up ()) {
		g_test_skip ("dbus-daemon not available");
		return;
	}

	server = dx_test_bus_connect ();
	client = dx_test_bus_connect ();
	dest = g_dbus_connection_get_unique_name (server);

	bridge = dx_bridge_new (&backend, &fake, "0.1.0+evolution-3.62.2", debug);
	g_assert_true (dx_bridge_export (bridge, server, &error));
	g_assert_no_error (error);

	reply = call (client, dest, DX_BRIDGE_INTERFACE, "OpenMessage",
		g_variant_new ("(ss)", "folder://local/dxbh-test", "5"), &error);
	g_assert_no_error (error);
	g_variant_unref (reply);
	g_assert_cmpstr (fake.opened, ==, "folder://local/dxbh-test#5");

	reply = call (client, dest, DX_BRIDGE_INTERFACE, "OpenMessage", g_variant_new ("(ss)", "", "5"), &error);
	g_assert_null (reply);
	g_assert_error (error, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS);
	g_clear_error (&error);

	reply = call (client, dest, DX_BRIDGE_INTERFACE, "CheckMail", NULL, &error);
	g_assert_no_error (error);
	g_variant_unref (reply);
	fake.fail_check = TRUE;
	reply = call (client, dest, DX_BRIDGE_INTERFACE, "CheckMail", NULL, &error);
	g_assert_null (reply);
	g_assert_nonnull (error);
	g_clear_error (&error);
	g_assert_cmpuint (fake.checks, ==, 2);

	reply = call (client, dest, DX_BRIDGE_INTERFACE, "Present", NULL, &error);
	g_assert_no_error (error);
	g_variant_unref (reply);
	g_assert_cmpuint (fake.presents, ==, 1);

	reply = call (client, dest, "org.freedesktop.DBus.Properties", "GetAll",
		g_variant_new ("(s)", DX_BRIDGE_INTERFACE), &error);
	g_assert_no_error (error);
	{
		g_autoptr (GVariant) dict = g_variant_get_child_value (reply, 0);
		const gchar *s;

		g_assert_true (g_variant_lookup (dict, "ActiveTheme", "&s", &s));
		g_assert_cmpstr (s, ==, "daylight");
		g_assert_true (g_variant_lookup (dict, "Version", "&s", &s));
		g_assert_cmpstr (s, ==, "0.1.0+evolution-3.62.2");
	}
	g_variant_unref (reply);

	/* ActiveTheme change is signalled. */
	sub = g_dbus_connection_signal_subscribe (client, dest, "org.freedesktop.DBus.Properties",
		"PropertiesChanged", DX_BRIDGE_PATH, DX_BRIDGE_INTERFACE, G_DBUS_SIGNAL_FLAGS_NONE,
		props_changed_cb, &changed, NULL);
	/* Round-trip so the match rule is in place before the signal. */
	reply = call (client, dest, DX_BRIDGE_INTERFACE, "Present", NULL, &error);
	g_variant_unref (reply);
	g_free (fake.theme);
	fake.theme = g_strdup ("nightfall");
	dx_bridge_active_theme_changed (bridge);
	g_assert_true (dx_test_wait_flag (&changed.seen, 5000));
	g_assert_cmpstr (changed.value, ==, "nightfall");
	g_dbus_connection_signal_unsubscribe (client, sub);

	/* Debug members only with DXBH_EVOLUTION_MAIL_DEBUG=1. */
	reply = call (client, dest, DX_BRIDGE_INTERFACE, "IsSiteAllowed", g_variant_new ("(s)", "example.test"), &error);
	if (!debug) {
		g_assert_null (reply);
		g_assert_error (error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_METHOD);
		g_clear_error (&error);
	} else {
		gboolean allowed = TRUE;
		const gchar *s1, *s2;
		g_autoptr (GVariant) dict = NULL;

		g_assert_no_error (error);
		g_variant_get (reply, "(b)", &allowed);
		g_assert_false (allowed);
		g_variant_unref (reply);

		reply = call (client, dest, DX_BRIDGE_INTERFACE, "AllowSite", g_variant_new ("(s)", "example.test"), &error);
		g_assert_no_error (error);
		g_variant_unref (reply);
		reply = call (client, dest, DX_BRIDGE_INTERFACE, "IsSiteAllowed", g_variant_new ("(s)", "example.test"), &error);
		g_variant_get (reply, "(b)", &allowed);
		g_assert_true (allowed);
		g_variant_unref (reply);

		reply = call (client, dest, DX_BRIDGE_INTERFACE, "SelectedMessage", NULL, &error);
		g_assert_no_error (error);
		g_variant_get (reply, "(&s&s)", &s1, &s2);
		g_assert_cmpstr (s2, ==, "5");
		g_variant_unref (reply);

		reply = call (client, dest, DX_BRIDGE_INTERFACE, "LastNotification", NULL, &error);
		g_assert_no_error (error);
		dict = g_variant_get_child_value (reply, 0);
		g_assert_true (g_variant_lookup (dict, "default-action", "&s", &s1));
		g_assert_true (g_str_has_prefix (s1, "app.open-message("));
		g_variant_unref (reply);

		reply = call (client, dest, DX_BRIDGE_INTERFACE, "InjectLocalMessage",
			g_variant_new ("(s)", "/nonexistent/x.eml"), &error);
		g_assert_null (reply);
		g_assert_error (error, G_IO_ERROR, G_IO_ERROR_NOT_FOUND);
		g_clear_error (&error);

		{
			g_autofree gchar *fixtures = g_strdup (g_getenv ("DX_TEST_FIXTURES"));
			g_autofree gchar *eml = fixtures ? g_build_filename (fixtures, "eml", "new-1.eml", NULL) : NULL;

			if (eml && g_file_test (eml, G_FILE_TEST_IS_REGULAR)) {
				reply = call (client, dest, DX_BRIDGE_INTERFACE, "InjectLocalMessage",
					g_variant_new ("(s)", eml), &error);
				g_assert_no_error (error);
				g_variant_get (reply, "(&s&s)", &s1, &s2);
				g_assert_cmpstr (s2, ==, "77");
				g_variant_unref (reply);
			}
		}
	}

	/* Unexport: calls now fail. */
	dx_bridge_unexport (bridge);
	reply = call (client, dest, DX_BRIDGE_INTERFACE, "Present", NULL, &error);
	g_assert_null (reply);
	g_assert_nonnull (error);
	g_clear_error (&error);

	dx_bridge_free (bridge);
	g_free (fake.opened);
	g_free (fake.theme);
	g_free (changed.value);
	g_ptr_array_unref (fake.sites);
}

static void
test_bridge_release (void)
{
	run_bridge (FALSE);
}

static void
test_bridge_debug (void)
{
	run_bridge (TRUE);
}

static void
test_xml (void)
{
	g_assert_null (strstr (dx_bridge_introspection_xml (FALSE), "InjectLocalMessage"));
	g_assert_nonnull (strstr (dx_bridge_introspection_xml (TRUE), "InjectLocalMessage"));
	g_setenv ("DXBH_EVOLUTION_MAIL_DEBUG", "1", TRUE);
	g_assert_true (dx_bridge_debug_enabled ());
	g_setenv ("DXBH_EVOLUTION_MAIL_DEBUG", "yes", TRUE);
	g_assert_false (dx_bridge_debug_enabled ());
	g_unsetenv ("DXBH_EVOLUTION_MAIL_DEBUG");
	g_assert_false (dx_bridge_debug_enabled ());
}

int
main (int argc,
      char **argv)
{
	gint rc;

	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/bridge/xml", test_xml);
	g_test_add_func ("/bridge/release", test_bridge_release);
	g_test_add_func ("/bridge/debug", test_bridge_debug);

	rc = g_test_run ();
	dx_test_bus_down ();

	return rc;
}
