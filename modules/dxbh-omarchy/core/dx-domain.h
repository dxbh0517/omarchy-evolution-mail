/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Registrable-domain helper for "Always load from ‹domain›" (patch 0008,
 * PLAN §8.H). Installed with e_mail_remote_content_set_domain_func(). */
#pragma once

#include <glib.h>

G_BEGIN_DECLS

/* Lower-case host from a host, "host:port", "[v6]" or a URL; trailing dot
 * removed. NULL when nothing host-like is left. */
gchar *		dx_domain_normalize_host	(const gchar *input);
/* Registrable domain (eTLD+1) via the public suffix list:
 *   cdn.example.com -> example.com, a.b.example.co.uk -> example.co.uk,
 *   cdn.example.test -> example.test (unknown TLD: last two labels),
 *   192.0.2.1 / ::1 / localhost -> unchanged,
 *   co.uk / com (a bare public suffix) -> NULL.
 * Matches EMailRemoteContentDomainFunc. */
gchar *		dx_domain_registrable		(const gchar *host);
/* TRUE when @host is @site or a subdomain of it. Sites with fewer than two
 * labels only match exactly (never a bare TLD), as in patch 0008. */
gboolean	dx_domain_site_matches		(const gchar *site,
						 const gchar *host);

G_END_DECLS
