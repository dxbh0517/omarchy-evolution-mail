/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-evo.h"

#include <glib/gi18n-lib.h>
#include <camel/camel.h>
#include <libemail-engine/libemail-engine.h>
#include <mail/e-mail-backend.h>
#include <mail/e-mail-reader.h>
#include <mail/e-mail-remote-content.h>
#include <mail/mail-send-recv.h>
#include <shell/e-shell-content.h>
#include <shell/e-shell-view.h>

#include "dx-bridge.h"
#include "dx-domain.h"
#include "dx-forwarder.h"
#include "dx-guard.h"
#include "dx-notify.h"
#include "dx-open-message.h"
#include "dx-prefs-page.h"
#include "dx-state.h"
#include "dx-theme.h"

#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>

#define DX_SCHEMA "org.dxbh.EvolutionMail"
#define DX_QDATA "dxbh-omarchy"
#define DX_DEBUG_FOLDER "dxbh-test"
#define DX_STATE_WRITE_DELAY_MS 200

struct _DxOmarchy {
	EShell *shell;          /* not ref'd: we live as long as the shell extension */
	GSettings *settings;
	DxTheme *theme;
	DxNotifier *notifier;
	DxBridge *bridge;
	DxForwarder *forwarder;
	DxState *state;
	gchar *state_dir;
	gboolean debug;
	gboolean started;

	MailFolderCache *folder_cache;
	EMailBackend *mail_backend;

	guint state_write_id;
	GSList *handler_ids;    /* (gpointer instance, gulong id) pairs, see connect() */
};

/* ------------------------------------------------------------------------ */
/* helpers */

typedef struct {
	gpointer instance;
	gulong id;
} Handler;

static void
track (DxOmarchy *self,
       gpointer instance,
       gulong id)
{
	Handler *h = g_new0 (Handler, 1);

	h->instance = instance;
	h->id = id;
	self->handler_ids = g_slist_prepend (self->handler_ids, h);
}

static EMailSession *
mail_session (DxOmarchy *self)
{
	return self->mail_backend ? e_mail_backend_get_session (self->mail_backend) : NULL;
}

static gboolean
is_our_app (DxOmarchy *self)
{
	return g_strcmp0 (g_application_get_application_id (G_APPLICATION (self->shell)), DX_BUS_NAME) == 0;
}

/* ------------------------------------------------------------------------ */
/* state.json */

static gboolean
state_write_cb (gpointer user_data)
{
	DxOmarchy *self = user_data;
	g_autofree gchar *json = NULL;
	GError *error = NULL;

	self->state_write_id = 0;
	json = dx_state_to_json (self->state,
		g_settings_get_boolean (self->settings, "bar-show-preview"),
		(gint64) getpid (), g_get_real_time () / G_USEC_PER_SEC);

	if (!dx_state_write (self->state_dir, json, &error)) {
		g_warning ("dxbh-omarchy: %s", error->message);
		g_clear_error (&error);
	}

	return G_SOURCE_REMOVE;
}

static void
state_schedule_write (DxOmarchy *self)
{
	if (!self->state_write_id)
		self->state_write_id = g_timeout_add (DX_STATE_WRITE_DELAY_MS, state_write_cb, self);
}

static void
state_write_now (DxOmarchy *self)
{
	g_clear_handle_id (&self->state_write_id, g_source_remove);
	state_write_cb (self);
}

/* ------------------------------------------------------------------------ */
/* mail folder cache: unread counts and new mail */

static gboolean
folder_is_counted (DxOmarchy *self,
		   CamelStore *store,
		   const gchar *folder_name)
{
	CamelFolderInfoFlags flags = 0;

	if (!store || !folder_name || CAMEL_IS_VEE_STORE (store))
		return FALSE;

	if (self->debug && g_strcmp0 (camel_service_get_uid (CAMEL_SERVICE (store)), "local") == 0 &&
	    g_strcmp0 (folder_name, DX_DEBUG_FOLDER) == 0)
		return TRUE;

	if (mail_folder_cache_get_folder_info_flags (self->folder_cache, store, folder_name, &flags))
		return (flags & CAMEL_FOLDER_TYPE_MASK) == CAMEL_FOLDER_TYPE_INBOX;

	/* Not cached yet: IMAP and friends name it INBOX. */
	return g_ascii_strcasecmp (folder_name, "INBOX") == 0;
}

