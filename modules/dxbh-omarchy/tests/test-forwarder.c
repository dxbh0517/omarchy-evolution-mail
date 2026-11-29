/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* A fake primary owns org.dxbh.Test.App and exports the GApplication D-Bus
 * interfaces; the forwarder owns org.dxbh.Test.Gnome on the same connection
 * (as in the app). A third connection plays packaged Evolution. */
#include "dx-forwarder.h"
#include "dx-test-util.h"

#define APP_NAME "org.dxbh.Test.App"
#define APP_PATH "/org/dxbh/Test/App"
#define GNOME_NAME "org.dxbh.Test.Gnome"
#define GNOME_PATH "/org/dxbh/Test/Gnome"

static const gchar app_xml[] =
	"<node>"
	"  <interface name='org.freedesktop.Application'>"
	"    <method name='Activate'><arg type='a{sv}' direction='in'/></method>"
	"    <method name='Open'><arg type='as' direction='in'/><arg type='a{sv}' direction='in'/></method>"
	"    <method name='ActivateAction'><arg type='s' direction='in'/><arg type='av' direction='in'/>"
	"      <arg type='a{sv}' direction='in'/></method>"
	"  </interface>"
	"  <interface name='org.gtk.Actions'>"
	"    <method name='DescribeAll'><arg type='a{s(bgav)}' direction='out'/></method>"
	"    <method name='Activate'><arg type='s' direction='in'/><arg type='av' direction='in'/>"
	"      <arg type='a{sv}' direction='in'/></method>"
	"  </interface>"
	"</node>";

typedef struct {
	GPtrArray *calls; /* "iface.method:args" */
} Fake;

static void
fake_call (GDBusConnection *connection,
	   const gchar *sender,
	   const gchar *object_path,
	   const gchar *interface_name,
	   const gchar *method_name,
	   GVariant *parameters,
	   GDBusMethodInvocation *invocation,
	   gpointer user_data)
{
	Fake *fake = user_data;
	g_autofree gchar *args = g_variant_print (parameters, FALSE);

	g_ptr_array_add (fake->calls, g_strdup_printf ("%s.%s:%s", interface_name, method_name, args));

	if (g_str_equal (method_name, "DescribeAll")) {
		GVariantBuilder b;

		g_variant_builder_init (&b, G_VARIANT_TYPE ("a{s(bgav)}"));
		g_variant_builder_add (&b, "{s(bgav)}", "handle-uris", TRUE, "as", NULL);
		g_dbus_method_invocation_return_value (invocation, g_variant_new ("(a{s(bgav)})", &b));
	} else if (g_str_equal (method_name, "ActivateAction")) {
		g_dbus_method_invocation_return_dbus_error (invocation,
			"org.freedesktop.DBus.Error.InvalidArgs", "no such action");
	} else {
		g_dbus_method_invocation_return_value (invocation, NULL);
	}
}

static const GDBusInterfaceVTable fake_vtable = { fake_call, NULL, NULL, { 0 } };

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
      const gchar *iface,
      const gchar *method,
      GVariant *params,
      GError **error)
{
	Reply r = { FALSE, NULL, NULL };

	/* Async + main loop: the forwarder answers from this thread's context. */
	g_dbus_connection_call (client, GNOME_NAME, GNOME_PATH, iface, method, params, NULL,
		G_DBUS_CALL_FLAGS_NONE, 5000, NULL, reply_cb, &r);
	g_assert_true (dx_test_wait_flag (&r.done, 6000));
	if (r.error)
		g_propagate_error (error, r.error);

	return r.reply;
}

