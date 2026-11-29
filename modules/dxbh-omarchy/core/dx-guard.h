/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Coexistence guard (docs/CONTRACT.md "Coexistence", PLAN §8.C/§8.P2):
 * org.gnome.Evolution is ours iff the same unique name also owns
 * org.dxbh.EvolutionMail. A foreign owner (packaged Evolution) means we
 * refuse to start: exit 6. */
#pragma once

#include <gio/gio.h>

G_BEGIN_DECLS

#define DX_BUS_NAME "org.dxbh.EvolutionMail"
#define DX_GNOME_BUS_NAME "org.gnome.Evolution"
#define DX_GNOME_OBJECT_PATH "/org/gnome/Evolution"
#define DX_APP_OBJECT_PATH "/org/dxbh/EvolutionMail"
#define DX_EXIT_CONFLICT 6

typedef enum {
	DX_GUARD_FREE,        /* nobody owns org.gnome.Evolution: claim it */
	DX_GUARD_OURS,        /* owned by the owner of org.dxbh.EvolutionMail */
	DX_GUARD_FOREIGN,     /* someone else: refuse (exit 6) */
	DX_GUARD_NOT_PRIMARY  /* @self does not own org.dxbh.EvolutionMail yet */
} DxGuardVerdict;

/* Owners are unique names or NULL. @self is our unique name, or NULL when
 * asked from outside the app (the wrapper's dxbh-evolution-mail-guard). */
DxGuardVerdict	dx_guard_decide		(const gchar *dxbh_owner,
					 const gchar *gnome_owner,
					 const gchar *self);
const gchar *	dx_guard_verdict_to_string
					(DxGuardVerdict verdict);
/* Unique name owning @name, NULL when unowned (not an error). */
gchar *		dx_guard_get_name_owner	(GDBusConnection *connection,
					 const gchar *name,
					 GError **error);
/* Looks both names up on @connection. @as_self: compare with the
 * connection's own unique name. Names default to the real ones when NULL. */
DxGuardVerdict	dx_guard_check		(GDBusConnection *connection,
					 const gchar *dxbh_name,
					 const gchar *gnome_name,
					 gboolean as_self,
					 GError **error);

G_END_DECLS