static void
folder_unread_updated_cb (MailFolderCache *cache,
			  CamelStore *store,
			  const gchar *folder_name,
			  gint unread,
			  DxOmarchy *self)
{
	g_autofree gchar *uri = NULL;
	g_autofree gchar *name = NULL;

	if (!folder_is_counted (self, store, folder_name))
		return;

	uri = e_mail_folder_uri_build (store, folder_name);
	name = camel_service_dup_display_name (CAMEL_SERVICE (store));
	if (dx_state_set_folder_unread (self->state, camel_service_get_uid (CAMEL_SERVICE (store)),
					name, uri, unread))
		state_schedule_write (self);
}

static void
folder_gone_cb (MailFolderCache *cache,
		CamelStore *store,
		const gchar *folder_name,
		DxOmarchy *self)
{
	g_autofree gchar *uri = NULL;

	if (!store || !folder_name)
		return;

	uri = e_mail_folder_uri_build (store, folder_name);
	if (dx_state_remove_folder (self->state, uri))
		state_schedule_write (self);
}

static void
folder_renamed_cb (MailFolderCache *cache,
		   CamelStore *store,
		   const gchar *old_name,
		   const gchar *new_name,
		   DxOmarchy *self)
{
	folder_gone_cb (cache, store, old_name, self);
}

static void
folder_changed_cb (MailFolderCache *cache,
		   CamelStore *store,
		   const gchar *folder_name,
		   gint new_messages,
		   const gchar *msg_uid,
		   const gchar *msg_sender,
		   const gchar *msg_subject,
		   DxOmarchy *self)
{
	g_autofree gchar *uri = NULL;

	if (new_messages <= 0 || !folder_is_counted (self, store, folder_name))
		return;

	uri = e_mail_folder_uri_build (store, folder_name);

	if (new_messages == 1 && msg_uid) {
		dx_notifier_new_message (self->notifier, uri, msg_uid, msg_sender, msg_subject);
		/* Message-ID is not in the summary signal; the bar does not need it. */
		dx_state_push_recent (self->state, uri, msg_uid, NULL, msg_sender, msg_subject, 0);
		state_schedule_write (self);
	} else {
		g_autofree gchar *name = camel_service_dup_display_name (CAMEL_SERVICE (store));

		dx_notifier_new_messages (self->notifier, (guint) new_messages, name);
	}
}

static void
connect_folder_cache (DxOmarchy *self)
{
	EShellBackend *backend = e_shell_get_backend_by_name (self->shell, "mail");
	EMailSession *session;

	if (!backend || !E_IS_MAIL_BACKEND (backend)) {
		g_warning ("dxbh-omarchy: no mail backend; unread counts are not published");
		return;
	}

	self->mail_backend = E_MAIL_BACKEND (backend);
	session = e_mail_backend_get_session (self->mail_backend);
	self->folder_cache = g_object_ref (e_mail_session_get_folder_cache (session));

	track (self, self->folder_cache, g_signal_connect (self->folder_cache, "folder-unread-updated",
		G_CALLBACK (folder_unread_updated_cb), self));
	track (self, self->folder_cache, g_signal_connect (self->folder_cache, "folder-changed",
		G_CALLBACK (folder_changed_cb), self));
	track (self, self->folder_cache, g_signal_connect (self->folder_cache, "folder-unavailable",
		G_CALLBACK (folder_gone_cb), self));
	track (self, self->folder_cache, g_signal_connect (self->folder_cache, "folder-deleted",
		G_CALLBACK (folder_gone_cb), self));
	track (self, self->folder_cache, g_signal_connect (self->folder_cache, "folder-renamed",
		G_CALLBACK (folder_renamed_cb), self));
}

/* ------------------------------------------------------------------------ */
/* open-message */

