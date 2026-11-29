/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-notify.h"
#include "dx-open-message.h"

#include <glib/gi18n-lib.h>
#include <gtk/gtk.h>
#include <canberra-gtk.h>

#define DX_APP_ICON "org.dxbh.EvolutionMail"

struct _DxNotifier {
	GApplication *application;
	GSettings *settings;
	GVariant *last; /* a{sv}, sunk */
	gchar *last_key;
	DxSoundFunc sound_func;
	gpointer sound_data;
};

gchar *
dx_notify_default_action (const gchar *folder_uri,
			  const gchar *uid)
{
	g_return_val_if_fail (folder_uri != NULL && uid != NULL, NULL);

	return g_action_print_detailed_name ("app." DX_OPEN_MESSAGE_ACTION,
		g_variant_new ("(ss)", folder_uri, uid));
}

gchar *
dx_notify_message_id (const gchar *folder_uri,
		      const gchar *uid)
{
	g_autofree gchar *key = g_strconcat (folder_uri ? folder_uri : "", "\n", uid ? uid : "", NULL);
	g_autofree gchar *sum = g_compute_checksum_for_string (G_CHECKSUM_SHA1, key, -1);

	return g_strconcat ("new-mail-", sum, NULL);
}

gchar *
dx_notify_ellipsize (const gchar *text,
		     guint max_chars)
{
	g_autofree gchar *valid = g_utf8_make_valid (text ? text : "", -1);
	GString *out = g_string_new (NULL);
	const gchar *p;
	gboolean space = FALSE;
	guint n = 0;

	for (p = valid; *p; p = g_utf8_next_char (p)) {
		gunichar c = g_utf8_get_char (p);

		if (g_unichar_isspace (c) || g_unichar_iscntrl (c)) {
			space = out->len > 0;
			continue;
		}
		if (n >= max_chars) {
			g_string_append (out, "…");
			break;
		}
		if (space) {
			g_string_append_c (out, ' ');
			n++;
			space = FALSE;
			if (n >= max_chars) {
				g_string_append (out, "…");
				break;
			}
		}
		g_string_append_unichar (out, c);
		n++;
	}

	return g_string_free (out, FALSE);
}

gboolean
dx_notify_play_sound (const gchar *event_id,
		      gpointer user_data)
{
	ca_context *ctx;

	if (g_strcmp0 (g_getenv ("DXBH_EVOLUTION_MAIL_NO_SOUND"), "1") == 0)
		return FALSE;
	if (!event_id || !*event_id || !gdk_display_get_default ())
		return FALSE;

	ctx = ca_gtk_context_get ();
	if (!ctx)
		return FALSE;

	return ca_context_play (ctx, 0,
		CA_PROP_EVENT_ID, event_id,
		CA_PROP_EVENT_DESCRIPTION, "New email",
		CA_PROP_MEDIA_ROLE, "event",
		NULL) == CA_SUCCESS;
}

DxNotifier *
dx_notifier_new (GApplication *application,
		 GSettings *settings)
{
	DxNotifier *notifier;

	g_return_val_if_fail (application == NULL || G_IS_APPLICATION (application), NULL);
	g_return_val_if_fail (G_IS_SETTINGS (settings), NULL);

	notifier = g_new0 (DxNotifier, 1);
	notifier->application = application ? g_object_ref (application) : NULL;
	notifier->settings = g_object_ref (settings);
	notifier->sound_func = dx_notify_play_sound;

	return notifier;
}

void
dx_notifier_free (DxNotifier *notifier)
{
	if (!notifier)
		return;

	g_clear_object (&notifier->application);
	g_clear_object (&notifier->settings);
	g_clear_pointer (&notifier->last, g_variant_unref);
	g_free (notifier->last_key);
	g_free (notifier);
}

void
dx_notifier_set_sound_func (DxNotifier *notifier,
			    DxSoundFunc func,
			    gpointer user_data)
{
	g_return_if_fail (notifier != NULL);

	notifier->sound_func = func;
	notifier->sound_data = user_data;
}

static gboolean
maybe_sound (DxNotifier *notifier)
{
	g_autofree gchar *event = NULL;

	if (!g_settings_get_boolean (notifier->settings, "notify-sound") || !notifier->sound_func)
		return FALSE;

	event = g_settings_get_string (notifier->settings, "notify-sound-name");
	if (!*event) {
		g_free (event);
		event = g_strdup ("message-new-email");
	}

	return notifier->sound_func (event, notifier->sound_data);
}

