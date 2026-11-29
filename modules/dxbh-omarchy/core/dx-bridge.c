/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-bridge.h"

#define BRIDGE_XML_HEAD \
	"<node>" \
	"  <interface name='" DX_BRIDGE_INTERFACE "'>" \
	"    <method name='OpenMessage'>" \
	"      <arg type='s' name='folderUri' direction='in'/>" \
	"      <arg type='s' name='uid' direction='in'/>" \
	"    </method>" \
	"    <method name='CheckMail'/>" \
	"    <method name='Present'/>" \
	"    <property name='ActiveTheme' type='s' access='read'/>" \
	"    <property name='Version' type='s' access='read'/>"

#define BRIDGE_XML_DEBUG \
	"    <method name='SelectedMessage'>" \
	"      <arg type='s' name='folderUri' direction='out'/>" \
	"      <arg type='s' name='uid' direction='out'/>" \
	"    </method>" \
	"    <method name='LastNotification'>" \
	"      <arg type='a{sv}' name='notification' direction='out'/>" \
	"    </method>" \
	"    <method name='AllowSite'>" \
	"      <arg type='s' name='site' direction='in'/>" \
	"    </method>" \
	"    <method name='IsSiteAllowed'>" \
	"      <arg type='s' name='site' direction='in'/>" \
	"      <arg type='b' name='allowed' direction='out'/>" \
	"    </method>" \
	"    <method name='InjectLocalMessage'>" \
	"      <arg type='s' name='path' direction='in'/>" \
	"      <arg type='s' name='folderUri' direction='out'/>" \
	"      <arg type='s' name='uid' direction='out'/>" \
	"    </method>"

#define BRIDGE_XML_TAIL \
	"  </interface>" \
	"</node>"

static const gchar bridge_xml[] = BRIDGE_XML_HEAD BRIDGE_XML_TAIL;
static const gchar bridge_debug_xml[] = BRIDGE_XML_HEAD BRIDGE_XML_DEBUG BRIDGE_XML_TAIL;

struct _DxBridge {
	DxBridgeBackend backend;
	gpointer user_data;
	gchar *version;
	gboolean debug;
	GDBusNodeInfo *node;
	GDBusConnection *connection;
	guint registration;
};

gboolean
dx_bridge_debug_enabled (void)
{
	return g_strcmp0 (g_getenv ("DXBH_EVOLUTION_MAIL_DEBUG"), "1") == 0;
}

const gchar *
dx_bridge_introspection_xml (gboolean debug)
{
	return debug ? bridge_debug_xml : bridge_xml;
}

static void
not_supported (GDBusMethodInvocation *invocation,
	       const gchar *method)
{
	g_dbus_method_invocation_return_error (invocation, G_DBUS_ERROR, G_DBUS_ERROR_NOT_SUPPORTED,
		"%s is not available in this build", method);
}

static void
bridge_method_call (GDBusConnection *connection,
		    const gchar *sender,
		    const gchar *object_path,
		    const gchar *interface_name,
		    const gchar *method_name,
		    GVariant *parameters,
		    GDBusMethodInvocation *invocation,
		    gpointer user_data)
{
	DxBridge *bridge = user_data;
	const DxBridgeBackend *be = &bridge->backend;
	GError *error = NULL;

	if (g_str_equal (method_name, "OpenMessage")) {
		const gchar *folder_uri, *uid;

		g_variant_get (parameters, "(&s&s)", &folder_uri, &uid);
		if (!*folder_uri || !*uid) {
			g_dbus_method_invocation_return_error (invocation, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS,
				"OpenMessage needs a folder URI and a uid");
		} else if (be->open_message (folder_uri, uid, bridge->user_data, &error)) {
			g_dbus_method_invocation_return_value (invocation, NULL);
		} else {
			g_dbus_method_invocation_take_error (invocation, error);
		}
	} else if (g_str_equal (method_name, "CheckMail")) {
		if (be->check_mail (bridge->user_data, &error))
			g_dbus_method_invocation_return_value (invocation, NULL);
		else
			g_dbus_method_invocation_take_error (invocation, error);
	} else if (g_str_equal (method_name, "Present")) {
		be->present (bridge->user_data);
		g_dbus_method_invocation_return_value (invocation, NULL);
	} else if (!bridge->debug) {
		g_dbus_method_invocation_return_error (invocation, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_METHOD,
			"No such method %s", method_name);
	} else if (g_str_equal (method_name, "SelectedMessage")) {
		GVariant *v = be->selected_message ? be->selected_message (bridge->user_data) : NULL;

		if (!be->selected_message)
			not_supported (invocation, method_name);
		else
			g_dbus_method_invocation_return_value (invocation, v ? v : g_variant_new ("(ss)", "", ""));
	} else if (g_str_equal (method_name, "LastNotification")) {
		GVariant *v;

		if (!be->last_notification) {
			not_supported (invocation, method_name);
			return;
		}
		v = be->last_notification (bridge->user_data);
		if (!v)
			v = g_variant_new ("a{sv}", NULL);
		g_variant_ref_sink (v);
		g_dbus_method_invocation_return_value (invocation, g_variant_new_tuple (&v, 1));
		g_variant_unref (v);
	} else if (g_str_equal (method_name, "AllowSite")) {
		const gchar *site;

		g_variant_get (parameters, "(&s)", &site);
		if (!be->allow_site) {
			not_supported (invocation, method_name);
		} else if (!*site) {
			g_dbus_method_invocation_return_error (invocation, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS,
				"AllowSite needs a site");
		} else {
			be->allow_site (site, bridge->user_data);
			g_dbus_method_invocation_return_value (invocation, NULL);
		}
	} else if (g_str_equal (method_name, "IsSiteAllowed")) {
		const gchar *site;

		g_variant_get (parameters, "(&s)", &site);
		if (!be->is_site_allowed)
			not_supported (invocation, method_name);
		else
			g_dbus_method_invocation_return_value (invocation,
				g_variant_new ("(b)", be->is_site_allowed (site, bridge->user_data)));
	} else if (g_str_equal (method_name, "InjectLocalMessage")) {
		const gchar *path;

		g_variant_get (parameters, "(&s)", &path);
		if (!be->inject_local_message)
			not_supported (invocation, method_name);
		else if (!g_file_test (path, G_FILE_TEST_IS_REGULAR))
			g_dbus_method_invocation_return_error (invocation, G_IO_ERROR, G_IO_ERROR_NOT_FOUND,
				"No such message file: %s", path);
		else
			be->inject_local_message (path, invocation, bridge->user_data);
	} else {
		g_dbus_method_invocation_return_error (invocation, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_METHOD,
			"No such method %s", method_name);
	}
}