static gboolean
open_message (DxOmarchy *self,
	      const gchar *folder_uri,
	      const gchar *uid,
	      GError **error)
{
	g_autofree gchar *uri = dx_open_message_uri (folder_uri, uid);
	const gchar *uris[2] = { NULL, NULL };

	if (!uri) {
		g_set_error (error, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS,
			"Not a folder URI and uid: %s, %s", folder_uri, uid);
		return FALSE;
	}

	/* Present (or create) a window first; the folder: handler (patch 0003)
	 * selects the folder in it and then the message once the list is built. */
	g_application_activate (G_APPLICATION (self->shell));

	uris[0] = uri;
	if (e_shell_handle_uris (self->shell, uris, FALSE, FALSE) == 0) {
		g_set_error (error, G_IO_ERROR, G_IO_ERROR_NOT_FOUND, "Could not open %s", uri);
		return FALSE;
	}

	return TRUE;
}

static void
open_message_action_cb (const gchar *folder_uri,
			const gchar *uid,
			gpointer user_data)
{
	GError *error = NULL;

	if (!open_message (user_data, folder_uri, uid, &error)) {
		g_warning ("dxbh-omarchy: open-message: %s", error->message);
		g_clear_error (&error);
	}
}

/* ------------------------------------------------------------------------ */
/* Bridge backend */

static gboolean
bridge_open_message (const gchar *folder_uri,
		     const gchar *uid,
		     gpointer user_data,
		     GError **error)
{
	return open_message (user_data, folder_uri, uid, error);
}

static gboolean
bridge_check_mail (gpointer user_data,
		   GError **error)
{
	DxOmarchy *self = user_data;
	EMailSession *session = mail_session (self);

	if (!session) {
		g_set_error_literal (error, G_IO_ERROR, G_IO_ERROR_NOT_INITIALIZED, "Mail is not ready yet");
		return FALSE;
	}

	mail_send_receive (e_shell_get_active_window (self->shell), session);

	return TRUE;
}

static void
bridge_present (gpointer user_data)
{
	DxOmarchy *self = user_data;

	g_application_activate (G_APPLICATION (self->shell));
}

static gchar *
bridge_dup_active_theme (gpointer user_data)
{
	DxOmarchy *self = user_data;

	return g_strdup (dx_theme_get_active (self->theme));
}

static GVariant *
bridge_selected_message (gpointer user_data)
{
	DxOmarchy *self = user_data;
	GtkWindow *window = e_shell_get_active_window (self->shell);
	EShellView *view;
	EShellContent *content;
	g_autoptr (GObject) mail_view = NULL;
	g_autoptr (CamelFolder) folder = NULL;
	g_autofree gchar *folder_uri = NULL;
	GPtrArray *uids;
	GVariant *result;

	if (!E_IS_SHELL_WINDOW (window))
		return NULL;

	view = e_shell_window_peek_shell_view (E_SHELL_WINDOW (window), "mail");
	if (!view)
		return NULL;

	content = e_shell_view_get_shell_content (view);
	/* EMailShellContent is private; its "mail-view" property is not. */
	if (!content || !g_object_class_find_property (G_OBJECT_GET_CLASS (content), "mail-view"))
		return NULL;
	g_object_get (content, "mail-view", &mail_view, NULL);
	if (!mail_view || !E_IS_MAIL_READER (mail_view))
		return NULL;

	folder = e_mail_reader_ref_folder (E_MAIL_READER (mail_view));
	if (folder)
		folder_uri = e_mail_folder_uri_from_folder (folder);

	uids = e_mail_reader_get_selected_uids (E_MAIL_READER (mail_view));
	result = g_variant_new ("(ss)", folder_uri ? folder_uri : "",
		uids && uids->len > 0 ? (const gchar *) g_ptr_array_index (uids, 0) : "");
	if (uids)
		g_ptr_array_unref (uids);

	return result;
}

static GVariant *
bridge_last_notification (gpointer user_data)
{
	return dx_notifier_dup_last (((DxOmarchy *) user_data)->notifier);
}

static EMailRemoteContent *
remote_content (DxOmarchy *self)
{
	return self->mail_backend ? e_mail_backend_get_remote_content (self->mail_backend) : NULL;
}

