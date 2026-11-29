/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* org.dxbh.EvolutionMail.Bridge at /org/dxbh/EvolutionMail/Bridge
 * (docs/CONTRACT.md "D-Bus Bridge"). The D-Bus side lives here; what each
 * call does is supplied by a DxBridgeBackend (the Evolution glue, or a fake
 * in tests). Debug members exist only when DXBH_EVOLUTION_MAIL_DEBUG=1. */
#pragma once

#include <gio/gio.h>

G_BEGIN_DECLS

#define DX_BRIDGE_INTERFACE "org.dxbh.EvolutionMail.Bridge"
#define DX_BRIDGE_PATH "/org/dxbh/EvolutionMail/Bridge"

typedef struct {
	/* Required. Errors become D-Bus errors. */
	gboolean	(*open_message)		(const gchar *folder_uri,
						 const gchar *uid,
						 gpointer user_data,
						 GError **error);
	gboolean	(*check_mail)		(gpointer user_data,
						 GError **error);
	void		(*present)		(gpointer user_data);
	gchar *		(*dup_active_theme)	(gpointer user_data);

	/* Debug only; NULL members answer NotSupported. */
	/* Returns (ss) folderUri, uid; empty strings when nothing is selected. */
	GVariant *	(*selected_message)	(gpointer user_data);
	/* Returns a{sv} (floating or full ref): id, title, body,
	 * default-action, folder-uri, uid, sound. */
	GVariant *	(*last_notification)	(gpointer user_data);
	void		(*allow_site)		(const gchar *site,
						 gpointer user_data);
	gboolean	(*is_site_allowed)	(const gchar *site,
						 gpointer user_data);
	/* Must eventually reply (ss) folderUri, uid on @invocation, or an error. */
	void		(*inject_local_message)	(const gchar *path,
						 GDBusMethodInvocation *invocation,
						 gpointer user_data);
} DxBridgeBackend;

typedef struct _DxBridge DxBridge;

/* TRUE when DXBH_EVOLUTION_MAIL_DEBUG=1. */
gboolean	dx_bridge_debug_enabled		(void);
/* The interface XML exported for @debug. */
const gchar *	dx_bridge_introspection_xml	(gboolean debug);

DxBridge *	dx_bridge_new			(const DxBridgeBackend *backend,
						 gpointer user_data,
						 const gchar *version,
						 gboolean debug);
gboolean	dx_bridge_export		(DxBridge *bridge,
						 GDBusConnection *connection,
						 GError **error);
void		dx_bridge_unexport		(DxBridge *bridge);
/* Emits PropertiesChanged for ActiveTheme. */
void		dx_bridge_active_theme_changed	(DxBridge *bridge);
void		dx_bridge_free			(DxBridge *bridge);

G_END_DECLS
