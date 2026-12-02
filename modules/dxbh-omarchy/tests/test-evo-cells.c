/* SPDX-License-Identifier: LGPL-2.1-or-later
 *
 * Tests for the cells our Evolution patches add to e-util: relative dates
 * (patch 0014) and sender avatars (patch 0015). Built only when the
 * patched Evolution is installed in the prefix.
 */
#include <locale.h>
#include <stdlib.h>
#include <time.h>

#include <e-util/e-util.h>

/* 2026-11-30 15:00:00 UTC, a Monday. */
#define NOW ((gint64) 1796050800)

static gint64
utc (gint y, gint mo, gint d, gint h, gint mi)
{
	g_autoptr (GDateTime) dt = g_date_time_new_utc (y, mo, d, h, mi, 0);

	return g_date_time_to_unix (dt);
}

static void
check_relative (gint64 value,
		const gchar *expected)
{
	g_autofree gchar *text = e_cell_date_format_relative (value, NOW);

	g_assert_cmpstr (text, ==, expected);
}

static void
test_relative_date (void)
{
	g_assert_cmpint (utc (2026, 11, 30, 15, 0), ==, NOW);

	/* The C locale's clock is 24-hour (T_FMT "%H:%M:%S"). */
	check_relative (utc (2026, 11, 30, 9, 41), "09:41");
	check_relative (utc (2026, 11, 30, 0, 0), "00:00");
	check_relative (utc (2026, 11, 30, 23, 59), "23:59");
	check_relative (utc (2026, 11, 29, 23, 59), "Yesterday");
	check_relative (utc (2026, 11, 29, 0, 0), "Yesterday");
	check_relative (utc (2026, 11, 25, 8, 0), "Wed");
	check_relative (utc (2026, 11, 24, 8, 0), "Tue");
	check_relative (utc (2026, 11, 23, 8, 0), "Nov 23");
	check_relative (utc (2026, 5, 21, 8, 0), "May 21");
	check_relative (utc (2024, 10, 24, 8, 0), "10/24/24");
	/* Clock skew: tomorrow is not "today"; show the full date. */
	check_relative (utc (2026, 12, 1, 8, 0), "12/01/26");
}

/* en_US uses a 12-hour clock, without the figure-space padding of %l. */
static void
test_relative_date_12h (void)
{
	if (!setlocale (LC_TIME, "en_US.UTF-8")) {
		g_test_skip ("en_US.UTF-8 locale not installed");
		return;
	}

	check_relative (utc (2026, 11, 30, 9, 41), "9:41 AM");
	check_relative (utc (2026, 11, 30, 0, 0), "12:00 AM");
	check_relative (utc (2026, 11, 30, 23, 59), "11:59 PM");

	setlocale (LC_TIME, "C");
}

/* Calendar days, not 24-hour spans: the 25-hour day DST ends on. */
static void
test_relative_date_dst (void)
{
	g_autoptr (GDateTime) now_dt = NULL;
	g_autoptr (GDateTime) late = NULL;
	g_autoptr (GDateTime) midnight = NULL;
	g_autoptr (GTimeZone) ny = g_time_zone_new_identifier ("America/New_York");
	gint64 now;
	gchar *text;

	if (!ny) {
		g_test_skip ("America/New_York zone data not installed");
		return;
	}

	g_setenv ("TZ", "America/New_York", TRUE);
	tzset ();

	/* 2026-11-01 is the fall-back day in New York. */
	now_dt = g_date_time_new (ny, 2026, 11, 1, 12, 0, 0);
	late = g_date_time_new (ny, 2026, 11, 1, 23, 30, 0);
	now = g_date_time_to_unix (now_dt);
	text = e_cell_date_format_relative (g_date_time_to_unix (late), now);
	g_assert_cmpstr (text, ==, "23:30");
	g_free (text);

	/* The next day, that day's midnight is "Yesterday", not a weekday. */
	midnight = g_date_time_new (ny, 2026, 11, 1, 0, 0, 0);
	now_dt = (g_date_time_unref (now_dt), g_date_time_new (ny, 2026, 11, 2, 12, 0, 0));
	text = e_cell_date_format_relative (g_date_time_to_unix (midnight), g_date_time_to_unix (now_dt));
	g_assert_cmpstr (text, ==, "Yesterday");
	g_free (text);

	g_setenv ("TZ", "UTC", TRUE);
	tzset ();
}

static void
test_avatar_initial (void)
{
	g_assert_cmpuint (e_cell_avatar_initial ("Sarah Chen <sarah@example.com>"), ==, 'S');
	g_assert_cmpuint (e_cell_avatar_initial ("\"emma\" <emma@example.com>"), ==, 'E');
	g_assert_cmpuint (e_cell_avatar_initial ("<bob@example.org>"), ==, 'B');
	g_assert_cmpuint (e_cell_avatar_initial ("\xf0\x9f\x98\x80 \xc3\xbcnal"), ==, 0xdc); /* emoji, then ü → Ü */
	g_assert_cmpuint (e_cell_avatar_initial (""), ==, '?');
	g_assert_cmpuint (e_cell_avatar_initial (NULL), ==, '?');
}

static void
test_avatar_color (void)
{
	guint n = e_cell_avatar_n_colors ();

	g_assert_cmpuint (n, >=, 6);
	g_assert_cmpuint (e_cell_avatar_color_index ("Sarah"), <, n);
	/* Same sender, same colour: case and address do not matter. */
	g_assert_cmpuint (e_cell_avatar_color_index ("Sarah"), ==, e_cell_avatar_color_index ("SARAH"));
	g_assert_cmpuint (e_cell_avatar_color_index ("Sarah"), ==, e_cell_avatar_color_index ("Sarah <s@example.com>"));
}

int
main (int argc,
      char **argv)
{
	/* Fixed zone and the C locale: the expected strings are exact. */
	g_setenv ("TZ", "UTC", TRUE);
	tzset ();
	g_setenv ("LC_ALL", "C", TRUE);
	setlocale (LC_ALL, "C");

	g_test_init (&argc, &argv, NULL);

	g_test_add_func ("/evo-cells/relative-date", test_relative_date);
	g_test_add_func ("/evo-cells/relative-date-12h", test_relative_date_12h);
	g_test_add_func ("/evo-cells/relative-date-dst", test_relative_date_dst);
	g_test_add_func ("/evo-cells/avatar-initial", test_avatar_initial);
	g_test_add_func ("/evo-cells/avatar-color", test_avatar_color);

	return g_test_run ();
}
