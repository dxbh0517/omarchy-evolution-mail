/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-notify.h"
#include "dx-test-util.h"

#include <string.h>

static void
test_default_action (void)
{
	g_autofree gchar *a = dx_notify_default_action ("folder://local/dxbh-test", "12");
	g_autofree gchar *b = dx_notify_default_action ("folder://x/it's", "a'b");
	g_autofree gchar *name = NULL;
	g_autoptr (GVariant) target = NULL;
	const gchar *f, *u;

	/* Exactly the string the integration test greps for (PLAN §4). */
	g_assert_cmpstr (a, ==, "app.open-message(('folder://local/dxbh-test', '12'))");

	g_assert_true (g_action_parse_detailed_name (b, &name, &target, NULL));
	g_variant_get (target, "(&s&s)", &f, &u);
	g_assert_cmpstr (f, ==, "folder://x/it's");
	g_assert_cmpstr (u, ==, "a'b");
}

static void
test_ids_and_text (void)
{
	g_autofree gchar *id1 = dx_notify_message_id ("folder://a/INBOX", "1");
	g_autofree gchar *id2 = dx_notify_message_id ("folder://a/INBOX", "1");
	g_autofree gchar *id3 = dx_notify_message_id ("folder://a/INBOX", "2");
	g_autofree gchar *e1 = dx_notify_ellipsize ("  Hello\n\tworld  ", 80);
	g_autofree gchar *e2 = dx_notify_ellipsize ("abcdef", 3);
	g_autofree gchar *e3 = dx_notify_ellipsize ("Grüße aus Köln", 5);

	g_assert_cmpstr (id1, ==, id2);
	g_assert_cmpstr (id1, !=, id3);
	g_assert_true (g_str_has_prefix (id1, "new-mail-"));
	g_assert_cmpstr (e1, ==, "Hello world");
	g_assert_cmpstr (e2, ==, "abc…");
	g_assert_cmpstr (e3, ==, "Grüße…");
}

typedef struct {
	guint plays;
	gchar *event;
} Sound;

static gboolean
fake_sound (const gchar *event_id,
	    gpointer user_data)
{
	Sound *s = user_data;

	s->plays++;
	g_free (s->event);
	s->event = g_strdup (event_id);

	return TRUE;
}

static void
test_notifier (void)
{
	g_autoptr (GSettings) settings = dx_test_settings ();
	DxNotifier *notifier = dx_notifier_new (NULL, settings);
	Sound s = { 0, NULL };
	g_autoptr (GVariant) last = NULL;
	const gchar *str;
	gboolean sound;

	dx_notifier_set_sound_func (notifier, fake_sound, &s);
	g_assert_null (dx_notifier_dup_last (notifier));

	dx_notifier_new_message (notifier, "folder://local/dxbh-test", "3",
		"Ann Example <ann@example.invalid>", "Quarterly\nnumbers");
	last = dx_notifier_dup_last (notifier);
	g_assert_true (g_variant_lookup (last, "default-action", "&s", &str));
	g_assert_cmpstr (str, ==, "app.open-message(('folder://local/dxbh-test', '3'))");
	g_assert_true (g_variant_lookup (last, "title", "&s", &str));
	g_assert_cmpstr (str, ==, "Ann Example <ann@example.invalid>");
	g_assert_true (g_variant_lookup (last, "body", "&s", &str));
	g_assert_cmpstr (str, ==, "Quarterly numbers");
	g_assert_true (g_variant_lookup (last, "uid", "&s", &str));
	g_assert_cmpstr (str, ==, "3");
	g_assert_true (g_variant_lookup (last, "sound", "b", &sound));
	g_assert_true (sound);
	g_assert_cmpuint (s.plays, ==, 1);
	g_assert_cmpstr (s.event, ==, "message-new-email");

	/* Same message twice (folder-changed after InjectLocalMessage): once. */
	dx_notifier_new_message (notifier, "folder://local/dxbh-test", "3", "x", "y");
	g_assert_cmpuint (s.plays, ==, 1);

	/* notify-sound off: toast still recorded, no sound. */
	g_settings_set_boolean (settings, "notify-sound", FALSE);
	dx_notifier_new_message (notifier, "folder://local/dxbh-test", "4", NULL, NULL);
	g_clear_pointer (&last, g_variant_unref);
	last = dx_notifier_dup_last (notifier);
	g_assert_true (g_variant_lookup (last, "sound", "b", &sound));
	g_assert_false (sound);
	g_assert_true (g_variant_lookup (last, "title", "&s", &str));
	g_assert_cmpstr (str, ==, "New message");
	g_assert_cmpuint (s.plays, ==, 1);

	/* Custom sound event name. */
	g_settings_set_boolean (settings, "notify-sound", TRUE);
	g_settings_set_string (settings, "notify-sound-name", "bell");
	dx_notifier_new_messages (notifier, 3, "Work");
	g_assert_cmpstr (s.event, ==, "bell");
	g_clear_pointer (&last, g_variant_unref);
	last = dx_notifier_dup_last (notifier);
	g_assert_true (g_variant_lookup (last, "title", "&s", &str));
	g_assert_cmpstr (str, ==, "3 new messages");

	dx_notifier_free (notifier);
	g_free (s.event);
}

static void
test_no_sound_env (void)
{
	g_setenv ("DXBH_EVOLUTION_MAIL_NO_SOUND", "1", TRUE);
	g_assert_false (dx_notify_play_sound ("message-new-email", NULL));
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/notify/default-action", test_default_action);
	g_test_add_func ("/notify/ids-and-text", test_ids_and_text);
	g_test_add_func ("/notify/notifier", test_notifier);
	g_test_add_func ("/notify/no-sound-env", test_no_sound_env);

	return g_test_run ();
}
