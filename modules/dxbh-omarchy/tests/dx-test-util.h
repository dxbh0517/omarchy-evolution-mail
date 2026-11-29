/* SPDX-License-Identifier: LGPL-2.1-or-later */
#pragma once

#include <gio/gio.h>

G_BEGIN_DECLS

/* org.dxbh.EvolutionMail on the memory backend, reset to defaults. */
GSettings *	dx_test_settings	(void);
/* Private session bus for the whole test binary; FALSE (and the caller
 * should skip) when dbus-daemon is unavailable. */
gboolean	dx_test_bus_up		(void);
void		dx_test_bus_down	(void);
/* New connection to the private bus (each is its own unique name). */
GDBusConnection *dx_test_bus_connect	(void);
/* Iterate the default main context until @flag is set or @timeout_ms. */
gboolean	dx_test_wait_flag	(gboolean *flag,
					 guint timeout_ms);
/* Fresh temp dir; removed by dx_test_rm_rf. */
gchar *		dx_test_tmpdir		(void);
void		dx_test_rm_rf		(const gchar *path);
/* TRUE when gtk_init_check succeeded (cached). */
gboolean	dx_test_have_display	(void);

G_END_DECLS
