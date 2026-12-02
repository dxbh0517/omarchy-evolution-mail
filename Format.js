// SPDX-License-Identifier: MIT
//
// Text the bar and panel show. Pure functions; covered by tests/qml.
.pragma library

// Nerd Font glyphs (nf-md-email / email_outline / email_alert_outline).
var GLYPH_UNREAD = "\u{F01EE}"
var GLYPH_IDLE = "\u{F01F0}"
var GLYPH_ALERT = "\u{F0D42}"

// Theme previews for ThemePicker: window background, text and default accent
// copied from data/themes/<name>.css (S4). make lint-s5 checks they still match.
var THEME_PREVIEWS = {
  daylight:  { label: "Clear Day",  dark: false, bg: "#f5f5f7", fg: "#1d1d1f", accent: "#0068d6" },
  nightfall: { label: "Night Desk", dark: true,  bg: "#111113", fg: "#f5f5f7", accent: "#2a72e0" },
  harbor:    { label: "Harbor",     dark: false, bg: "#eef3f5", fg: "#15252b", accent: "#0f7a72" },
  "ink-bone":{ label: "Ink & Bone", dark: false, bg: "#f4f1ec", fg: "#1f1b16", accent: "#2f3b48" },
  signal:    { label: "Signal",     dark: true,  bg: "#0e0e0e", fg: "#fafafa", accent: "#e8e8e8" }
}

function badgeText(count) {
  var n = Number(count)
  if (!isFinite(n) || n <= 0) return ""
  return n > 99 ? "99+" : String(Math.floor(n))
}

function glyphFor(state) {
  if (state === "unread") return GLYPH_UNREAD
  if (state === "error") return GLYPH_ALERT
  return GLYPH_IDLE
}

// Text for an Omarchy component whose Text format we cannot set (the bar
// tooltip): no markup-shaped input reaches it, and it stays short.
function neutralize(text, maxLength) {
  var s = String(text === undefined || text === null ? "" : text)
    .replace(/</g, "\u2039").replace(/>/g, "\u203A")
  var max = maxLength || 120
  return s.length > max ? s.substring(0, max - 1) + "\u2026" : s
}

function tooltipFor(state, unread, step) {
  switch (state) {
  case "setup": return "Mail — set up Evolution Mail"
  case "building": return step ? "Mail — building: " + neutralize(step) : "Mail — building"
  case "unread": return unread === 1 ? "1 unread message" : badgeText(unread) + " unread messages"
  case "stopped": return "Mail — not running"
  case "error": return "Mail — needs attention"
  default: return "Mail — no unread messages"
  }
}

function stateTitle(state, unread) {
  switch (state) {
  case "setup": return "Set up Mail"
  case "building": return "Setting up Mail"
  case "unread": return unread === 1 ? "1 unread" : badgeText(unread) + " unread"
  case "stopped": return "Mail is closed"
  case "error": return "Mail needs attention"
  default: return "No unread mail"
  }
}

// "Ada Lovelace <ada@example.org>" → "Ada Lovelace"; bare address stays.
function senderName(from) {
  var s = String(from || "").trim()
  if (s === "") return "Unknown sender"
  var m = /^"?([^"<]*?)"?\s*<([^>]+)>$/.exec(s)
  if (m) return m[1].trim() !== "" ? m[1].trim() : m[2].trim()
  return s
}

function subjectOrPlaceholder(subject) {
  var s = String(subject || "").trim()
  return s === "" ? "(no subject)" : s
}

var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

// Short Apple Mail–style time: "now", "12m", "3h", "Yesterday", "Nov 27".
function relativeTime(iso, nowMs) {
  var t = Date.parse(iso)
  if (!isFinite(t)) return ""
  var now = typeof nowMs === "number" ? nowMs : Date.now()
  var diff = Math.max(0, now - t)
  var min = Math.floor(diff / 60000)
  if (min < 1) return "now"
  if (min < 60) return min + "m"
  var hours = Math.floor(min / 60)
  if (hours < 24) return hours + "h"
  if (hours < 48) return "Yesterday"
  var d = new Date(t)
  return MONTHS[d.getUTCMonth()] + " " + d.getUTCDate()
}

function accountsSummary(accounts) {
  if (!accounts || accounts.length === 0) return ""
  var parts = []
  for (var i = 0; i < accounts.length; i++) {
    var a = accounts[i]
    if (a && a.unread > 0) parts.push((a.name || "Account") + " " + badgeText(a.unread))
  }
  return parts.join(" · ")
}
