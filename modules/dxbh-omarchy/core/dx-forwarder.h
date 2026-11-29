/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* org.gnome.Evolution forwarder (PLAN §8.C, §8.P2). Owns the packaged app's
 * well-known name inside our process and forwards org.freedesktop.Application,
 * org.gtk.Application and org.gtk.Actions calls made on /org/gnome/Evolution
 * to org.dxbh.EvolutionMail. A packaged `evolution [mailto:…]` started while
 * we run therefore becomes a remote of our instance (Present / Open /
 * handle-uris) instead of a second Camel writer. */
#pragma once

#include <gio/gio.h>

G_BEGIN_DECLS

#define DX_FORWARDER_ERROR (dx_forwarder_error_quark ())
GQuark dx_forwarder_error_quark (void);

typedef enum {
	DX_FORWARDER_ERROR_NAME_TAKEN
} DxForwarderError;

typedef struct _DxForwarder DxForwarder;

/* NULL names / paths default to org.gnome.Evolution at /org/gnome/Evolution
 * forwarding to org.dxbh.EvolutionMail at /org/dxbh/EvolutionMail. */
DxForwarder *	dx_forwarder_new		(GDBusConnection *connection,
						 const gchar *own_name,
						 const gchar *own_path,
						 const gchar *target_name,
						 const gchar *target_path);
/* Exports the objects, then requests the name with DO_NOT_QUEUE.
 * DX_FORWARDER_ERROR_NAME_TAKEN when someone else holds it. */
gboolean	dx_forwarder_start		(DxForwarder *forwarder,
						 GError **error);
guint		dx_forwarder_get_n_forwarded	(DxForwarder *forwarder);
/* Releases the name and unexports. */
void		dx_forwarder_free		(DxForwarder *forwarder);

G_END_DECLS
