/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include "dx-domain.h"
#include "dx-test-util.h"

static void
check_norm (const gchar *in,
	    const gchar *expect)
{
	g_autofree gchar *out = dx_domain_normalize_host (in);

	g_assert_cmpstr (out, ==, expect);
}

static void
check_reg (const gchar *in,
	   const gchar *expect)
{
	g_autofree gchar *out = dx_domain_registrable (in);

	g_assert_cmpstr (out, ==, expect);
}

static void
test_normalize (void)
{
	check_norm ("CDN.Example.COM", "cdn.example.com");
	check_norm ("cdn.example.com.", "cdn.example.com");
	check_norm ("https://user:pw@cdn.example.com:8443/a/b?c#d", "cdn.example.com");
	check_norm ("http://cdn.example.test/pixel.png", "cdn.example.test");
	check_norm ("example.com:80", "example.com");
	check_norm ("[2001:db8::1]:443", "2001:db8::1");
	check_norm ("2001:db8::1", "2001:db8::1");
	check_norm ("  ", NULL);
	check_norm ("http:///path", NULL);
	check_norm (NULL, NULL);
}

static void
test_registrable (void)
{
	check_reg ("cdn.example.com", "example.com");
	check_reg ("a.b.example.co.uk", "example.co.uk");
	check_reg ("example.com", "example.com");
	check_reg ("http://cdn.example.test/pixel.png", "example.test");
	check_reg ("images.mail.example.org", "example.org");
	check_reg ("192.0.2.10", "192.0.2.10");
	check_reg ("::1", "::1");
	check_reg ("localhost", "localhost");
	check_reg ("co.uk", NULL);
	check_reg ("com", "com");
	check_reg ("", NULL);
}

static void
test_matches (void)
{
	g_assert_true (dx_domain_site_matches ("example.test", "cdn.example.test"));
	g_assert_true (dx_domain_site_matches ("example.test", "example.test"));
	g_assert_true (dx_domain_site_matches ("Example.Test", "CDN.example.test."));
	g_assert_false (dx_domain_site_matches ("example.test", "badexample.test"));
	g_assert_false (dx_domain_site_matches ("example.test", "example.test.evil.com"));
	g_assert_false (dx_domain_site_matches ("test", "example.test"));
	g_assert_false (dx_domain_site_matches ("192.0.2.10", "1.192.0.2.10"));
	g_assert_false (dx_domain_site_matches (NULL, "example.test"));
}

int
main (int argc,
      char **argv)
{
	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/domain/normalize", test_normalize);
	g_test_add_func ("/domain/registrable", test_registrable);
	g_test_add_func ("/domain/site-matches", test_matches);

	return g_test_run ();
}
