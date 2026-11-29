/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-guard.h"
#include "dx-test-util.h"

static void
test_decide (void)
{
	/* From outside the app (wrapper). */
	g_assert_cmpint (dx_guard_decide (NULL, NULL, NULL), ==, DX_GUARD_FREE);
	g_assert_cmpint (dx_guard_decide (":1.5", NULL, NULL), ==, DX_GUARD_FREE);
	g_assert_cmpint (dx_guard_decide (":1.5", ":1.5", NULL), ==, DX_GUARD_OURS);
	g_assert_cmpint (dx_guard_decide (":1.5", ":1.9", NULL), ==, DX_GUARD_FOREIGN);
	g_assert_cmpint (dx_guard_decide (NULL, ":1.9", NULL), ==, DX_GUARD_FOREIGN);

	/* From inside: we must own org.dxbh.EvolutionMail first. */
	g_assert_cmpint (dx_guard_decide (":1.5", NULL, ":1.5"), ==, DX_GUARD_FREE);
	g_assert_cmpint (dx_guard_decide (":1.5", ":1.5", ":1.5"), ==, DX_GUARD_OURS);
	g_assert_cmpint (dx_guard_decide (":1.5", ":1.9", ":1.5"), ==, DX_GUARD_FOREIGN);
	g_assert_cmpint (dx_guard_decide (NULL, NULL, ":1.5"), ==, DX_GUARD_NOT_PRIMARY);
	g_assert_cmpint (dx_guard_decide (":1.6", NULL, ":1.5"), ==, DX_GUARD_NOT_PRIMARY);

	g_assert_cmpstr (dx_guard_verdict_to_string (DX_GUARD_FOREIGN), ==, "foreign");
}

static void
own (GDBusConnection *connection,
     const gchar *name)
{
	g_autoptr (GVariant) reply = g_dbus_connection_call_sync (connection,
		"org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
		"RequestName", g_variant_new ("(su)", name, 4u), G_VARIANT_TYPE ("(u)"),
		G_DBUS_CALL_FLAGS_NONE, -1, NULL, NULL);
	guint32 result = 0;

	g_assert_nonnull (reply);
	g_variant_get (reply, "(u)", &result);
	g_assert_cmpuint (result, ==, 1);
}

static void
test_live (void)
{
	g_autoptr (GDBusConnection) ours = NULL;
	g_autoptr (GDBusConnection) foreign = NULL;
	g_autoptr (GDBusConnection) probe = NULL;
	GError *error = NULL;
	gchar *owner;

	if (!dx_test_bus_up ()) {
		g_test_skip ("dbus-daemon not available");
		return;
	}

	ours = dx_test_bus_connect ();
	foreign = dx_test_bus_connect ();
	probe = dx_test_bus_connect ();

	owner = dx_guard_get_name_owner (probe, "org.dxbh.Test.Missing", &error);
	g_assert_no_error (error);
	g_assert_null (owner);

	/* Not primary until we own the app name. */
	g_assert_cmpint (dx_guard_check (ours, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", TRUE, &error),
		==, DX_GUARD_NOT_PRIMARY);
	own (ours, "org.dxbh.Test.App");
	g_assert_cmpint (dx_guard_check (ours, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", TRUE, &error),
		==, DX_GUARD_FREE);
	g_assert_cmpint (dx_guard_check (probe, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", FALSE, &error),
		==, DX_GUARD_FREE);

	/* Packaged Evolution got there first. */
	own (foreign, "org.dxbh.Test.Gnome");
	g_assert_cmpint (dx_guard_check (ours, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", TRUE, &error),
		==, DX_GUARD_FOREIGN);
	g_assert_cmpint (dx_guard_check (probe, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", FALSE, &error),
		==, DX_GUARD_FOREIGN);
	g_assert_no_error (error);

	/* It quits; our forwarder takes the name: ours. */
	g_dbus_connection_close_sync (foreign, NULL, NULL);
	g_usleep (100 * 1000);
	own (ours, "org.dxbh.Test.Gnome");
	g_assert_cmpint (dx_guard_check (probe, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", FALSE, &error),
		==, DX_GUARD_OURS);
	g_assert_cmpint (dx_guard_check (ours, "org.dxbh.Test.App", "org.dxbh.Test.Gnome", TRUE, &error),
		==, DX_GUARD_OURS);
	g_assert_no_error (error);
}

int
main (int argc,
      char **argv)
{
	gint rc;

	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/guard/decide", test_decide);
	g_test_add_func ("/guard/live", test_live);

	rc = g_test_run ();
	dx_test_bus_down ();

	return rc;
}
