/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-state.h"

#include <glib/gstdio.h>
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct {
	gchar *uid;
	gchar *name;
	GHashTable *folders; /* folder uri -> GINT_TO_POINTER (unread) */
} Account;

typedef struct {
	gchar *folder_uri;
	gchar *uid;
	gchar *message_id;
	gchar *from;
	gchar *subject;
	gint64 date;
} Recent;

struct _DxState {
	gboolean running;
	GPtrArray *accounts; /* Account *, insertion order */
	GQueue recent;       /* Recent *, newest first */
};

static void
account_free (gpointer ptr)
{
	Account *a = ptr;

	g_free (a->uid);
	g_free (a->name);
	g_hash_table_destroy (a->folders);
	g_free (a);
}

static void
recent_free (gpointer ptr)
{
	Recent *r = ptr;

	g_free (r->folder_uri);
	g_free (r->uid);
	g_free (r->message_id);
	g_free (r->from);
	g_free (r->subject);
	g_free (r);
}

DxState *
dx_state_new (void)
{
	DxState *state = g_new0 (DxState, 1);

	state->accounts = g_ptr_array_new_with_free_func (account_free);
	g_queue_init (&state->recent);

	return state;
}

void
dx_state_free (DxState *state)
{
	if (!state)
		return;

	g_ptr_array_unref (state->accounts);
	g_queue_clear_full (&state->recent, recent_free);
	g_free (state);
}

void
dx_state_set_running (DxState *state,
		      gboolean running)
{
	g_return_if_fail (state != NULL);

	state->running = running;
}

static Account *
find_account (DxState *state,
	      const gchar *uid)
{
	guint i;

	for (i = 0; i < state->accounts->len; i++) {
		Account *a = g_ptr_array_index (state->accounts, i);

		if (g_str_equal (a->uid, uid))
			return a;
	}

	return NULL;
}

static gint
account_unread (Account *a)
{
	GHashTableIter iter;
	gpointer value;
	gint sum = 0;

	g_hash_table_iter_init (&iter, a->folders);
	while (g_hash_table_iter_next (&iter, NULL, &value))
		sum += GPOINTER_TO_INT (value);

	return sum;
}

static gboolean
drop_recent_for_folder (DxState *state,
			const gchar *folder_uri)
{
	GList *l = state->recent.head;
	gboolean changed = FALSE;

	while (l) {
		GList *next = l->next;
		Recent *r = l->data;

		if (g_str_equal (r->folder_uri, folder_uri)) {
			recent_free (r);
			g_queue_delete_link (&state->recent, l);
			changed = TRUE;
		}
		l = next;
	}

	return changed;
}

gboolean
dx_state_set_folder_unread (DxState *state,
			    const gchar *account_uid,
			    const gchar *account_name,
			    const gchar *folder_uri,
			    gint unread)
{
	Account *a;
	gpointer old;
	gboolean had, changed = FALSE;

	g_return_val_if_fail (state != NULL, FALSE);
	g_return_val_if_fail (account_uid != NULL && folder_uri != NULL, FALSE);

	unread = MAX (unread, 0);

	a = find_account (state, account_uid);
	if (!a) {
		a = g_new0 (Account, 1);
		a->uid = g_strdup (account_uid);
		a->name = g_strdup (account_name ? account_name : account_uid);
		a->folders = g_hash_table_new_full (g_str_hash, g_str_equal, g_free, NULL);
		g_ptr_array_add (state->accounts, a);
		changed = TRUE;
	} else if (account_name && g_strcmp0 (a->name, account_name) != 0) {
		g_free (a->name);
		a->name = g_strdup (account_name);
		changed = TRUE;
	}

	had = g_hash_table_lookup_extended (a->folders, folder_uri, NULL, &old);
	if (!had || GPOINTER_TO_INT (old) != unread) {
		g_hash_table_insert (a->folders, g_strdup (folder_uri), GINT_TO_POINTER (unread));
		changed = TRUE;
	}

	if (unread == 0 && drop_recent_for_folder (state, folder_uri))
		changed = TRUE;

	return changed;
}

gboolean
dx_state_remove_folder (DxState *state,
			const gchar *folder_uri)
{
	gboolean changed = FALSE;
	guint i = 0;

	g_return_val_if_fail (state != NULL && folder_uri != NULL, FALSE);

	while (i < state->accounts->len) {
		Account *a = g_ptr_array_index (state->accounts, i);

		if (g_hash_table_remove (a->folders, folder_uri))
			changed = TRUE;

		if (g_hash_table_size (a->folders) == 0) {
			g_ptr_array_remove_index (state->accounts, i);
			changed = TRUE;
			continue;
		}
		i++;
	}

	if (drop_recent_for_folder (state, folder_uri))
		changed = TRUE;

	return changed;
}

