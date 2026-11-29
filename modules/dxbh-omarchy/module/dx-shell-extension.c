/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* EExtension on EShell: owns the DxOmarchy for the process. */
#include <e-util/e-util.h>
#include <shell/e-shell.h>

#include "dx-module.h"
#include "dx-evo.h"

typedef struct {
	EExtension parent;
	DxOmarchy *omarchy;
} DxShellExtension;

typedef struct {
	EExtensionClass parent_class;
} DxShellExtensionClass;

GType dx_shell_extension_get_type (void);

G_DEFINE_DYNAMIC_TYPE (DxShellExtension, dx_shell_extension, E_TYPE_EXTENSION)

static void
dx_shell_extension_constructed (GObject *object)
{
	DxShellExtension *extension = (DxShellExtension *) object;
	EExtensible *extensible = e_extension_get_extensible (E_EXTENSION (object));

	/* Chain up first, as upstream extensions do. */
	G_OBJECT_CLASS (dx_shell_extension_parent_class)->constructed (object);

	extension->omarchy = dx_omarchy_new (E_SHELL (extensible));
}

static void
dx_shell_extension_dispose (GObject *object)
{
	DxShellExtension *extension = (DxShellExtension *) object;

	g_clear_pointer (&extension->omarchy, dx_omarchy_free);

	G_OBJECT_CLASS (dx_shell_extension_parent_class)->dispose (object);
}

static void
dx_shell_extension_class_init (DxShellExtensionClass *klass)
{
	GObjectClass *object_class = G_OBJECT_CLASS (klass);
	EExtensionClass *extension_class = E_EXTENSION_CLASS (klass);

	object_class->constructed = dx_shell_extension_constructed;
	object_class->dispose = dx_shell_extension_dispose;
	extension_class->extensible_type = E_TYPE_SHELL;
}

static void
dx_shell_extension_class_finalize (DxShellExtensionClass *klass)
{
}

static void
dx_shell_extension_init (DxShellExtension *extension)
{
}

void
dx_shell_extension_type_register (GTypeModule *type_module)
{
	dx_shell_extension_register_type (type_module);
}
