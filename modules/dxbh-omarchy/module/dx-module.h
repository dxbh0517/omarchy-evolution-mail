/* SPDX-License-Identifier: LGPL-2.1-or-later */
#pragma once

#include <glib-object.h>

G_BEGIN_DECLS

void	dx_shell_extension_type_register		(GTypeModule *type_module);
void	dx_shell_window_extension_type_register		(GTypeModule *type_module);

G_END_DECLS
