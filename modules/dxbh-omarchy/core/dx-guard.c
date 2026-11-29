/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-guard.h"

DxGuardVerdict
dx_guard_decide (const gchar *dxbh_owner,
		 const gchar *gnome_owner,
		 const gchar *self)
{
	/* Order matters: org.dxbh.EvolutionMail first, then the forwarder name. */
	if (self && g_strcmp0 (dxbh_owner, self) != 0)
		return DX_GUARD_NOT_PRIMARY;

	if (!gnome_owner || !*gnome_owner)
		return DX_GUARD_FREE;

	if (dxbh_owner && g_str_equal (gnome_owner, dxbh_owner))
		return DX_GUARD_OURS;

	return DX_GUARD_FOREIGN;
}

const gchar *
dx_guard_verdict_to_string (DxGuardVerdict verdict)
{
	switch (verdict) {
	case DX_GUARD_FREE: return "free";
	case DX_GUARD_OURS: return "ours";
	case DX_GUARD_FOREIGN: return "foreign";
	case DX_GUARD_NOT_PRIMARY: return "not-primary";
	}

	return "unknown";
}

gchar *
dx_guard_get_name_owner (GDBusConnection *connection,
			 const gchar *name,
			 GError **error)
{
	g_autoptr (GVariant) reply = NULL;
	GError *local_error = NULL;
	gchar *owner = NULL;

	g_return_val_if_fail (G_IS_DBUS_CONNECTION (connection), NULL);
	g_return_val_if_fail (name != NULL, NULL);

	reply = g_dbus_connection_call_sync (connection,
		"org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
		"GetNameOwner", g_variant_new ("(s)", name), G_VARIANT_TYPE ("(s)"),
		G_DBUS_CALL_FLAGS_NONE, -1, NULL, &local_error);

	if (!reply) {
		if (g_error_matches (local_error, G_DBUS_ERROR, G_DBUS_ERROR_NAME_HAS_NO_OWNER)) {
			g_clear_error (&local_error);
			return NULL;
		}
		g_propagate_error (error, local_error);
		return NULL;
	}

	g_variant_get (reply, "(s)", &owner);

	return owner;
}

DxGuardVerdict
dx_guard_check (GDBusConnection *connection,
		const gchar *dxbh_name,
		const gchar *gnome_name,
		gboolean as_self,
		GError **error)
{
	g_autofree gchar *dxbh_owner = NULL;
	g_autofree gchar *gnome_owner = NULL;
	GError *local_error = NULL;

	g_return_val_if_fail (G_IS_DBUS_CONNECTION (connection), DX_GUARD_FOREIGN);

	dxbh_owner = dx_guard_get_name_owner (connection, dxbh_name ? dxbh_name : DX_BUS_NAME, &local_error);
	if (!local_error)
		gnome_owner = dx_guard_get_name_owner (connection, gnome_name ? gnome_name : DX_GNOME_BUS_NAME, &local_error);
	if (local_error) {
		g_propagate_error (error, local_error);
		/* Fail closed: an unknown owner is not ours. */
		return DX_GUARD_FOREIGN;
	}

	return dx_guard_decide (dxbh_owner, gnome_owner,
		as_self ? g_dbus_connection_get_unique_name (connection) : NULL);
}
