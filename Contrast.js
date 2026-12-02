// SPDX-License-Identifier: MIT
//
// WCAG 2.x contrast helpers for accent handling (PLAN §6: text on the accent
// is black or white by contrast). Pure; covered by tests/qml.
.pragma library

// Accepts "#rgb", "#rrggbb" and Qt's "#aarrggbb". Returns "#rrggbb" or "".
function normalizeHex(value) {
  var s = String(value || "").trim().toLowerCase()
  if (/^#[0-9a-f]{3}$/.test(s))
    return "#" + s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2) + s.charAt(3) + s.charAt(3)
  if (/^#[0-9a-f]{6}$/.test(s)) return s
  if (/^#[0-9a-f]{8}$/.test(s)) return "#" + s.substring(3)
  return ""
}

function isValidHex(value) { return normalizeHex(value) !== "" }

function _channel(hex, i) { return parseInt(hex.substring(1 + i * 2, 3 + i * 2), 16) / 255 }
function _linear(c) { return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4) }

function luminance(value) {
  var hex = normalizeHex(value)
  if (hex === "") return 0
  return 0.2126 * _linear(_channel(hex, 0)) + 0.7152 * _linear(_channel(hex, 1)) + 0.0722 * _linear(_channel(hex, 2))
}

function ratio(a, b) {
  var la = luminance(a), lb = luminance(b)
  var hi = Math.max(la, lb), lo = Math.min(la, lb)
  return (hi + 0.05) / (lo + 0.05)
}

function textOn(background) {
  return ratio(background, "#000000") >= ratio(background, "#ffffff") ? "#000000" : "#ffffff"
}

function meetsAA(fg, bg, large) { return ratio(fg, bg) >= (large ? 3 : 4.5) }
