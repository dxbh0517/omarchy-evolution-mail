/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Unread state for the bar: state.json v1 (docs/CONTRACT.md). Written
 * atomically with mode 0600 to $DXBH_EVOLUTION_MAIL_STATE_DIR or
 * $XDG_RUNTIME_DIR/dxbh-evolution-mail/. */
#pragma once

#include <glib.h>

G_BEGIN_DECLS

#define DX_STATE_SCHEMA 1
#define DX_STATE_MAX_RECENT 5

typedef struct _DxState DxState;

DxState *	dx_state_new			(void);
void		dx_state_free			(DxState *state);

void		dx_state_set_running		(DxState *state,
						 gboolean running);
/* Unread count of one counted folder (an Inbox). An account's unread is the
 * sum of its folders. A count of 0 also drops that folder's recent entries
 * (they have been read). Returns TRUE when anything changed. */
gboolean	dx_state_set_folder_unread	(DxState *state,
						 const gchar *account_uid,
						 const gchar *account_name,
						 const gchar *folder_uri,
						 gint unread);
gboolean	dx_state_remove_folder		(DxState *state,
						 const gchar *folder_uri);
gint		dx_state_get_unread_total	(DxState *state);
guint		dx_state_get_n_accounts		(DxState *state);

/* Newest first, de-duplicated by (folder_uri, uid), at most 5. @date is
 * Unix time; 0 means "now". */
void		dx_state_push_recent		(DxState *state,
						 const gchar *folder_uri,
						 const gchar *uid,
						 const gchar *message_id,
						 const gchar *from,
						 const gchar *subject,
						 gint64 date);
guint		dx_state_get_n_recent		(DxState *state);

/* state.json text. "recent" is [] unless @show_preview. */
gchar *		dx_state_to_json		(DxState *state,
						 gboolean show_preview,
						 gint64 pid,
						 gint64 now);

/* $DXBH_EVOLUTION_MAIL_STATE_DIR, else $XDG_RUNTIME_DIR/dxbh-evolution-mail. */
gchar *		dx_state_default_dir		(void);
/* Creates @dir (0700) and replaces @dir/state.json atomically, mode 0600. */
gboolean	dx_state_write			(const gchar *dir,
						 const gchar *json,
						 GError **error);

/* JSON string literal (with quotes) for UTF-8 @text; NULL gives "". */
gchar *		dx_json_string			(const gchar *text);
/* "2026-11-29T13:49:00Z" */
gchar *		dx_iso8601_utc			(gint64 unix_time);

G_END_DECLS