static GVariant *
bridge_get_property (GDBusConnection *connection,
		     const gchar *sender,
		     const gchar *object_path,
		     const gchar *interface_name,
		     const gchar *property_name,
		     GError **error,
		     gpointer user_data)
{
	DxBridge *bridge = user_data;

	if (g_str_equal (property_name, "ActiveTheme")) {
		g_autofree gchar *theme = bridge->backend.dup_active_theme (bridge->user_data);

		return g_variant_new_string (theme ? theme : "");
	}

	if (g_str_equal (property_name, "Version"))
		return g_variant_new_string (bridge->version);

	g_set_error (error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_PROPERTY, "No property %s", property_name);

	return NULL;
}

static const GDBusInterfaceVTable bridge_vtable = {
	bridge_method_call,
	bridge_get_property,
	NULL,
	{ 0 }
};

DxBridge *
dx_bridge_new (const DxBridgeBackend *backend,
	       gpointer user_data,
	       const gchar *version,
	       gboolean debug)
{
	DxBridge *bridge;

	g_return_val_if_fail (backend != NULL, NULL);
	g_return_val_if_fail (backend->open_message && backend->check_mail &&
			      backend->present && backend->dup_active_theme, NULL);

	bridge = g_new0 (DxBridge, 1);
	bridge->backend = *backend;
	bridge->user_data = user_data;
	bridge->version = g_strdup (version ? version : "");
	bridge->debug = debug;
	bridge->node = g_dbus_node_info_new_for_xml (dx_bridge_introspection_xml (debug), NULL);
	g_assert (bridge->node != NULL);

	return bridge;
}

gboolean
dx_bridge_export (DxBridge *bridge,
		  GDBusConnection *connection,
		  GError **error)
{
	g_return_val_if_fail (bridge != NULL, FALSE);
	g_return_val_if_fail (G_IS_DBUS_CONNECTION (connection), FALSE);

	if (bridge->registration)
		return TRUE;

	bridge->registration = g_dbus_connection_register_object (connection, DX_BRIDGE_PATH,
		bridge->node->interfaces[0], &bridge_vtable, bridge, NULL, error);
	if (!bridge->registration)
		return FALSE;

	bridge->connection = g_object_ref (connection);

	return TRUE;
}

void
dx_bridge_unexport (DxBridge *bridge)
{
	g_return_if_fail (bridge != NULL);

	if (bridge->registration) {
		g_dbus_connection_unregister_object (bridge->connection, bridge->registration);
		bridge->registration = 0;
	}
	g_clear_object (&bridge->connection);
}

void
dx_bridge_active_theme_changed (DxBridge *bridge)
{
	g_autofree gchar *theme = NULL;
	GVariantBuilder changed;

	g_return_if_fail (bridge != NULL);

	if (!bridge->registration)
		return;

	theme = bridge->backend.dup_active_theme (bridge->user_data);
	g_variant_builder_init (&changed, G_VARIANT_TYPE_VARDICT);
	g_variant_builder_add (&changed, "{sv}", "ActiveTheme", g_variant_new_string (theme ? theme : ""));

	g_dbus_connection_emit_signal (bridge->connection, NULL, DX_BRIDGE_PATH,
		"org.freedesktop.DBus.Properties", "PropertiesChanged",
		g_variant_new ("(sa{sv}as)", DX_BRIDGE_INTERFACE, &changed, NULL), NULL);
}

void
dx_bridge_free (DxBridge *bridge)
{
	if (!bridge)
		return;

	dx_bridge_unexport (bridge);
	g_dbus_node_info_unref (bridge->node);
	g_free (bridge->version);
	g_free (bridge);
}
