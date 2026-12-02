// SPDX-License-Identifier: MIT
//
// Pure state logic for the Mail bar plugin. No QML types, no I/O: the
// Service feeds text in and binds to what comes out, and tests/qml exercises
// every function here directly. See docs/CONTRACT.md for the shapes.
.pragma library

var STATES = ["setup", "building", "idle", "unread", "stopped", "error"]
var THEMES = ["auto", "daylight", "nightfall", "harbor", "ink-bone", "signal"]
var PREF_KEYS = ["theme", "accent-source", "accent-custom", "omarchy-accent",
  "omarchy-mono-font", "omarchy-color-scheme", "ui-font", "mono-font", "density",
  "keep-running", "notify-sound", "notify-sound-name", "bar-show-preview"]
var RECENT_MAX = 5

// CONTRACT exit codes.
var EXIT = { ok: 0, error: 1, deps: 2, build: 3, skew: 4, masked: 5, conflict: 6, noDisplay: 7 }

function _str(v) { return typeof v === "string" ? v : (v === undefined || v === null ? "" : String(v)) }
function _int(v) {
  var n = Number(v)
  return isFinite(n) && n > 0 ? Math.floor(n) : 0
}

function emptyState() {
  return { ok: false, schema: 0, running: false, pid: 0, updatedAt: "", unreadTotal: 0, accounts: [], recent: [] }
}

// state.json v1 → a sanitised object. Anything unreadable gives ok:false and
// zero counts; a wrong schema is refused rather than half-read.
function parseState(text) {
  var out = emptyState()
  if (!text || typeof text !== "string") return out
  var raw
  try { raw = JSON.parse(text) } catch (e) { return out }
  if (!raw || typeof raw !== "object" || raw.schema !== 1) return out
  out.ok = true
  out.schema = 1
  out.running = raw.running === true
  out.pid = _int(raw.pid)
  out.updatedAt = _str(raw.updatedAt)
  out.unreadTotal = _int(raw.unreadTotal)
  var accounts = Array.isArray(raw.accounts) ? raw.accounts : []
  for (var i = 0; i < accounts.length; i++) {
    var a = accounts[i]
    if (!a || typeof a !== "object") continue
    out.accounts.push({ uid: _str(a.uid), name: _str(a.name), unread: _int(a.unread) })
  }
  var recent = Array.isArray(raw.recent) ? raw.recent : []
  for (var j = 0; j < recent.length && out.recent.length < RECENT_MAX; j++) {
    var r = recent[j]
    if (!r || typeof r !== "object" || !r.folderUri || !r.uid) continue
    out.recent.push({
      folderUri: _str(r.folderUri), uid: _str(r.uid), messageId: _str(r.messageId),
      from: _str(r.from), subject: _str(r.subject), date: _str(r.date)
    })
  }
  return out
}

// `evolution-mail-ctl status --json` → object or null.
function parseStatus(text) {
  if (!text || typeof text !== "string") return null
  try {
    var s = JSON.parse(text)
    if (!s || typeof s !== "object" || typeof s.state !== "string") return null
    return {
      installed: s.installed === true,
      state: s.state,
      running: s.running === true,
      unreadTotal: _int(s.unreadTotal),
      rebuildAvailable: s.rebuildAvailable === true,
      lockhash: _str(s.lockhash),
      installedLockhash: _str(s.installedLockhash)
    }
  } catch (e) {
    return null
  }
}

// Inputs (all optional):
//   ctlAvailable  bool   the control script ran at all
//   status        object parseStatus() result
//   statusRc      int    exit code of `status --json`
//   state         object parseState() result
//   building      bool   a bootstrap holds its lock
//   bootstrapRc   int    last bootstrap exit code, null when none recorded
//   interrupted   bool   a bootstrap log exists with no rc and no lock
function deriveInstallState(i) {
  i = i || {}
  if (i.building) return "building"
  if (i.interrupted) return "error"
  if (typeof i.bootstrapRc === "number" && i.bootstrapRc !== EXIT.ok && i.bootstrapRc !== EXIT.noDisplay)
    return "error"
  if (typeof i.statusRc === "number" && i.statusRc !== 0 && i.statusRc !== 127 && i.ctlAvailable !== false)
    return "error"
  var st = i.state && i.state.ok ? i.state : null
  var installed = i.status ? i.status.installed : (st !== null)
  if (!installed) return "setup"
  var running = st ? st.running : (i.status ? i.status.running : false)
  if (!running) return "stopped"
  var unread = st ? st.unreadTotal : (i.status ? i.status.unreadTotal : 0)
  return unread > 0 ? "unread" : "idle"
}