static void
bridge_allow_site (const gchar *site,
		   gpointer user_data)
{
	EMailRemoteContent *rc = remote_content (user_data);
	g_autofree gchar *host = dx_domain_normalize_host (site);

	if (rc && host)
		e_mail_remote_content_add_site (rc, host);
}

static gboolean
bridge_is_site_allowed (const gchar *site,
			gpointer user_data)
{
	EMailRemoteContent *rc = remote_content (user_data);
	g_autofree gchar *host = dx_domain_normalize_host (site);

	return rc && host && e_mail_remote_content_has_site (rc, host);
}

/* InjectLocalMessage: append an .eml to local folder "dxbh-test" and announce
 * it exactly like new mail. Debug only (DXBH_EVOLUTION_MAIL_DEBUG=1). */

typedef struct {
	gchar *path;
	gchar *folder_uri;
	gchar *uid;
	gchar *from;
	gchar *subject;
	gchar *message_id;
	gint64 date;
	gint unread;
	gchar *store_uid;
	gchar *store_name;
} InjectData;

static void
inject_data_free (gpointer ptr)
{
	InjectData *d = ptr;

	g_free (d->path);
	g_free (d->folder_uri);
	g_free (d->uid);
	g_free (d->from);
	g_free (d->subject);
	g_free (d->message_id);
	g_free (d->store_uid);
	g_free (d->store_name);
	g_free (d);
}

static void
inject_thread (GTask *task,
	       gpointer source_object,
	       gpointer task_data,
	       GCancellable *cancellable)
{
	InjectData *d = task_data;
	EMailSession *session = E_MAIL_SESSION (source_object);
	CamelStore *store = e_mail_session_get_local_store (session);
	g_autoptr (CamelFolder) folder = NULL;
	g_autoptr (CamelMimeMessage) message = NULL;
	g_autoptr (CamelStream) stream = NULL;
	CamelInternetAddress *from;
	GError *error = NULL;

	folder = camel_store_get_folder_sync (store, DX_DEBUG_FOLDER, CAMEL_STORE_FOLDER_CREATE,
		cancellable, &error);
	if (!folder)
		goto fail;

	stream = camel_stream_fs_new_with_name (d->path, O_RDONLY, 0, &error);
	if (!stream)
		goto fail;

	message = camel_mime_message_new ();
	if (!camel_data_wrapper_construct_from_stream_sync (CAMEL_DATA_WRAPPER (message), stream,
							     cancellable, &error))
		goto fail;

	if (!camel_folder_append_message_sync (folder, message, NULL, &d->uid, cancellable, &error))
		goto fail;
	if (!d->uid) {
		g_set_error_literal (&error, G_IO_ERROR, G_IO_ERROR_FAILED, "The local store returned no uid");
		goto fail;
	}

	from = camel_mime_message_get_from (message);
	d->from = from ? camel_address_format (CAMEL_ADDRESS (from)) : NULL;
	d->subject = g_strdup (camel_mime_message_get_subject (message));
	d->message_id = g_strdup (camel_mime_message_get_message_id (message));
	d->date = (gint64) camel_mime_message_get_date (message, NULL);
	d->folder_uri = e_mail_folder_uri_build (store, DX_DEBUG_FOLDER);
	d->unread = (gint) camel_folder_summary_get_unread_count (
		camel_folder_get_folder_summary (folder));
	d->store_uid = g_strdup (camel_service_get_uid (CAMEL_SERVICE (store)));
	d->store_name = camel_service_dup_display_name (CAMEL_SERVICE (store));

	g_task_return_boolean (task, TRUE);
	return;

 fail:
	g_task_return_error (task, error);
}

