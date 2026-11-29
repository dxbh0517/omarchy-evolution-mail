/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-state.h"
#include "dx-test-util.h"

#include <glib/gstdio.h>
#include <string.h>
#include <sys/stat.h>

static void
test_json_string (void)
{
	g_autofree gchar *a = dx_json_string ("a\"b\\c\nd\te\x01");
	g_autofree gchar *b = dx_json_string (NULL);
	g_autofree gchar *c = dx_json_string ("Grüße ✉");
	g_autofree gchar *d = dx_iso8601_utc (1795960140); /* 2026-11-29T13:49:00Z */

	g_assert_cmpstr (a, ==, "\"a\\\"b\\\\c\\nd\\te\\u0001\"");
	g_assert_cmpstr (b, ==, "\"\"");
	g_assert_cmpstr (c, ==, "\"Grüße ✉\"");
	g_assert_cmpstr (d, ==, "2026-11-29T13:49:00Z");
}

static void
test_unread (void)
{
	DxState *state = dx_state_new ();

	g_assert_true (dx_state_set_folder_unread (state, "acc-work", "Work", "folder://acc-work/INBOX", 2));
	g_assert_false (dx_state_set_folder_unread (state, "acc-work", "Work", "folder://acc-work/INBOX", 2));
	g_assert_true (dx_state_set_folder_unread (state, "acc-home", "Home", "folder://acc-home/INBOX", 1));
	g_assert_cmpint (dx_state_get_unread_total (state), ==, 3);
	g_assert_cmpuint (dx_state_get_n_accounts (state), ==, 2);

	g_assert_true (dx_state_set_folder_unread (state, "acc-work", "Work", "folder://acc-work/INBOX", -4));
	g_assert_cmpint (dx_state_get_unread_total (state), ==, 1);

	g_assert_true (dx_state_remove_folder (state, "folder://acc-home/INBOX"));
	g_assert_cmpuint (dx_state_get_n_accounts (state), ==, 1);
	g_assert_cmpint (dx_state_get_unread_total (state), ==, 0);
	g_assert_false (dx_state_remove_folder (state, "folder://nope/INBOX"));

	dx_state_free (state);
}

static void
test_recent (void)
{
	DxState *state = dx_state_new ();
	g_autofree gchar *json = NULL;
	guint i;

	for (i = 0; i < 8; i++) {
		g_autofree gchar *uid = g_strdup_printf ("%u", i);

		dx_state_push_recent (state, "folder://local/dxbh-test", uid, "<m@x>", "A", "S", 1000 + i);
	}
	g_assert_cmpuint (dx_state_get_n_recent (state), ==, DX_STATE_MAX_RECENT);

	/* Same message again moves to the front, no duplicate. */
	dx_state_push_recent (state, "folder://local/dxbh-test", "5", NULL, NULL, NULL, 2000);
	g_assert_cmpuint (dx_state_get_n_recent (state), ==, DX_STATE_MAX_RECENT);

	json = dx_state_to_json (state, TRUE, 1, 0);
	g_assert_nonnull (strstr (json, "\"uid\": \"7\""));
	g_assert_null (strstr (json, "\"uid\": \"2\""));
	g_assert_true (strstr (json, "\"uid\": \"5\"") < strstr (json, "\"uid\": \"7\""));

	/* Read: unread 0 drops that folder's recent entries. */
	dx_state_set_folder_unread (state, "local", "On This Computer", "folder://local/dxbh-test", 0);
	g_assert_cmpuint (dx_state_get_n_recent (state), ==, 0);

	dx_state_free (state);
}

