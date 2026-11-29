/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-forwarder.h"
#include "dx-guard.h"

G_DEFINE_QUARK (dx-forwarder-error-quark, dx_forwarder_error)

/* The subset of GApplication's D-Bus API a remote instance uses. */
static const gchar forward_xml[] =
	"<node>"
	"  <interface name='org.freedesktop.Application'>"
	"    <method name='Activate'><arg type='a{sv}' name='platform-data' direction='in'/></method>"
	"    <method name='Open'>"
	"      <arg type='as' name='uris' direction='in'/>"
	"      <arg type='a{sv}' name='platform-data' direction='in'/>"
	"    </method>"
	"    <method name='ActivateAction'>"
	"      <arg type='s' name='action-name' direction='in'/>"
	"      <arg type='av' name='parameter' direction='in'/>"
	"      <arg type='a{sv}' name='platform-data' direction='in'/>"
	"    </method>"
	"  </interface>"
	"  <interface name='org.gtk.Application'>"
	"    <method name='Activate'><arg type='a{sv}' name='platform-data' direction='in'/></method>"
	"    <method name='Open'>"
	"      <arg type='as' name='uris' direction='in'/>"
	"      <arg type='s' name='hint' direction='in'/>"
	"      <arg type='a{sv}' name='platform-data' direction='in'/>"
	"    </method>"
	"    <method name='CommandLine'>"
	"      <arg type='o' name='path' direction='in'/>"
	"      <arg type='aay' name='arguments' direction='in'/>"
	"      <arg type='a{sv}' name='platform-data' direction='in'/>"
	"      <arg type='i' name='exit-status' direction='out'/>"
	"    </method>"
	"    <property name='Busy' type='b' access='read'/>"
	"  </interface>"
	"  <interface name='org.gtk.Actions'>"
	"    <method name='List'><arg type='as' name='list' direction='out'/></method>"
	"    <method name='Describe'>"
	"      <arg type='s' name='action_name' direction='in'/>"
	"      <arg type='(bgav)' name='description' direction='out'/>"
	"    </method>"
	"    <method name='DescribeAll'>"
	"      <arg type='a{s(bgav)}' name='descriptions' direction='out'/>"
	"    </method>"
	"    <method name='Activate'>"
	"      <arg type='s' name='action_name' direction='in'/>"
	"      <arg type='av' name='parameter' direction='in'/>"
	"      <arg type='a{sv}' name='platform_data' direction='in'/>"
	"    </method>"
	"    <method name='SetState'>"
	"      <arg type='s' name='action_name' direction='in'/>"
	"      <arg type='v' name='value' direction='in'/>"
	"      <arg type='a{sv}' name='platform_data' direction='in'/>"
	"    </method>"
	"    <signal name='Changed'>"
	"      <arg type='as' name='removals'/>"
	"      <arg type='a{sb}' name='enable_changes'/>"
	"      <arg type='a{sv}' name='state_changes'/>"
	"      <arg type='a{s(bgav)}' name='additions'/>"
	"    </signal>"
	"  </interface>"
	"</node>";

struct _DxForwarder {
	GDBusConnection *connection;
	gchar *own_name;
	gchar *own_path;
	gchar *target_name;
	gchar *target_path;
	GDBusNodeInfo *node;
	GArray *registrations; /* guint */
	gboolean owns_name;
	guint n_forwarded;
};

static void
forward_reply_cb (GObject *source,
		  GAsyncResult *result,
		  gpointer user_data)
{
	GDBusMethodInvocation *invocation = user_data;
	GError *error = NULL;
	GVariant *reply;

	reply = g_dbus_connection_call_finish (G_DBUS_CONNECTION (source), result, &error);
	if (reply) {
		g_dbus_method_invocation_return_value (invocation, reply);
		g_variant_unref (reply);
	} else {
		g_dbus_method_invocation_take_error (invocation, error);
	}
}

static void
forward_method_call (GDBusConnection *connection,
		     const gchar *sender,
		     const gchar *object_path,
		     const gchar *interface_name,
		     const gchar *method_name,
		     GVariant *parameters,
		     GDBusMethodInvocation *invocation,
		     gpointer user_data)
{
	DxForwarder *forwarder = user_data;
	const GDBusMethodInfo *info = g_dbus_method_invocation_get_method_info (invocation);
	g_autoptr (GVariantType) reply_type = NULL;
	GString *sig = g_string_new ("(");
	guint i;

	/* Reply type from the introspection data, so the caller gets exactly
	 * the signature it asked for. */
	for (i = 0; info && info->out_args && info->out_args[i]; i++)
		g_string_append (sig, info->out_args[i]->signature);
	g_string_append_c (sig, ')');
	reply_type = g_variant_type_new (sig->str);
	g_string_free (sig, TRUE);

	forwarder->n_forwarded++;

	g_dbus_connection_call (forwarder->connection,
		forwarder->target_name, forwarder->target_path,
		interface_name, method_name, parameters, reply_type,
		G_DBUS_CALL_FLAGS_NO_AUTO_START, -1, NULL,
		forward_reply_cb, invocation);

	/* @invocation is ours until forward_reply_cb returns a value or an
	 * error, which consumes it. */
}