static void
record_last (DxNotifier *notifier,
	     const gchar *id,
	     const gchar *title,
	     const gchar *body,
	     const gchar *default_action,
	     const gchar *folder_uri,
	     const gchar *uid,
	     gboolean sound)
{
	GVariantBuilder b;

	g_variant_builder_init (&b, G_VARIANT_TYPE_VARDICT);
	g_variant_builder_add (&b, "{sv}", "id", g_variant_new_string (id));
	g_variant_builder_add (&b, "{sv}", "title", g_variant_new_string (title));
	g_variant_builder_add (&b, "{sv}", "body", g_variant_new_string (body));
	g_variant_builder_add (&b, "{sv}", "default-action", g_variant_new_string (default_action));
	g_variant_builder_add (&b, "{sv}", "folder-uri", g_variant_new_string (folder_uri ? folder_uri : ""));
	g_variant_builder_add (&b, "{sv}", "uid", g_variant_new_string (uid ? uid : ""));
	g_variant_builder_add (&b, "{sv}", "sound", g_variant_new_boolean (sound));

	g_clear_pointer (&notifier->last, g_variant_unref);
	notifier->last = g_variant_ref_sink (g_variant_builder_end (&b));
}

void
dx_notifier_new_message (DxNotifier *notifier,
			 const gchar *folder_uri,
			 const gchar *uid,
			 const gchar *from,
			 const gchar *subject)
{
	g_autofree gchar *key = NULL;
	g_autofree gchar *id = NULL;
	g_autofree gchar *title = NULL;
	g_autofree gchar *body = NULL;
	g_autofree gchar *action = NULL;
	g_autoptr (GNotification) notification = NULL;
	g_autoptr (GIcon) icon = NULL;
	gboolean sound;

	g_return_if_fail (notifier != NULL);
	g_return_if_fail (folder_uri != NULL && uid != NULL);

	key = g_strconcat (folder_uri, "\n", uid, NULL);
	if (g_strcmp0 (key, notifier->last_key) == 0)
		return;
	g_free (notifier->last_key);
	notifier->last_key = g_steal_pointer (&key);

	id = dx_notify_message_id (folder_uri, uid);
	title = dx_notify_ellipsize (from && *from ? from : "New message", 80);
	body = dx_notify_ellipsize (subject && *subject ? subject : "(no subject)", 160);
	action = dx_notify_default_action (folder_uri, uid);

	notification = g_notification_new (title);
	g_notification_set_body (notification, body);
	icon = g_themed_icon_new (DX_APP_ICON);
	g_notification_set_icon (notification, icon);
	g_notification_set_category (notification, "email.arrived");
	g_notification_set_default_action_and_target_value (notification,
		"app." DX_OPEN_MESSAGE_ACTION, g_variant_new ("(ss)", folder_uri, uid));

	if (notifier->application)
		g_application_send_notification (notifier->application, id, notification);

	sound = maybe_sound (notifier);
	record_last (notifier, id, title, body, action, folder_uri, uid, sound);
}

void
dx_notifier_new_messages (DxNotifier *notifier,
			  guint count,
			  const gchar *account_name)
{
	g_autofree gchar *title = NULL;
	g_autofree gchar *body = NULL;
	g_autoptr (GNotification) notification = NULL;
	g_autoptr (GIcon) icon = NULL;
	gboolean sound;

	g_return_if_fail (notifier != NULL);

	if (count == 0)
		return;

	g_clear_pointer (&notifier->last_key, g_free);
	title = g_strdup_printf (count == 1 ? "%u new message" : "%u new messages", count);
	body = dx_notify_ellipsize (account_name ? account_name : "", 160);

	notification = g_notification_new (title);
	if (*body)
		g_notification_set_body (notification, body);
	icon = g_themed_icon_new (DX_APP_ICON);
	g_notification_set_icon (notification, icon);
	g_notification_set_category (notification, "email.arrived");
	/* No default action: clicking activates (presents) the app. */

	if (notifier->application)
		g_application_send_notification (notifier->application, "new-mail-summary", notification);

	sound = maybe_sound (notifier);
	record_last (notifier, "new-mail-summary", title, body, "", NULL, NULL, sound);
}

void
dx_notifier_withdraw (DxNotifier *notifier,
		      const gchar *folder_uri,
		      const gchar *uid)
{
	g_autofree gchar *id = NULL;

	g_return_if_fail (notifier != NULL);

	if (!notifier->application)
		return;

	id = dx_notify_message_id (folder_uri, uid);
	g_application_withdraw_notification (notifier->application, id);
}

GVariant *
dx_notifier_dup_last (DxNotifier *notifier)
{
	g_return_val_if_fail (notifier != NULL, NULL);

	return notifier->last ? g_variant_ref (notifier->last) : NULL;
}