static void
inject_done_cb (GObject *source,
		GAsyncResult *result,
		gpointer user_data)
{
	GDBusMethodInvocation *invocation = user_data;
	GTask *task = G_TASK (result);
	InjectData *d = g_task_get_task_data (task);
	DxOmarchy *self = g_object_get_data (G_OBJECT (task), DX_QDATA);
	GError *error = NULL;

	if (!g_task_propagate_boolean (task, &error)) {
		g_dbus_method_invocation_take_error (invocation, error);
		return;
	}

	/* "<id>" form, as in the Message-ID header. */
	if (d->message_id && *d->message_id && *d->message_id != '<') {
		gchar *wrapped = g_strdup_printf ("<%s>", d->message_id);

		g_free (d->message_id);
		d->message_id = wrapped;
	}

	dx_state_set_folder_unread (self->state, d->store_uid, d->store_name, d->folder_uri, d->unread);
	dx_state_push_recent (self->state, d->folder_uri, d->uid, d->message_id, d->from, d->subject, d->date);
	state_schedule_write (self);
	dx_notifier_new_message (self->notifier, d->folder_uri, d->uid, d->from, d->subject);

	g_dbus_method_invocation_return_value (invocation, g_variant_new ("(ss)", d->folder_uri, d->uid));
}

static void
bridge_inject_local_message (const gchar *path,
			     GDBusMethodInvocation *invocation,
			     gpointer user_data)
{
	DxOmarchy *self = user_data;
	EMailSession *session = mail_session (self);
	InjectData *d;
	GTask *task;

	if (!session) {
		g_dbus_method_invocation_return_error (invocation, G_IO_ERROR, G_IO_ERROR_NOT_INITIALIZED,
			"Mail is not ready yet");
		return;
	}

	d = g_new0 (InjectData, 1);
	d->path = g_strdup (path);
	task = g_task_new (session, NULL, inject_done_cb, invocation);
	g_task_set_source_tag (task, bridge_inject_local_message);
	g_task_set_task_data (task, d, inject_data_free);
	g_object_set_data (G_OBJECT (task), DX_QDATA, self);
	g_task_run_in_thread (task, inject_thread);
	g_object_unref (task);
}

static const DxBridgeBackend bridge_backend = {
	bridge_open_message,
	bridge_check_mail,
	bridge_present,
	bridge_dup_active_theme,
	bridge_selected_message,
	bridge_last_notification,
	bridge_allow_site,
	bridge_is_site_allowed,
	bridge_inject_local_message
};

/* ------------------------------------------------------------------------ */
/* startup: guard, forwarder, bridge */

static void
refuse_and_exit (const gchar *owner)
{
	g_printerr ("evolution-mail: %s is owned by another Evolution (%s). "
		"Quit it first; running both would give the same mail store two writers.\n",
		DX_GNOME_BUS_NAME, owner ? owner : "unknown");
	exit (DX_EXIT_CONFLICT);
}

static void
claim_gnome_name (DxOmarchy *self,
		  GDBusConnection *connection)
{
	GError *error = NULL;
	DxGuardVerdict verdict;

	verdict = dx_guard_check (connection, DX_BUS_NAME, DX_GNOME_BUS_NAME, TRUE, &error);
	if (error) {
		g_warning ("dxbh-omarchy: guard: %s", error->message);
		g_clear_error (&error);
	}

	switch (verdict) {
	case DX_GUARD_OURS:
		return;
	case DX_GUARD_NOT_PRIMARY:
		g_warning ("dxbh-omarchy: %s is not ours; not claiming %s", DX_BUS_NAME, DX_GNOME_BUS_NAME);
		return;
	case DX_GUARD_FOREIGN: {
		g_autofree gchar *owner = dx_guard_get_name_owner (connection, DX_GNOME_BUS_NAME, NULL);

		refuse_and_exit (owner);
		return;
	}
	case DX_GUARD_FREE:
		break;
	}

	if (g_strcmp0 (g_getenv ("DXBH_EVOLUTION_MAIL_NO_FORWARDER"), "1") == 0)
		return;

	self->forwarder = dx_forwarder_new (connection, NULL, NULL, NULL, NULL);
	if (!dx_forwarder_start (self->forwarder, &error)) {
		g_clear_pointer (&self->forwarder, dx_forwarder_free);
		if (g_error_matches (error, DX_FORWARDER_ERROR, DX_FORWARDER_ERROR_NAME_TAKEN)) {
			g_autofree gchar *owner = dx_guard_get_name_owner (connection, DX_GNOME_BUS_NAME, NULL);

			/* Lost a race with a packaged Evolution starting right now. */
			g_clear_error (&error);
			refuse_and_exit (owner);
		}
		g_warning ("dxbh-omarchy: forwarder: %s", error->message);
		g_clear_error (&error);
	}
}

