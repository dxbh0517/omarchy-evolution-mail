/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* module-dxbh-omarchy: Evolution Mail on Omarchy.
 *
 * Policy that the patch series deliberately leaves out of upstream files:
 * theme loading + accent + density, the Appearance page, the unread Bridge
 * (D-Bus + state.json), new-mail notifications and sound, the open-message
 * action, keep-running, the coexistence guard and org.gnome.Evolution
 * forwarder, and the registrable-domain function for remote content. */
#include <gmodule.h>
#include <mail/e-mail-remote-content.h>

#include "dx-domain.h"
#include "dx-module.h"

void e_module_load (GTypeModule *type_module);
void e_module_unload (GTypeModule *type_module);
const gchar *g_module_check_init (GModule *module);

G_MODULE_EXPORT void
e_module_load (GTypeModule *type_module)
{
	dx_shell_extension_type_register (type_module);
	dx_shell_window_extension_type_register (type_module);

	/* Patch 0008: "Always load from ‹domain›" uses the public suffix list
	 * through libsoup; ours also handles unknown TLDs and IP literals.
	 * Absent from a stock Evolution (CI compiles against one). */
#ifdef DX_HAVE_DOMAIN_FUNC
	e_mail_remote_content_set_domain_func (dx_domain_registrable);
#endif
}

G_MODULE_EXPORT void
e_module_unload (GTypeModule *type_module)
{
#ifdef DX_HAVE_DOMAIN_FUNC
	e_mail_remote_content_set_domain_func (NULL);
#endif
}

G_MODULE_EXPORT const gchar *
g_module_check_init (GModule *module)
{
	/* Static state (types, the domain function) must outlive any unload,
	 * as in upstream modules. */
	g_module_make_resident (module);

	return NULL;
}
