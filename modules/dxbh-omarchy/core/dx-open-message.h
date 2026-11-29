/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* "open-message" app action, parameter (ss) = (folderUri, uid)
 * (docs/CONTRACT.md "App action"). Opening goes through the
 * folder:URI?uid=N handler from patch 0003. */
#pragma once

#include <gio/gio.h>

G_BEGIN_DECLS

#define DX_OPEN_MESSAGE_ACTION "open-message"
#define DX_OPEN_MESSAGE_TYPE "(ss)"

/* "folder://…?uid=<escaped uid>", or NULL when the input is unusable
 * (folder URI must use the folder: scheme; uid must be non-empty). */
gchar *		dx_open_message_uri		(const gchar *folder_uri,
						 const gchar *uid);
/* Borrowed strings from a (ss) parameter; FALSE when the type is wrong
 * or either string is empty. */
gboolean	dx_open_message_unpack		(GVariant *parameter,
						 const gchar **folder_uri,
						 const gchar **uid);

typedef void	(*DxOpenMessageFunc)		(const gchar *folder_uri,
						 const gchar *uid,
						 gpointer user_data);

/* The action; invalid parameters are logged and ignored. */
GSimpleAction *	dx_open_message_action_new	(DxOpenMessageFunc func,
						 gpointer user_data);

G_END_DECLS
