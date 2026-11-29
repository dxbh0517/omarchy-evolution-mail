/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Evolution glue: one DxOmarchy per EShell, created by the shell extension.
 * It wires the core pieces (theme, notifier, state, bridge, guard,
 * forwarder, prefs page) to EShell, the mail backend and MailFolderCache. */
#pragma once

#include <shell/e-shell.h>
#include <shell/e-shell-window.h>

G_BEGIN_DECLS

typedef struct _DxOmarchy DxOmarchy;

/* NULL (with a warning) when the org.dxbh.EvolutionMail schema is missing,
 * so a stock build without our data keeps working untouched. */
DxOmarchy *	dx_omarchy_new			(EShell *shell);
void		dx_omarchy_free			(DxOmarchy *self);
/* The instance attached to @shell, or NULL. */
DxOmarchy *	dx_omarchy_get			(EShell *shell);
/* Called by the shell-window extension for every EShellWindow. */
void		dx_omarchy_window_added		(DxOmarchy *self,
						 EShellWindow *window);

G_END_DECLS
