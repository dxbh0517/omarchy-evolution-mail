/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-domain.h"

#include <gio/gio.h>
#include <libsoup/soup.h>
#include <string.h>

gchar *
dx_domain_normalize_host (const gchar *input)
{
	g_autofree gchar *s = NULL;
	gchar *p, *end;
	gsize len;

	if (!input)
		return NULL;

	s = g_strstrip (g_strdup (input));

	/* Strip a scheme, then anything after the authority. */
	p = strstr (s, "://");
	p = p ? p + 3 : s;
	end = p + strcspn (p, "/?#");
	*end = '\0';

	/* userinfo@ */
	if (strrchr (p, '@'))
		p = strrchr (p, '@') + 1;

	if (*p == '[') {
		/* [v6]:port */
		end = strchr (p, ']');
		if (!end)
			return NULL;
		*end = '\0';
		p++;
	} else if (strchr (p, ':') == strrchr (p, ':') && strchr (p, ':')) {
		/* exactly one colon: host:port */
		*strchr (p, ':') = '\0';
	}

	len = strlen (p);
	while (len > 0 && p[len - 1] == '.')
		p[--len] = '\0';

	if (!len || strchr (p, ' '))
		return NULL;

	return g_utf8_strdown (p, -1);
}

static guint
count_labels (const gchar *host)
{
	guint n = 1;
	const gchar *p;

	for (p = host; *p; p++) {
		if (*p == '.')
			n++;
	}

	return n;
}

gchar *
dx_domain_registrable (const gchar *host)
{
	g_autofree gchar *norm = dx_domain_normalize_host (host);
	GError *error = NULL;
	const gchar *base;
	const gchar *dot;

	if (!norm)
		return NULL;

	if (g_hostname_is_ip_address (norm) || count_labels (norm) < 2)
		return g_steal_pointer (&norm);

	base = soup_tld_get_base_domain (norm, &error);
	if (base)
		return g_strdup (base);

	if (g_error_matches (error, SOUP_TLD_ERROR, SOUP_TLD_ERROR_IS_IP_ADDRESS)) {
		g_clear_error (&error);
		return g_steal_pointer (&norm);
	}

	if (g_error_matches (error, SOUP_TLD_ERROR, SOUP_TLD_ERROR_NOT_ENOUGH_DOMAINS) ||
	    g_error_matches (error, SOUP_TLD_ERROR, SOUP_TLD_ERROR_INVALID_HOSTNAME)) {
		g_clear_error (&error);
		return NULL;
	}

	/* NO_BASE_DOMAIN: unknown suffix (e.g. ".test"); keep the last two labels. */
	g_clear_error (&error);
	dot = g_strrstr (norm, ".");
	while (dot > norm && *(dot - 1) != '.')
		dot--;

	return g_strdup (dot);
}

gboolean
dx_domain_site_matches (const gchar *site,
			const gchar *host)
{
	g_autofree gchar *s = dx_domain_normalize_host (site);
	g_autofree gchar *h = dx_domain_normalize_host (host);
	gsize sl, hl;

	if (!s || !h)
		return FALSE;
	if (g_str_equal (s, h))
		return TRUE;
	if (count_labels (s) < 2 || g_hostname_is_ip_address (s))
		return FALSE;

	sl = strlen (s);
	hl = strlen (h);

	return hl > sl + 1 && h[hl - sl - 1] == '.' && g_str_equal (h + hl - sl, s);
}