gint
dx_state_get_unread_total (DxState *state)
{
	guint i;
	gint sum = 0;

	g_return_val_if_fail (state != NULL, 0);

	for (i = 0; i < state->accounts->len; i++)
		sum += account_unread (g_ptr_array_index (state->accounts, i));

	return sum;
}

guint
dx_state_get_n_accounts (DxState *state)
{
	g_return_val_if_fail (state != NULL, 0);

	return state->accounts->len;
}

void
dx_state_push_recent (DxState *state,
		      const gchar *folder_uri,
		      const gchar *uid,
		      const gchar *message_id,
		      const gchar *from,
		      const gchar *subject,
		      gint64 date)
{
	Recent *r;
	GList *l;

	g_return_if_fail (state != NULL);
	g_return_if_fail (folder_uri != NULL && uid != NULL);

	for (l = state->recent.head; l; l = l->next) {
		Recent *old = l->data;

		if (g_str_equal (old->folder_uri, folder_uri) && g_str_equal (old->uid, uid)) {
			recent_free (old);
			g_queue_delete_link (&state->recent, l);
			break;
		}
	}

	r = g_new0 (Recent, 1);
	r->folder_uri = g_strdup (folder_uri);
	r->uid = g_strdup (uid);
	r->message_id = g_strdup (message_id ? message_id : "");
	r->from = g_strdup (from ? from : "");
	r->subject = g_strdup (subject ? subject : "");
	r->date = date > 0 ? date : g_get_real_time () / G_USEC_PER_SEC;
	g_queue_push_head (&state->recent, r);

	while (g_queue_get_length (&state->recent) > DX_STATE_MAX_RECENT)
		recent_free (g_queue_pop_tail (&state->recent));
}

guint
dx_state_get_n_recent (DxState *state)
{
	g_return_val_if_fail (state != NULL, 0);

	return g_queue_get_length (&state->recent);
}

gchar *
dx_json_string (const gchar *text)
{
	g_autofree gchar *valid = g_utf8_make_valid (text ? text : "", -1);
	GString *out = g_string_new ("\"");
	const guchar *p;

	for (p = (const guchar *) valid; *p; p++) {
		switch (*p) {
		case '"': g_string_append (out, "\\\""); break;
		case '\\': g_string_append (out, "\\\\"); break;
		case '\b': g_string_append (out, "\\b"); break;
		case '\f': g_string_append (out, "\\f"); break;
		case '\n': g_string_append (out, "\\n"); break;
		case '\r': g_string_append (out, "\\r"); break;
		case '\t': g_string_append (out, "\\t"); break;
		default:
			if (*p < 0x20 || *p == 0x7f)
				g_string_append_printf (out, "\\u%04x", *p);
			else
				g_string_append_c (out, (gchar) *p);
		}
	}
	g_string_append_c (out, '"');

	return g_string_free (out, FALSE);
}

gchar *
dx_iso8601_utc (gint64 unix_time)
{
	g_autoptr (GDateTime) dt = g_date_time_new_from_unix_utc (unix_time);

	if (!dt)
		return g_strdup ("1970-01-01T00:00:00Z");

	return g_date_time_format (dt, "%Y-%m-%dT%H:%M:%SZ");
}

static void
append_member (GString *out,
	       const gchar *indent,
	       const gchar *key,
	       const gchar *json_value,
	       gboolean last)
{
	g_string_append_printf (out, "%s\"%s\": %s%s\n", indent, key, json_value, last ? "" : ",");
}