static void
test_json_shape (void)
{
	DxState *state = dx_state_new ();
	g_autofree gchar *on = NULL, *off = NULL, *empty = NULL;

	empty = dx_state_to_json (state, TRUE, 42, 1795960200);
	g_assert_cmpstr (empty, ==,
		"{\n"
		"  \"schema\": 1,\n"
		"  \"running\": false,\n"
		"  \"pid\": 42,\n"
		"  \"updatedAt\": \"2026-11-29T13:50:00Z\",\n"
		"  \"unreadTotal\": 0,\n"
		"  \"accounts\": [],\n"
		"  \"recent\": []\n"
		"}\n");

	dx_state_set_running (state, TRUE);
	dx_state_set_folder_unread (state, "acc \"1\"", "Work", "folder://acc/INBOX", 3);
	dx_state_push_recent (state, "folder://acc/INBOX", "17", "<a@b>", "Ann <ann@example.invalid>",
		"Hello \"there\"", 1795960140);

	on = dx_state_to_json (state, TRUE, 42, 1795960200);
	off = dx_state_to_json (state, FALSE, 42, 1795960200);
	g_assert_nonnull (strstr (on, "\"running\": true"));
	g_assert_nonnull (strstr (on, "\"unreadTotal\": 3"));
	g_assert_nonnull (strstr (on, "{ \"uid\": \"acc \\\"1\\\"\", \"name\": \"Work\", \"unread\": 3 }"));
	g_assert_nonnull (strstr (on, "\"folderUri\": \"folder://acc/INBOX\""));
	g_assert_nonnull (strstr (on, "\"messageId\": \"<a@b>\""));
	g_assert_nonnull (strstr (on, "\"date\": \"2026-11-29T13:49:00Z\""));
	/* bar-show-preview off: no sender or subject leaves the process. */
	g_assert_nonnull (strstr (off, "\"recent\": []"));
	g_assert_null (strstr (off, "Ann"));
	g_assert_null (strstr (off, "Hello"));

	/* Valid JSON: python3 is the arbiter when present. */
	{
		g_autofree gchar *py = g_find_program_in_path ("python3");
		g_autofree gchar *dir = dx_test_tmpdir ();
		g_autofree gchar *path = g_build_filename (dir, "s.json", NULL);
		const gchar *argv[] = { NULL, "-I", "-c",
			"import json,sys; d=json.load(open(sys.argv[1])); "
			"assert d['schema']==1 and d['unreadTotal']==3 and len(d['recent'])==1 "
			"and set(d['recent'][0])=={'folderUri','uid','messageId','from','subject','date'}",
			NULL, NULL };
		gint status = -1;

		if (py) {
			g_assert_true (g_file_set_contents (path, on, -1, NULL));
			argv[0] = py;
			argv[4] = path;
			g_assert_true (g_spawn_sync (NULL, (gchar **) argv, NULL, G_SPAWN_DEFAULT,
				NULL, NULL, NULL, NULL, &status, NULL));
			g_assert_true (g_spawn_check_wait_status (status, NULL));
		}
		dx_test_rm_rf (dir);
	}

	dx_state_free (state);
}

static void
test_write (void)
{
	g_autofree gchar *root = dx_test_tmpdir ();
	g_autofree gchar *dir = g_build_filename (root, "nested", "dxbh-evolution-mail", NULL);
	g_autofree gchar *path = g_build_filename (dir, "state.json", NULL);
	g_autofree gchar *contents = NULL;
	GError *error = NULL;
	GDir *d;
	const gchar *name;
	struct stat st;

	g_assert_true (dx_state_write (dir, "{\"schema\": 1}\n", &error));
	g_assert_no_error (error);
	g_assert_cmpint (g_stat (path, &st), ==, 0);
	g_assert_cmpint (st.st_mode & 0777, ==, 0600);
	g_assert_cmpint (g_stat (dir, &st), ==, 0);
	g_assert_cmpint (st.st_mode & 0777, ==, 0700);

	/* Replace: still 0600, new contents, no temp files left behind. */
	g_assert_cmpint (g_chmod (path, 0644), ==, 0);
	g_assert_true (dx_state_write (dir, "{\"schema\": 1, \"x\": 2}\n", &error));
	g_assert_cmpint (g_stat (path, &st), ==, 0);
	g_assert_cmpint (st.st_mode & 0777, ==, 0600);
	g_assert_true (g_file_get_contents (path, &contents, NULL, NULL));
	g_assert_cmpstr (contents, ==, "{\"schema\": 1, \"x\": 2}\n");
	d = g_dir_open (dir, 0, NULL);
	while ((name = g_dir_read_name (d)))
		g_assert_cmpstr (name, ==, "state.json");
	g_dir_close (d);

	dx_test_rm_rf (root);
}

static void
test_default_dir (void)
{
	g_autofree gchar *a = NULL, *b = NULL;

	g_setenv ("DXBH_EVOLUTION_MAIL_STATE_DIR", "/run/user/1/dxbh-evolution-mail-test-9", TRUE);
	a = dx_state_default_dir ();
	g_assert_cmpstr (a, ==, "/run/user/1/dxbh-evolution-mail-test-9");
	g_unsetenv ("DXBH_EVOLUTION_MAIL_STATE_DIR");
	b = dx_state_default_dir ();
	g_assert_true (g_str_has_suffix (b, "/dxbh-evolution-mail"));
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/state/json-string", test_json_string);
	g_test_add_func ("/state/unread", test_unread);
	g_test_add_func ("/state/recent", test_recent);
	g_test_add_func ("/state/json-shape", test_json_shape);
	g_test_add_func ("/state/write-atomic-0600", test_write);
	g_test_add_func ("/state/default-dir", test_default_dir);

	return g_test_run ();
}
