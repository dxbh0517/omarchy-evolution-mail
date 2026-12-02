// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import "../../Format.js" as Format

TestCase {
  name: "Format"

  function test_tooltip_neutralizes_markup_shaped_progress() {
    var t = Format.tooltipFor("building", 0, '<img src="https://example.invalid/tracker">')
    verify(t.indexOf("<") === -1 && t.indexOf(">") === -1, t)
    verify(t.indexOf("example.invalid") > 0, "the text itself stays readable")
    var long = Format.neutralize(new Array(300).join("x"))
    compare(long.length, 120)
  }

  function test_badge() {
    compare(Format.badgeText(0), "")
    compare(Format.badgeText(-1), "")
    compare(Format.badgeText("x"), "")
    compare(Format.badgeText(1), "1")
    compare(Format.badgeText(99), "99")
    compare(Format.badgeText(100), "99+")
  }

  function test_glyphs_are_single_nerd_font_code_points() {
    compare(Format.GLYPH_UNREAD.codePointAt(0), 0xF01EE)
    compare(Format.GLYPH_IDLE.codePointAt(0), 0xF01F0)
    compare(Format.glyphFor("unread"), Format.GLYPH_UNREAD)
    compare(Format.glyphFor("error"), Format.GLYPH_ALERT)
    compare(Format.glyphFor("idle"), Format.GLYPH_IDLE)
  }

  function test_every_state_has_tooltip_and_title() {
    var states = ["setup", "building", "idle", "unread", "stopped", "error"]
    for (var i = 0; i < states.length; i++) {
      verify(Format.tooltipFor(states[i], 2, "").length > 0, states[i])
      verify(Format.stateTitle(states[i], 2).length > 0, states[i])
    }
    compare(Format.tooltipFor("unread", 1), "1 unread message")
    compare(Format.tooltipFor("building", 0, "build evolution"), "Mail — building: build evolution")
  }

  function test_sender_name() {
    compare(Format.senderName("Ada Lovelace <ada@example.test>"), "Ada Lovelace")
    compare(Format.senderName("\"Linus\" <linus@example.test>"), "Linus")
    compare(Format.senderName("<only@example.test>"), "only@example.test")
    compare(Format.senderName("grace@example.test"), "grace@example.test")
    compare(Format.senderName(""), "Unknown sender")
    compare(Format.subjectOrPlaceholder("  "), "(no subject)")
  }

  function test_relative_time() {
    var now = Date.parse("2026-11-29T14:00:00Z")
    compare(Format.relativeTime("2026-11-29T13:59:40Z", now), "now")
    compare(Format.relativeTime("2026-11-29T13:49:00Z", now), "11m")
    compare(Format.relativeTime("2026-11-29T11:00:00Z", now), "3h")
    compare(Format.relativeTime("2026-11-28T09:00:00Z", now), "Yesterday")
    compare(Format.relativeTime("2026-11-26T19:30:00Z", now), "Nov 26")
    compare(Format.relativeTime("not a date", now), "")
  }

  function test_accounts_summary() {
    compare(Format.accountsSummary([{ name: "Work", unread: 2 }, { name: "Home", unread: 0 }]), "Work 2")
    compare(Format.accountsSummary([]), "")
  }

  function test_theme_previews_cover_every_palette() {
    var names = ["daylight", "nightfall", "signal", "ink-bone"]
    for (var i = 0; i < names.length; i++) {
      var p = Format.THEME_PREVIEWS[names[i]]
      verify(p, names[i])
      verify(/^#[0-9a-f]{6}$/.test(p.bg) && /^#[0-9a-f]{6}$/.test(p.fg) && /^#[0-9a-f]{6}$/.test(p.accent))
    }
  }
}