gchar *
dx_state_to_json (DxState *state,
		  gboolean show_preview,
		  gint64 pid,
		  gint64 now)
{
	GString *out;
	g_autofree gchar *updated = NULL;
	guint i;
	GList *l;

	g_return_val_if_fail (state != NULL, NULL);

	updated = dx_iso8601_utc (now);
	out = g_string_new ("{\n");
	g_string_append_printf (out, "  \"schema\": %d,\n", DX_STATE_SCHEMA);
	g_string_append_printf (out, "  \"running\": %s,\n", state->running ? "true" : "false");
	g_string_append_printf (out, "  \"pid\": %" G_GINT64_FORMAT ",\n", pid);
	g_string_append_printf (out, "  \"updatedAt\": \"%s\",\n", updated);
	g_string_append_printf (out, "  \"unreadTotal\": %d,\n", dx_state_get_unread_total (state));

	g_string_append (out, "  \"accounts\": [");
	for (i = 0; i < state->accounts->len; i++) {
		Account *a = g_ptr_array_index (state->accounts, i);
		g_autofree gchar *uid = dx_json_string (a->uid);
		g_autofree gchar *name = dx_json_string (a->name);

		g_string_append_printf (out, "%s\n    { \"uid\": %s, \"name\": %s, \"unread\": %d }",
			i ? "," : "", uid, name, account_unread (a));
	}
	g_string_append (out, state->accounts->len ? "\n  ],\n" : "],\n");

	g_string_append (out, "  \"recent\": [");
	if (show_preview) {
		for (l = state->recent.head, i = 0; l; l = l->next, i++) {
			Recent *r = l->data;
			g_autofree gchar *f = dx_json_string (r->folder_uri);
			g_autofree gchar *u = dx_json_string (r->uid);
			g_autofree gchar *m = dx_json_string (r->message_id);
			g_autofree gchar *fr = dx_json_string (r->from);
			g_autofree gchar *s = dx_json_string (r->subject);
			g_autofree gchar *d = dx_iso8601_utc (r->date);
			g_autofree gchar *dq = dx_json_string (d);

			g_string_append_printf (out, "%s\n    {\n", i ? "," : "");
			append_member (out, "      ", "folderUri", f, FALSE);
			append_member (out, "      ", "uid", u, FALSE);
			append_member (out, "      ", "messageId", m, FALSE);
			append_member (out, "      ", "from", fr, FALSE);
			append_member (out, "      ", "subject", s, FALSE);
			append_member (out, "      ", "date", dq, TRUE);
			g_string_append (out, "    }");
		}
		g_string_append (out, i ? "\n  ]\n" : "]\n");
	} else {
		g_string_append (out, "]\n");
	}
	g_string_append (out, "}\n");

	return g_string_free (out, FALSE);
}

gchar *
dx_state_default_dir (void)
{
	const gchar *env = g_getenv ("DXBH_EVOLUTION_MAIL_STATE_DIR");

	if (env && *env)
		return g_strdup (env);

	return g_build_filename (g_get_user_runtime_dir (), "dxbh-evolution-mail", NULL);
}

gboolean
dx_state_write (const gchar *dir,
		const gchar *json,
		GError **error)
{
	g_autofree gchar *path = NULL;
	g_autofree gchar *tmp = NULL;
	gsize len, written = 0;
	gint fd, errsv = 0;

	g_return_val_if_fail (dir != NULL && json != NULL, FALSE);

	if (g_mkdir_with_parents (dir, 0700) != 0) {
		errsv = errno;

		g_set_error (error, G_FILE_ERROR, g_file_error_from_errno (errsv),
			"cannot create %s: %s", dir, g_strerror (errsv));
		return FALSE;
	}

	path = g_build_filename (dir, "state.json", NULL);
	tmp = g_build_filename (dir, ".state.json.XXXXXX", NULL);

	/* Our own temp file so the result is 0600 even when an older
	 * state.json had another mode (g_file_set_contents keeps it). */
	fd = g_mkstemp_full (tmp, O_RDWR | O_CLOEXEC, 0600);
	if (fd < 0) {
		errsv = errno;
		g_set_error (error, G_FILE_ERROR, g_file_error_from_errno (errsv),
			"cannot create %s: %s", tmp, g_strerror (errsv));
		return FALSE;
	}

	len = strlen (json);
	while (written < len) {
		gssize n = write (fd, json + written, len - written);

		if (n < 0) {
			if (errno == EINTR)
				continue;
			errsv = errno;
			goto fail;
		}
		written += (gsize) n;
	}

	if (fchmod (fd, 0600) != 0 || fsync (fd) != 0) {
		errsv = errno;
		goto fail;
	}
	if (close (fd) != 0) {
		fd = -1;
		errsv = errno;
		goto fail;
	}
	fd = -1;

	if (g_rename (tmp, path) != 0) {
		errsv = errno;
		goto fail;
	}

	return TRUE;

 fail:
	if (fd >= 0)
		close (fd);
	g_unlink (tmp);
	g_set_error (error, G_FILE_ERROR, g_file_error_from_errno (errsv),
		"cannot write %s: %s", path, g_strerror (errsv));

	return FALSE;
}
