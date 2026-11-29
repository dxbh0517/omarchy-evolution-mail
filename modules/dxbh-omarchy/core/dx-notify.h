/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* New-mail notification + sound. The toast's default action is
 * app.open-message(('<folderUri>','<uid>')) (docs/CONTRACT.md); the sound is
 * the notify-sound-name event through libcanberra when notify-sound is on.
 * The stock mail-notification popup and sound are switched off by
 * data/schemas/90_dxbh.gschema.override so nothing fires twice. */
#pragma once

#include <gio/gio.h>

G_BEGIN_DECLS

/* "app.open-message(('folder://…','uid'))" */
gchar *		dx_notify_default_action	(const gchar *folder_uri,
						 const gchar *uid);
/* Stable notification id for one message. */
gchar *		dx_notify_message_id		(const gchar *folder_uri,
						 const gchar *uid);
/* Single-line, trimmed, at most @max_chars characters (… appended). */
gchar *		dx_notify_ellipsize		(const gchar *text,
						 guint max_chars);

typedef struct _DxNotifier DxNotifier;

/* @settings: org.dxbh.EvolutionMail (notify-sound, notify-sound-name). */
DxNotifier *	dx_notifier_new			(GApplication *application,
						 GSettings *settings);
void		dx_notifier_free		(DxNotifier *notifier);

/* One new message. De-duplicated: the same (folder, uid) twice in a row is
 * announced once. */
void		dx_notifier_new_message		(DxNotifier *notifier,
						 const gchar *folder_uri,
						 const gchar *uid,
						 const gchar *from,
						 const gchar *subject);
/* Several at once (no single uid): opens the app on click. */
void		dx_notifier_new_messages	(DxNotifier *notifier,
						 guint count,
						 const gchar *account_name);
/* Withdraw the toast for one message (it was read). */
void		dx_notifier_withdraw		(DxNotifier *notifier,
						 const gchar *folder_uri,
						 const gchar *uid);
/* Last notification as a{sv} (full reference), or NULL before the first one:
 * id, title, body, default-action, folder-uri, uid (s); sound (b). */
GVariant *	dx_notifier_dup_last		(DxNotifier *notifier);

/* Plays the event unless DXBH_EVOLUTION_MAIL_NO_SOUND=1 or there is no
 * display. Returns TRUE when a sound was requested. Overridable for tests. */
typedef gboolean (*DxSoundFunc)			(const gchar *event_id,
						 gpointer user_data);
void		dx_notifier_set_sound_func	(DxNotifier *notifier,
						 DxSoundFunc func,
						 gpointer user_data);
/* Default sound function (libcanberra). */
gboolean	dx_notify_play_sound		(const gchar *event_id,
						 gpointer user_data);

G_END_DECLS
