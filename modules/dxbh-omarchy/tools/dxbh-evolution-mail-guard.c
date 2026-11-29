/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* dxbh-evolution-mail-guard: the coexistence check from outside the app,
 * for wrappers and tests. Exit 0 when org.gnome.Evolution is free or owned
 * by our instance (same unique name as org.dxbh.EvolutionMail), 6 when a
 * foreign process (packaged Evolution) owns it, 1 on bus errors.
 *   --json   print {"verdict": …, "dxbhOwner": …, "gnomeOwner": …} */
#include "dx-guard.h"
#include "dx-state.h"

#include <stdio.h>

int
main (int argc,
      char **argv)
{
	g_autoptr (GDBusConnection) connection = NULL;
	g_autofree gchar *dxbh = NULL;
	g_autofree gchar *gnome = NULL;
	GError *error = NULL;
	gboolean json = FALSE;
	DxGuardVerdict verdict;
	gint i;

	for (i = 1; i < argc; i++) {
		if (g_str_equal (argv[i], "--json")) {
			json = TRUE;
		} else {
			g_printerr ("usage: %s [--json]\n", argv[0]);
			return 1;
		}
	}

	connection = g_bus_get_sync (G_BUS_TYPE_SESSION, NULL, &error);
	if (!connection) {
		g_printerr ("dxbh-evolution-mail-guard: %s\n", error->message);
		g_error_free (error);
		return 1;
	}

	dxbh = dx_guard_get_name_owner (connection, DX_BUS_NAME, &error);
	if (!error)
		gnome = dx_guard_get_name_owner (connection, DX_GNOME_BUS_NAME, &error);
	if (error) {
		g_printerr ("dxbh-evolution-mail-guard: %s\n", error->message);
		g_error_free (error);
		return 1;
	}

	verdict = dx_guard_decide (dxbh, gnome, NULL);

	if (json) {
		g_autofree gchar *v = dx_json_string (dx_guard_verdict_to_string (verdict));
		g_autofree gchar *d = dx_json_string (dxbh ? dxbh : "");
		g_autofree gchar *g = dx_json_string (gnome ? gnome : "");

		printf ("{\"verdict\": %s, \"dxbhOwner\": %s, \"gnomeOwner\": %s}\n", v, d, g);
	} else if (verdict == DX_GUARD_FOREIGN) {
		g_printerr ("evolution-mail: %s is owned by another Evolution (%s); quit it first.\n",
			DX_GNOME_BUS_NAME, gnome);
	}

	return verdict == DX_GUARD_FOREIGN ? DX_EXIT_CONFLICT : 0;
}