// One line of cause and one recovery action per exit code (DESIGN C5).
function errorInfo(code, interrupted) {
  if (interrupted)
    return { code: -1, message: "Setup stopped before it finished.", action: "bootstrap", actionLabel: "Resume setup" }
  switch (code) {
  case EXIT.deps:
    return { code: code, message: "Some build packages are missing.", action: "deps", actionLabel: "Install packages" }
  case EXIT.build:
    return { code: code, message: "The build failed. The log is in the terminal.", action: "bootstrap", actionLabel: "Rebuild" }
  case EXIT.skew:
    return { code: code, message: "The installed build is older than this plugin.", action: "bootstrap", actionLabel: "Rebuild" }
  case EXIT.masked:
    return { code: code, message: "Evolution data services are masked on this system.", action: "unmask", actionLabel: "Unmask and set up" }
  case EXIT.conflict:
    return { code: code, message: "Another Evolution owns the mail service.", action: "doctor", actionLabel: "Run doctor" }
  default:
    return { code: code, message: "Mail could not start (code " + code + ").", action: "doctor", actionLabel: "Run doctor" }
  }
}

// Progress for DESIGN C2: the last "==> step" line, plus a ninja [n/m] count
// when one follows it.
function parseBuildProgress(logText) {
  var out = { step: "", done: 0, total: 0, fraction: -1 }
  if (!logText) return out
  var lines = String(logText).split(/\r?\n/)
  for (var i = lines.length - 1; i >= 0; i--) {
    var line = lines[i]
    if (out.total === 0) {
      var m = /^\[(\d+)\/(\d+)\]/.exec(line)
      if (m) {
        out.done = Number(m[1])
        out.total = Number(m[2])
        out.fraction = out.total > 0 ? Math.min(1, out.done / out.total) : -1
      }
    }
    if (line.indexOf("==> ") === 0) {
      out.step = line.substring(4).trim()
      break
    }
  }
  return out
}

// GVariant text → JS. Covers what our schema uses: strings, booleans, ints.
function parseGVariant(text) {
  var t = _str(text).trim()
  if (t === "true") return true
  if (t === "false") return false
  if (/^-?\d+$/.test(t)) return Number(t)
  var q = t.length >= 2 ? t.charAt(0) : ""
  if ((q === "'" || q === "\"") && t.charAt(t.length - 1) === q) {
    var body = t.substring(1, t.length - 1)
    return body.replace(/\\(.)/g, "$1")
  }
  return t
}

function gvariantString(value) {
  return "'" + _str(value).replace(/\\/g, "\\\\").replace(/'/g, "\\'") + "'"
}

function gvariantFor(value) {
  if (typeof value === "boolean") return value ? "true" : "false"
  if (typeof value === "number") return String(Math.round(value))
  return gvariantString(value)
}

// `gsettings list-recursively` output → { key: value }.
function parsePrefsList(text) {
  var prefs = {}
  var lines = _str(text).split(/\r?\n/)
  for (var i = 0; i < lines.length; i++) {
    var m = /^\S+\s+(\S+)\s+(.*)$/.exec(lines[i])
    if (m && PREF_KEYS.indexOf(m[1]) >= 0) prefs[m[1]] = parseGVariant(m[2])
  }
  return prefs
}

// One `gsettings monitor SCHEMA [KEY]` line: "key: value".
function parseMonitorLine(line) {
  var m = /^([a-z0-9-]+):\s(.*)$/.exec(_str(line).trim())
  if (!m) return null
  return { key: m[1], value: parseGVariant(m[2]) }
}

function withPref(prefs, key, value) {
  var next = {}
  for (var k in prefs) next[k] = prefs[k]
  next[key] = value
  return next
}

// Mirror only real changes, and only once the current value is known: that
// is what keeps the Service and the Appearance page from echoing each other.
function shouldMirror(prefsLoaded, prefs, key, value) {
  if (!prefsLoaded || value === undefined || value === null || value === "") return false
  return !prefs || prefs[key] !== value
}

function isDarkScheme(scheme) { return _str(scheme).indexOf("dark") >= 0 }

function resolveTheme(theme, colorScheme) {
  var t = THEMES.indexOf(theme) > 0 ? theme : "auto"
  if (t !== "auto") return t
  return isDarkScheme(colorScheme) ? "nightfall" : "daylight"
}

function themeIsDark(name) { return name === "nightfall" || name === "signal" }