static void
window_added_cb (GtkApplication *application,
		 GtkWindow *window,
		 DxOmarchy *self)
{
	dx_theme_track_window (self->theme, GTK_WIDGET (window));
}

static void
shell_startup_cb (GApplication *application,
		  DxOmarchy *self)
{
	GDBusConnection *connection = g_application_get_dbus_connection (application);
	GdkScreen *screen = gdk_screen_get_default ();
	GError *error = NULL;
	GList *l;

	if (self->started)
		return;
	self->started = TRUE;

	/* 1. Coexistence: org.dxbh.EvolutionMail is ours (we are primary);
	 *    now org.gnome.Evolution, or exit 6. Before mail stores load. */
	if (connection && is_our_app (self))
		claim_gnome_name (self, connection);

	/* 2. Theme on the screen, density on every window. */
	if (screen)
		dx_theme_attach_screen (self->theme, screen);
	for (l = gtk_application_get_windows (GTK_APPLICATION (application)); l; l = l->next)
		dx_theme_track_window (self->theme, l->data);

	/* 3. Bridge. */
	if (connection) {
		g_autofree gchar *version = g_strdup_printf ("%s+evolution-%s", DX_MODULE_VERSION, DX_UPSTREAM_VERSION);

		self->bridge = dx_bridge_new (&bridge_backend, self, version, self->debug);
		if (!dx_bridge_export (self->bridge, connection, &error)) {
			g_warning ("dxbh-omarchy: Bridge: %s", error->message);
			g_clear_error (&error);
		}
	}

	/* 4. Unread state. */
	connect_folder_cache (self);
	dx_state_set_running (self->state, TRUE);
	state_write_now (self);
}

static void
shell_shutdown_cb (GApplication *application,
		   DxOmarchy *self)
{
	dx_state_set_running (self->state, FALSE);
	state_write_now (self);

	if (self->bridge)
		dx_bridge_unexport (self->bridge);
	g_clear_pointer (&self->forwarder, dx_forwarder_free);
}

static void
active_theme_notify_cb (GObject *object,
			GParamSpec *pspec,
			DxOmarchy *self)
{
	if (self->bridge)
		dx_bridge_active_theme_changed (self->bridge);
}

static void
settings_changed_cb (GSettings *settings,
		     const gchar *key,
		     DxOmarchy *self)
{
	/* bar-show-preview gates state.json.recent. */
	if (g_str_equal (key, "bar-show-preview") && self->started)
		state_schedule_write (self);
}

/* ------------------------------------------------------------------------ */
/* preferences page */

static GtkWidget *
prefs_page_new (EPreferencesWindow *window)
{
	DxOmarchy *self = dx_omarchy_get (e_shell_get_default ());

	if (!self)
		return gtk_label_new (_("Evolution Mail settings are not installed."));

	return dx_prefs_page_new (self->settings, G_OBJECT (self->theme));
}

void
dx_omarchy_window_added (DxOmarchy *self,
			 EShellWindow *window)
{
	GtkWidget *prefs;

	g_return_if_fail (self != NULL);

	/* Belt-and-suspenders if extension constructed before registration. */
	if (!self->started)
		shell_startup_cb (G_APPLICATION (self->shell), self);

	dx_theme_track_window (self->theme, GTK_WIDGET (window));

	prefs = e_shell_get_preferences_window (self->shell);
	if (prefs && !g_object_get_data (G_OBJECT (prefs), DX_QDATA)) {
		g_object_set_data (G_OBJECT (prefs), DX_QDATA, GINT_TO_POINTER (1));
		e_preferences_window_add_page (E_PREFERENCES_WINDOW (prefs),
			"page-dxbh-appearance", "preferences-desktop-theme",
			_("Mail Appearance"), NULL, prefs_page_new, 940);
	}
}

/* ------------------------------------------------------------------------ */

DxOmarchy *
dx_omarchy_get (EShell *shell)
{
	return shell ? g_object_get_data (G_OBJECT (shell), DX_QDATA) : NULL;
}

