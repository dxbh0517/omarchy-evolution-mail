/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-open-message.h"
#include "dx-test-util.h"

#include <string.h>

static void
test_uri (void)
{
	g_autofree gchar *a = dx_open_message_uri ("folder://local/dxbh-test", "42");
	g_autofree gchar *b = dx_open_message_uri ("folder://1a2b3c/INBOX/Sub%20Folder", "a?b&c=d e");
	g_autofree gchar *c = dx_open_message_uri ("mailto:x@example.invalid", "1");
	g_autofree gchar *d = dx_open_message_uri ("folder://local/dxbh-test", "");
	g_autoptr (GHashTable) params = NULL;
	const gchar *q;

	g_assert_cmpstr (a, ==, "folder://local/dxbh-test?uid=42");
	g_assert_null (c);
	g_assert_null (d);

	/* Patch 0003 splits at the last '?' and decodes with g_uri_parse_params. */
	q = strrchr (b, '?');
	g_assert_nonnull (q);
	g_assert_cmpint ((gint) (q - b), ==, 34);
	g_assert_true (strncmp (b, "folder://1a2b3c/INBOX/Sub%20Folder", 34) == 0);
	params = g_uri_parse_params (q + 1, -1, "&", G_URI_PARAMS_NONE, NULL);
	g_assert_cmpstr (g_hash_table_lookup (params, "uid"), ==, "a?b&c=d e");
}

static void
test_unpack (void)
{
	g_autoptr (GVariant) good = g_variant_ref_sink (g_variant_new ("(ss)", "folder://local/x", "7"));
	g_autoptr (GVariant) empty = g_variant_ref_sink (g_variant_new ("(ss)", "folder://local/x", ""));
	g_autoptr (GVariant) wrong = g_variant_ref_sink (g_variant_new ("(s)", "x"));
	const gchar *f = NULL, *u = NULL;

	g_assert_true (dx_open_message_unpack (good, &f, &u));
	g_assert_cmpstr (f, ==, "folder://local/x");
	g_assert_cmpstr (u, ==, "7");
	g_assert_false (dx_open_message_unpack (empty, NULL, NULL));
	g_assert_false (dx_open_message_unpack (wrong, NULL, NULL));
	g_assert_false (dx_open_message_unpack (NULL, NULL, NULL));
}

typedef struct {
	gchar *folder;
	gchar *uid;
	guint calls;
} Opened;

static void
opened_cb (const gchar *folder_uri,
	   const gchar *uid,
	   gpointer user_data)
{
	Opened *o = user_data;

	g_free (o->folder);
	g_free (o->uid);
	o->folder = g_strdup (folder_uri);
	o->uid = g_strdup (uid);
	o->calls++;
}

static void
test_action (void)
{
	Opened o = { NULL, NULL, 0 };
	g_autoptr (GSimpleAction) action = dx_open_message_action_new (opened_cb, &o);
	g_autoptr (GSimpleActionGroup) group = g_simple_action_group_new ();
	g_autofree gchar *name = NULL;
	g_autoptr (GVariant) target = NULL;
	GError *error = NULL;

	g_assert_cmpstr (g_action_get_name (G_ACTION (action)), ==, "open-message");
	g_assert_true (g_variant_type_equal (g_action_get_parameter_type (G_ACTION (action)), G_VARIANT_TYPE ("(ss)")));
	g_action_map_add_action (G_ACTION_MAP (group), G_ACTION (action));

	/* The notification's detailed action round-trips into the callback. */
	g_assert_true (g_action_parse_detailed_name ("app.open-message(('folder://local/dxbh-test','9'))",
		&name, &target, &error));
	g_assert_no_error (error);
	g_assert_cmpstr (name, ==, "app.open-message");
	g_action_group_activate_action (G_ACTION_GROUP (group), "open-message", target);
	g_assert_cmpuint (o.calls, ==, 1);
	g_assert_cmpstr (o.folder, ==, "folder://local/dxbh-test");
	g_assert_cmpstr (o.uid, ==, "9");

	g_test_expect_message ("dxbh-omarchy", G_LOG_LEVEL_WARNING, "*open-message needs*");
	g_action_group_activate_action (G_ACTION_GROUP (group), "open-message", g_variant_new ("(ss)", "", ""));
	g_test_assert_expected_messages ();
	g_assert_cmpuint (o.calls, ==, 1);

	g_free (o.folder);
	g_free (o.uid);
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/open-message/uri", test_uri);
	g_test_add_func ("/open-message/unpack", test_unpack);
	g_test_add_func ("/open-message/action", test_action);

	return g_test_run ();
}
