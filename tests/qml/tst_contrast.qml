// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import "../../plugin/Contrast.js" as Contrast
import "../../plugin/Format.js" as Format

TestCase {
  name: "Contrast"

  function test_normalize() {
    compare(Contrast.normalizeHex("#ABC"), "#aabbcc")
    compare(Contrast.normalizeHex("#0068D6"), "#0068d6")
    compare(Contrast.normalizeHex("#ff0068d6"), "#0068d6", "Qt #aarrggbb drops alpha")
    compare(Contrast.normalizeHex("blue"), "")
    compare(Contrast.normalizeHex("#12345"), "")
    verify(!Contrast.isValidHex(""))
  }

  function test_ratio_matches_wcag_reference_values() {
    fuzzyCompare(Contrast.ratio("#000000", "#ffffff"), 21, 0.01)
    fuzzyCompare(Contrast.ratio("#ffffff", "#ffffff"), 1, 0.001)
    fuzzyCompare(Contrast.ratio("#777777", "#ffffff"), 4.48, 0.01)
  }

  function test_text_on_accent_picks_black_or_white() {
    compare(Contrast.textOn("#ffffff"), "#000000")
    compare(Contrast.textOn("#000000"), "#ffffff")
    compare(Contrast.textOn("#0068d6"), "#ffffff")
    compare(Contrast.textOn("#d9d9d9"), "#000000")
    compare(Contrast.textOn("#ffcc00"), "#000000")
  }

  function test_theme_preview_text_meets_aa() {
    for (var name in Format.THEME_PREVIEWS) {
      var p = Format.THEME_PREVIEWS[name]
      verify(Contrast.meetsAA(p.fg, p.bg), name)
    }
  }
}