static void
test_forward (void)
{
	g_autoptr (GDBusConnection) app = NULL;
	g_autoptr (GDBusConnection) packaged = NULL;
	g_autoptr (GDBusConnection) rival = NULL;
	GDBusNodeInfo *node;
	DxForwarder *forwarder, *second;
	Fake fake;
	GError *error = NULL;
	GVariant *reply;
	guint i, ids[2];

	if (!dx_test_bus_up ()) {
		g_test_skip ("dbus-daemon not available");
		return;
	}

	fake.calls = g_ptr_array_new_with_free_func (g_free);
	app = dx_test_bus_connect ();
	packaged = dx_test_bus_connect ();
	rival = dx_test_bus_connect ();

	node = g_dbus_node_info_new_for_xml (app_xml, &error);
	g_assert_no_error (error);
	for (i = 0; i < 2; i++) {
		ids[i] = g_dbus_connection_register_object (app, APP_PATH, node->interfaces[i],
			&fake_vtable, &fake, NULL, &error);
		g_assert_no_error (error);
	}
	{
		g_autoptr (GVariant) r = g_dbus_connection_call_sync (app, "org.freedesktop.DBus",
			"/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
			g_variant_new ("(su)", APP_NAME, 4u), NULL, G_DBUS_CALL_FLAGS_NONE, -1, NULL, &error);
		g_assert_no_error (error);
	}

	forwarder = dx_forwarder_new (app, GNOME_NAME, GNOME_PATH, APP_NAME, APP_PATH);
	g_assert_true (dx_forwarder_start (forwarder, &error));
	g_assert_no_error (error);
	g_assert_true (dx_forwarder_start (forwarder, &error)); /* idempotent */

	/* A remote GApplication: DescribeAll, then Activate, then handle-uris. */
	reply = call (packaged, "org.gtk.Actions", "DescribeAll", NULL, &error);
	g_assert_no_error (error);
	g_assert_true (g_variant_is_of_type (reply, G_VARIANT_TYPE ("(a{s(bgav)})")));
	g_variant_unref (reply);

	reply = call (packaged, "org.freedesktop.Application", "Activate",
		g_variant_new_parsed ("({'activation-token': <'tok'>},)"), &error);
	g_assert_no_error (error);
	g_variant_unref (reply);

	reply = call (packaged, "org.gtk.Actions", "Activate",
		g_variant_new_parsed ("('handle-uris', [<['mailto:a@example.invalid']>], @a{sv} {})"), &error);
	g_assert_no_error (error);
	g_variant_unref (reply);

	/* Errors come back unchanged. */
	reply = call (packaged, "org.freedesktop.Application", "ActivateAction",
		g_variant_new_parsed ("('nope', @av [], @a{sv} {})"), &error);
	g_assert_null (reply);
	g_assert_error (error, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS);
	g_clear_error (&error);

	/* Interfaces the target does not export surface as errors, not hangs. */
	reply = call (packaged, "org.gtk.Application", "Activate", g_variant_new_parsed ("(@a{sv} {},)"), &error);
	g_assert_null (reply);
	g_assert_nonnull (error);
	g_clear_error (&error);

	g_assert_cmpuint (fake.calls->len, ==, 4);
	g_assert_cmpstr (g_ptr_array_index (fake.calls, 0), ==, "org.gtk.Actions.DescribeAll:()");
	g_assert_cmpstr (g_ptr_array_index (fake.calls, 1), ==,
		"org.freedesktop.Application.Activate:({'activation-token': <'tok'>},)");
	g_assert_cmpstr (g_ptr_array_index (fake.calls, 2), ==,
		"org.gtk.Actions.Activate:('handle-uris', [<['mailto:a@example.invalid']>], {})");
	g_assert_cmpuint (dx_forwarder_get_n_forwarded (forwarder), ==, 5);

	/* Someone else cannot take the name while we hold it. */
	second = dx_forwarder_new (rival, GNOME_NAME, "/other", APP_NAME, APP_PATH);
	g_assert_false (dx_forwarder_start (second, &error));
	g_assert_error (error, DX_FORWARDER_ERROR, DX_FORWARDER_ERROR_NAME_TAKEN);
	g_clear_error (&error);
	dx_forwarder_free (second);

	/* Free releases the name. */
	dx_forwarder_free (forwarder);
	{
		g_autoptr (GVariant) r = g_dbus_connection_call_sync (rival, "org.freedesktop.DBus",
			"/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
			g_variant_new ("(s)", GNOME_NAME), G_VARIANT_TYPE ("(b)"), G_DBUS_CALL_FLAGS_NONE, -1, NULL, &error);
		gboolean has;

		g_assert_no_error (error);
		g_variant_get (r, "(b)", &has);
		g_assert_false (has);
	}

	for (i = 0; i < 2; i++)
		g_dbus_connection_unregister_object (app, ids[i]);
	g_dbus_node_info_unref (node);
	g_ptr_array_unref (fake.calls);
}

int
main (int argc,
      char **argv)
{
	gint rc;

	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/forwarder/forward", test_forward);

	rc = g_test_run ();
	dx_test_bus_down ();

	return rc;
}
