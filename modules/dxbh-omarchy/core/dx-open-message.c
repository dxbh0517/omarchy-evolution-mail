/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-open-message.h"

gchar *
dx_open_message_uri (const gchar *folder_uri,
		     const gchar *uid)
{
	g_autofree gchar *escaped = NULL;

	if (!folder_uri || !g_str_has_prefix (folder_uri, "folder:") || !uid || !*uid)
		return NULL;

	/* Patch 0003 splits at the last '?', so the uid must not contain one. */
	escaped = g_uri_escape_string (uid, NULL, FALSE);

	return g_strconcat (folder_uri, "?uid=", escaped, NULL);
}

gboolean
dx_open_message_unpack (GVariant *parameter,
			const gchar **folder_uri,
			const gchar **uid)
{
	const gchar *f = NULL, *u = NULL;

	if (!parameter || !g_variant_is_of_type (parameter, G_VARIANT_TYPE (DX_OPEN_MESSAGE_TYPE)))
		return FALSE;

	g_variant_get (parameter, "(&s&s)", &f, &u);
	if (!*f || !*u)
		return FALSE;

	if (folder_uri)
		*folder_uri = f;
	if (uid)
		*uid = u;

	return TRUE;
}

typedef struct {
	DxOpenMessageFunc func;
	gpointer user_data;
} ActionData;

static void
activate_cb (GSimpleAction *action,
	     GVariant *parameter,
	     gpointer user_data)
{
	ActionData *data = user_data;
	const gchar *folder_uri, *uid;

	if (!dx_open_message_unpack (parameter, &folder_uri, &uid)) {
		g_warning ("dxbh-omarchy: open-message needs (folderUri, uid)");
		return;
	}

	data->func (folder_uri, uid, data->user_data);
}

static void
action_data_free (gpointer data,
		  GClosure *closure)
{
	g_free (data);
}

GSimpleAction *
dx_open_message_action_new (DxOpenMessageFunc func,
			    gpointer user_data)
{
	GSimpleAction *action;
	ActionData *data;

	g_return_val_if_fail (func != NULL, NULL);

	action = g_simple_action_new (DX_OPEN_MESSAGE_ACTION, G_VARIANT_TYPE (DX_OPEN_MESSAGE_TYPE));
	data = g_new0 (ActionData, 1);
	data->func = func;
	data->user_data = user_data;
	g_signal_connect_data (action, "activate", G_CALLBACK (activate_cb), data, action_data_free, 0);

	return action;
}
