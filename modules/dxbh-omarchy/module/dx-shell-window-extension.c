/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* EExtension on EShellWindow: density class on the toplevel and the
 * "Mail Appearance" preferences page (added once). */
#include <e-util/e-util.h>
#include <shell/e-shell-window.h>

#include "dx-module.h"
#include "dx-evo.h"

typedef struct {
	EExtension parent;
} DxShellWindowExtension;

typedef struct {
	EExtensionClass parent_class;
} DxShellWindowExtensionClass;

GType dx_shell_window_extension_get_type (void);

G_DEFINE_DYNAMIC_TYPE (DxShellWindowExtension, dx_shell_window_extension, E_TYPE_EXTENSION)

static void
dx_shell_window_extension_constructed (GObject *object)
{
	EExtensible *extensible = e_extension_get_extensible (E_EXTENSION (object));
	EShellWindow *window = E_SHELL_WINDOW (extensible);
	DxOmarchy *omarchy = dx_omarchy_get (e_shell_window_get_shell (window));

	G_OBJECT_CLASS (dx_shell_window_extension_parent_class)->constructed (object);

	if (omarchy)
		dx_omarchy_window_added (omarchy, window);
}

static void
dx_shell_window_extension_class_init (DxShellWindowExtensionClass *klass)
{
	GObjectClass *object_class = G_OBJECT_CLASS (klass);
	EExtensionClass *extension_class = E_EXTENSION_CLASS (klass);

	object_class->constructed = dx_shell_window_extension_constructed;
	extension_class->extensible_type = E_TYPE_SHELL_WINDOW;
}

static void
dx_shell_window_extension_class_finalize (DxShellWindowExtensionClass *klass)
{
}

static void
dx_shell_window_extension_init (DxShellWindowExtension *extension)
{
}

void
dx_shell_window_extension_type_register (GTypeModule *type_module)
{
	dx_shell_window_extension_register_type (type_module);
}
