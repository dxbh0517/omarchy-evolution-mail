// SPDX-License-Identifier: MIT
//
// Headless service (entryPoints.service). It owns everything the bar and
// panel show:
//   - state.json (FileView, watched) → unreadTotal / accounts / recent
//   - `evolution-mail-ctl status --json` → installed / running
//   - the panel-run bootstrap (bootstrap-run.sh) → building / error
//   - `gsettings monitor org.dxbh.EvolutionMail` → prefs
//   - mirrors Omarchy accent, mono font and color-scheme into prefs
//   - IpcHandler target "dxbh-evolution-mail" (docs/CONTRACT.md)
// Logic lives in StateModel.js; this file only wires I/O to it.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "StateModel.js" as StateModel
import "Format.js" as Format

Item {
  id: root
  visible: false
  width: 0
  height: 0

  // Injected by the shell.
  property var shell: null
  property var manifest: null
  // Set when the bar widget embeds a widget-local fallback service (issue #12):
  // no second IpcHandler target registration, no theme-mirroring writes.
  property bool embedded: false

  readonly property string pluginId: "io.github.dxbh0517.evolution-mail"
  readonly property string ipcTarget: "dxbh-evolution-mail"
  readonly property string schemaId: "org.dxbh.EvolutionMail"

  // ---- Paths (overridable so tests and hermetic sessions can point elsewhere)
  readonly property string home: Quickshell.env("HOME") || ""
  // The entry points sit at the plugin folder's root.
  property string pluginDir: {
    var url = Qt.resolvedUrl(".").toString()
    url = url.indexOf("file://") === 0 ? url.substring(7) : url
    return url.replace(/\/$/, "")
  }
  property string ctlPath: pluginDir + "/bin/evolution-mail-ctl"
  property string bootstrapScript: pluginDir + "/bootstrap-run.sh"
  property string runtimeDir: {
    var custom = Quickshell.env("DXBH_EVOLUTION_MAIL_STATE_DIR")
    if (custom) return custom
    var rt = Quickshell.env("XDG_RUNTIME_DIR")
    return (rt ? rt : "/run/user/" + (Quickshell.env("UID") || "1000")) + "/dxbh-evolution-mail"
  }
  readonly property string stateFile: runtimeDir + "/state.json"
  readonly property string bootstrapLog: runtimeDir + "/bootstrap.log"
  readonly property string bootstrapRcFile: runtimeDir + "/bootstrap.rc"
  readonly property string bootstrapLock: runtimeDir + "/bootstrap.lock"
  readonly property string schemaDir: home + "/.local/opt/dxbh-evolution-mail/current/share/glib-2.0/schemas"

  // ---- Raw inputs
  property var mailState: StateModel.emptyState()
  property var status: null
  property var statusRc: null
  property bool ctlAvailable: true
  property bool building: false
  property bool bootstrapLogPresent: false
  property var bootstrapRc: null
  property string bootstrapLogText: ""
  // The terminal takes a moment to start the script; until it holds the lock
  // the panel keeps showing "building" rather than flicking back.
  property double setupStartedAt: 0
  readonly property int setupGraceMs: 15000

  // ---- Derived state the bar and panel bind to
  readonly property bool interrupted: !building && bootstrapLogPresent && bootstrapRc === null && lockProbed
    && !(status && status.installed)
  property bool lockProbed: false
  readonly property string installState: StateModel.deriveInstallState({
    ctlAvailable: ctlAvailable, status: status, statusRc: statusRc, state: mailState,
    building: building, bootstrapRc: bootstrapRc, interrupted: interrupted
  })
  readonly property bool installed: installState !== "building"
    && (status ? status.installed : mailState.ok)
  readonly property bool running: mailState.ok ? mailState.running : (status ? status.running : false)
  readonly property int unreadTotal: mailState.ok ? mailState.unreadTotal : (status ? status.unreadTotal : 0)
  readonly property var accounts: mailState.accounts
  readonly property var recent: prefs["bar-show-preview"] === false ? [] : mailState.recent
  readonly property bool rebuildAvailable: status ? status.rebuildAvailable : false
  readonly property var buildProgress: StateModel.parseBuildProgress(bootstrapLogText)
  readonly property var error: installState === "error"
    ? StateModel.errorInfo(typeof bootstrapRc === "number" ? bootstrapRc : (statusRc || 1), interrupted)
    : null

  // ---- Preferences (mirror of GSettings, via ctl prefs list + gsettings monitor)
  property var prefs: ({})
  property bool prefsLoaded: false
  property string systemColorScheme: ""
  readonly property string activeTheme: StateModel.resolveTheme(prefs.theme, prefs["omarchy-color-scheme"] || systemColorScheme)

  // ---- Omarchy sources mirrored into prefs (PLAN §6 "Settings sync")
  readonly property string omarchyAccent: String(Commons.Color.accent)
  readonly property string omarchyMonoFont: Commons.Style.fontFamily

  // No Do Not Disturb lookup: third-party plugins may only reach their own
  // service (PluginShellApi). The new-mail sound follows its own switch.

  // ---- Bar text helpers (also the IPC answers)
  function badgeText() { return Format.badgeText(installState === "unread" ? unreadTotal : 0) }
  function themeName() { return activeTheme }

  // ---- Wiring helpers
  function applyStateText(text) { mailState = StateModel.parseState(text) }
  function applyStatusText(text, rc) {
    statusRc = rc
    ctlAvailable = rc !== 127
    status = rc === 0 ? StateModel.parseStatus(text) : null
  }
  function applyPrefsText(text) {
    prefs = StateModel.parsePrefsList(text)
    prefsLoaded = true
    Qt.callLater(mirrorOmarchy)
  }
  function applyMonitorLine(line) {
    var change = StateModel.parseMonitorLine(line)
    if (change) prefs = StateModel.withPref(prefs, change.key, change.value)
  }
  function applyBootstrapRc(text) {
    var t = String(text || "").trim()
    bootstrapRc = t === "" ? null : Number(t)
  }

  function refresh() {
    stateView.reload()
    statusProc.running = false
    statusProc.running = true
    probeBootstrap()
  }

  function probeBootstrap() {
    rcView.reload()
    logView.reload()
    lockProbe.running = false
    lockProbe.running = true
  }

  function loadPrefs() {
    if (!status || !status.installed) return
    prefsProc.running = false
    prefsProc.running = true
    prefsMonitor.running = true
  }

  // ---- Commands (fire and forget; state comes back through the watchers)
  function exec(argv) {
    Quickshell.execDetached(argv)
    return true
  }
  function ctl(args) { return exec([ctlPath].concat(args)) }

  function terminal(args) {
    var parts = [ctlPath].concat(args).map(function(a) { return "'" + String(a).replace(/'/g, "'\\''") + "'" })
    return exec(["omarchy-launch-floating-terminal-with-presentation", parts.join(" ")])
  }

  function setup(extraArgs) {
    var argv = ["bash", bootstrapScript, ctlPath, runtimeDir].concat(extraArgs || [])
    var cmd = argv.map(function(a) { return "'" + String(a).replace(/'/g, "'\\''") + "'" }).join(" ")
    building = true
    bootstrapRc = null
    setupStartedAt = Date.now()
    exec(["omarchy-launch-floating-terminal-with-presentation", cmd])
    buildPoll.start()
    return true
  }

  function recover() {
    var e = error
    if (!e) return false
    switch (e.action) {
    case "deps": return terminal(["deps", "--install"])
    case "unmask": return setup(["--unmask-eds", "--yes"])
    case "bootstrap": return setup([])
    default: return terminal(["doctor"])
    }
  }

  function openMail() { return installed ? ctl(["open"]) : false }
  function compose() { return installed ? ctl(["compose"]) : false }
  function checkMail() { return running ? ctl(["check-mail"]) : openMail() }
  function openMessage(folderUri, uid) {
    if (!installed || !folderUri || !uid) return false
    return ctl(["open-message", "--folder-uri", String(folderUri), "--uid", String(uid)])
  }

  function setPref(key, value) {
    if (StateModel.PREF_KEYS.indexOf(key) < 0 || !installed) return false
    prefs = StateModel.withPref(prefs, key, value)  // instant feedback; monitor confirms
    return ctl(["prefs", "set", key, StateModel.gvariantFor(value)])
  }

  function mirrorOmarchy() {
    if (embedded) return false
    var accent = omarchyAccent.length === 9 ? "#" + omarchyAccent.substring(3) : omarchyAccent
    var pairs = [["omarchy-accent", accent], ["omarchy-mono-font", omarchyMonoFont],
                 ["omarchy-color-scheme", systemColorScheme]]
    for (let i = 0; i < pairs.length; i++) {
      if (StateModel.shouldMirror(prefsLoaded, prefs, pairs[i][0], pairs[i][1]))
        setPref(pairs[i][0], pairs[i][1])
    }
  }

  onOmarchyAccentChanged: mirrorTimer.restart()
  onOmarchyMonoFontChanged: mirrorTimer.restart()
  onSystemColorSchemeChanged: mirrorTimer.restart()
  onStatusChanged: if (status && status.installed && !prefsLoaded) loadPrefs()

  Timer {
    id: mirrorTimer
    interval: 400
    onTriggered: root.mirrorOmarchy()
  }

  // ---- state.json
  FileView {
    id: stateView
    path: root.stateFile
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.applyStateText(text())
    onLoadFailed: root.applyStateText("")
  }

  // ---- install status
  Process {
    id: statusProc
    command: [root.ctlPath, "status", "--json"]
    stdout: StdioCollector { id: statusOut }
    onExited: function(exitCode) { root.applyStatusText(statusOut.text, exitCode) }
  }

  // Slow poll: install state only changes on bootstrap/activate/teardown,
  // and running/unread come live from state.json.
  Timer {
    interval: 60000
    running: true
    repeat: true
    onTriggered: { statusProc.running = false; statusProc.running = true }
  }

  // ---- bootstrap progress
  FileView {
    id: logView
    path: root.bootstrapLog
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { root.bootstrapLogPresent = true; root.bootstrapLogText = text() }
    onLoadFailed: { root.bootstrapLogPresent = false; root.bootstrapLogText = "" }
  }

  FileView {
    id: rcView
    path: root.bootstrapRcFile
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.applyBootstrapRc(text())
      root.building = false
      buildPoll.stop()
      statusProc.running = false
      statusProc.running = true
    }
    onLoadFailed: root.bootstrapRc = null
  }

  // Exit 0 → the lock is free (no bootstrap running); 1 → held.
  Process {
    id: lockProbe
    command: ["flock", "-n", root.bootstrapLock, "true"]
    onExited: function(exitCode) {
      root.lockProbed = true
      var starting = Date.now() - root.setupStartedAt < root.setupGraceMs
      root.building = starting || (exitCode !== 0 && root.bootstrapLogPresent && root.bootstrapRc === null)
    }
  }

  Timer {
    id: buildPoll
    interval: 5000
    repeat: true
    onTriggered: root.probeBootstrap()
  }

  // ---- prefs
  Process {
    id: prefsProc
    command: [root.ctlPath, "prefs", "list"]
    stdout: StdioCollector { id: prefsOut }
    onExited: function(exitCode) { if (exitCode === 0) root.applyPrefsText(prefsOut.text) }
  }

  Process {
    id: prefsMonitor
    command: ["env", "GSETTINGS_SCHEMA_DIR=" + root.schemaDir, "gsettings", "monitor", root.schemaId]
    stdout: SplitParser { onRead: function(line) { root.applyMonitorLine(line) } }
  }

  // ---- system color scheme (org.gnome.desktop.interface color-scheme)
  Process {
    id: schemeGet
    command: ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"]
    stdout: StdioCollector { id: schemeOut }
    onExited: function(exitCode) {
      if (exitCode === 0) root.systemColorScheme = String(StateModel.parseGVariant(schemeOut.text))
    }
  }

  Process {
    id: schemeMonitor
    command: ["gsettings", "monitor", "org.gnome.desktop.interface", "color-scheme"]
    stdout: SplitParser {
      onRead: function(line) {
        var change = StateModel.parseMonitorLine(line)
        if (change) root.systemColorScheme = String(change.value)
      }
    }
  }

  Component.onCompleted: {
    schemeGet.running = true
    schemeMonitor.running = true
    refresh()
    // The embedded flag may be set by the instantiator right after creation;
    // re-check once the event loop turns so no mirror write slips through.
    if (embedded) Qt.callLater(mirrorOmarchy)
  }

  // ---- IPC (CONTRACT: target dxbh-evolution-mail). The widget's embedded
  // fallback service must not claim the target a second time.
  IpcHandler {
    enabled: !root.embedded
    target: root.ipcTarget

    function badgeText(): string { return root.badgeText() }
    function themeName(): string { return root.themeName() }
    function installState(): string { return root.installState }
    function unreadTotal(): int { return root.unreadTotal }
    function status(): string {
      return JSON.stringify({
        installState: root.installState, running: root.running, unreadTotal: root.unreadTotal,
        theme: root.activeTheme, rebuildAvailable: root.rebuildAvailable,
        step: root.buildProgress.step
      })
    }
    function refresh(): void { root.refresh() }
    function openMail(): void { root.openMail() }
    function checkMail(): void { root.checkMail() }
    function compose(): void { root.compose() }
  }
}