DxOmarchy *
dx_omarchy_new (EShell *shell)
{
	GSettingsSchemaSource *source = g_settings_schema_source_get_default ();
	g_autoptr (GSettingsSchema) schema = NULL;
	g_autofree gchar *themes_dir = NULL;
	GSimpleAction *action;
	DxOmarchy *self;

	g_return_val_if_fail (E_IS_SHELL (shell), NULL);

	schema = source ? g_settings_schema_source_lookup (source, DX_SCHEMA, TRUE) : NULL;
	if (!schema) {
		g_warning ("dxbh-omarchy: GSettings schema %s not found; module inactive", DX_SCHEMA);
		return NULL;
	}

	self = g_new0 (DxOmarchy, 1);
	self->shell = shell;
	self->debug = dx_bridge_debug_enabled ();
	self->settings = g_settings_new (DX_SCHEMA);
	self->state = dx_state_new ();
	self->state_dir = dx_state_default_dir ();
	self->notifier = dx_notifier_new (G_APPLICATION (shell), self->settings);

	themes_dir = dx_theme_find_dir (DX_THEMES_DIR);
	self->theme = dx_theme_new (self->settings, themes_dir);
	track (self, self->theme, g_signal_connect (self->theme, "notify::active-theme",
		G_CALLBACK (active_theme_notify_cb), self));
	track (self, self->settings, g_signal_connect (self->settings, "changed",
		G_CALLBACK (settings_changed_cb), self));

	/* keep-running policy (patch 0002 adds the property; the module sets it). */
	if (g_object_class_find_property (G_OBJECT_GET_CLASS (shell), "keep-running"))
		g_settings_bind (self->settings, "keep-running", shell, "keep-running", G_SETTINGS_BIND_GET);
	else
		g_warning ("dxbh-omarchy: EShell:keep-running missing (patch 0002 not applied?)");

	/* app.open-message (ss), target of the notification default action. */
	action = dx_open_message_action_new (open_message_action_cb, self);
	g_action_map_add_action (G_ACTION_MAP (shell), G_ACTION (action));
	g_object_unref (action);

	track (self, shell, g_signal_connect_after (shell, "startup", G_CALLBACK (shell_startup_cb), self));
	track (self, shell, g_signal_connect (shell, "shutdown", G_CALLBACK (shell_shutdown_cb), self));
	track (self, shell, g_signal_connect (shell, "window-added", G_CALLBACK (window_added_cb), self));

	g_object_set_data (G_OBJECT (shell), DX_QDATA, self);

	/* Modules often load after GApplication::startup has already fired.
	 * If we are the primary instance, start now (windows may still be empty). */
	if (g_application_get_is_registered (G_APPLICATION (shell)) &&
	    !g_application_get_is_remote (G_APPLICATION (shell)))
		shell_startup_cb (G_APPLICATION (shell), self);

	return self;
}

void
dx_omarchy_free (DxOmarchy *self)
{
	GSList *l;

	if (!self)
		return;

	if (dx_omarchy_get (self->shell) == self)
		g_object_set_data (G_OBJECT (self->shell), DX_QDATA, NULL);

	for (l = self->handler_ids; l; l = l->next) {
		Handler *h = l->data;

		if (h->instance && g_signal_handler_is_connected (h->instance, h->id))
			g_signal_handler_disconnect (h->instance, h->id);
		g_free (h);
	}
	g_slist_free (self->handler_ids);

	g_action_map_remove_action (G_ACTION_MAP (self->shell), DX_OPEN_MESSAGE_ACTION);
	g_settings_unbind (self->shell, "keep-running");
	g_clear_handle_id (&self->state_write_id, g_source_remove);

	g_clear_pointer (&self->bridge, dx_bridge_free);
	g_clear_pointer (&self->forwarder, dx_forwarder_free);
	g_clear_pointer (&self->notifier, dx_notifier_free);
	g_clear_pointer (&self->state, dx_state_free);
	g_clear_object (&self->theme);
	g_clear_object (&self->folder_cache);
	g_clear_object (&self->settings);
	g_free (self->state_dir);
	g_free (self);
}