static GVariant *
forward_get_property (GDBusConnection *connection,
		      const gchar *sender,
		      const gchar *object_path,
		      const gchar *interface_name,
		      const gchar *property_name,
		      GError **error,
		      gpointer user_data)
{
	if (g_str_equal (property_name, "Busy"))
		return g_variant_new_boolean (FALSE);

	g_set_error (error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_PROPERTY, "No property %s", property_name);

	return NULL;
}

static const GDBusInterfaceVTable forward_vtable = {
	forward_method_call,
	forward_get_property,
	NULL,
	{ 0 }
};

DxForwarder *
dx_forwarder_new (GDBusConnection *connection,
		  const gchar *own_name,
		  const gchar *own_path,
		  const gchar *target_name,
		  const gchar *target_path)
{
	DxForwarder *forwarder;

	g_return_val_if_fail (G_IS_DBUS_CONNECTION (connection), NULL);

	forwarder = g_new0 (DxForwarder, 1);
	forwarder->connection = g_object_ref (connection);
	forwarder->own_name = g_strdup (own_name ? own_name : DX_GNOME_BUS_NAME);
	forwarder->own_path = g_strdup (own_path ? own_path : DX_GNOME_OBJECT_PATH);
	forwarder->target_name = g_strdup (target_name ? target_name : DX_BUS_NAME);
	forwarder->target_path = g_strdup (target_path ? target_path : DX_APP_OBJECT_PATH);
	forwarder->node = g_dbus_node_info_new_for_xml (forward_xml, NULL);
	forwarder->registrations = g_array_new (FALSE, FALSE, sizeof (guint));
	g_assert (forwarder->node != NULL);

	return forwarder;
}

static void
unexport (DxForwarder *forwarder)
{
	guint i;

	for (i = 0; i < forwarder->registrations->len; i++)
		g_dbus_connection_unregister_object (forwarder->connection,
			g_array_index (forwarder->registrations, guint, i));
	g_array_set_size (forwarder->registrations, 0);
}

gboolean
dx_forwarder_start (DxForwarder *forwarder,
		    GError **error)
{
	g_autoptr (GVariant) reply = NULL;
	guint i, result = 0;

	g_return_val_if_fail (forwarder != NULL, FALSE);

	if (forwarder->owns_name)
		return TRUE;

	for (i = 0; forwarder->node->interfaces[i]; i++) {
		guint id = g_dbus_connection_register_object (forwarder->connection,
			forwarder->own_path, forwarder->node->interfaces[i],
			&forward_vtable, forwarder, NULL, error);

		if (!id) {
			unexport (forwarder);
			return FALSE;
		}
		g_array_append_val (forwarder->registrations, id);
	}

	/* Synchronous on purpose: the caller decides between "ours" and exit 6
	 * before Evolution touches any mail store. 4 = DBUS_NAME_FLAG_DO_NOT_QUEUE. */
	reply = g_dbus_connection_call_sync (forwarder->connection,
		"org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
		"RequestName", g_variant_new ("(su)", forwarder->own_name, 4u),
		G_VARIANT_TYPE ("(u)"), G_DBUS_CALL_FLAGS_NONE, -1, NULL, error);
	if (!reply) {
		unexport (forwarder);
		return FALSE;
	}

	g_variant_get (reply, "(u)", &result);
	/* 1 = PRIMARY_OWNER, 4 = ALREADY_OWNER */
	if (result != 1 && result != 4) {
		unexport (forwarder);
		g_set_error (error, DX_FORWARDER_ERROR, DX_FORWARDER_ERROR_NAME_TAKEN,
			"%s is owned by another process", forwarder->own_name);
		return FALSE;
	}

	forwarder->owns_name = TRUE;

	return TRUE;
}

guint
dx_forwarder_get_n_forwarded (DxForwarder *forwarder)
{
	g_return_val_if_fail (forwarder != NULL, 0);

	return forwarder->n_forwarded;
}

void
dx_forwarder_free (DxForwarder *forwarder)
{
	if (!forwarder)
		return;

	if (forwarder->owns_name && !g_dbus_connection_is_closed (forwarder->connection)) {
		g_autoptr (GVariant) reply = g_dbus_connection_call_sync (forwarder->connection,
			"org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
			"ReleaseName", g_variant_new ("(s)", forwarder->own_name),
			G_VARIANT_TYPE ("(u)"), G_DBUS_CALL_FLAGS_NONE, -1, NULL, NULL);
	}

	unexport (forwarder);
	g_array_unref (forwarder->registrations);
	g_dbus_node_info_unref (forwarder->node);
	g_object_unref (forwarder->connection);
	g_free (forwarder->own_name);
	g_free (forwarder->own_path);
	g_free (forwarder->target_name);
	g_free (forwarder->target_path);
	g_free (forwarder);
}
