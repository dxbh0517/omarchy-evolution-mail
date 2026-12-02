// SPDX-License-Identifier: MIT
//
// The real Service.qml against stubbed Quickshell I/O: fixtures go in through
// the same apply* functions the FileView/Process handlers call.
import QtQuick
import QtTest
import Quickshell
import qs.Commons as Commons
import "../.." as Mail

TestCase {
  id: tc
  name: "Service"

  Component { id: serviceComponent; Mail.Service {} }

  function fixture(file) {
    var xhr = new XMLHttpRequest()
    xhr.open("GET", Qt.resolvedUrl("../fixtures/state/" + file), false)
    xhr.send()
    return xhr.responseText
  }

  function make() {
    Quickshell.reset()
    var s = createTemporaryObject(serviceComponent, tc)
    verify(s !== null)
    s.ctlPath = "/plugin/bin/evolution-mail-ctl"
    Quickshell.reset()
    return s
  }

  function installed(s, stateFile) {
    s.applyStatusText(fixture("status-installed.json"), 0)
    if (stateFile) s.applyStateText(fixture(stateFile))
  }

  function ipcOf(s) {
    for (var i = 0; i < s.data.length; i++)
      if (s.data[i] && s.data[i].target === "dxbh-evolution-mail") return s.data[i]
    return null
  }

  function lastLaunch() { return Quickshell.launched[Quickshell.launched.length - 1] }

  function test_paths_follow_the_contract() {
    var s = make()
    compare(s.stateFile, "/run/user/1000/dxbh-evolution-mail/state.json")
    compare(s.bootstrapScript, s.pluginDir + "/bootstrap-run.sh")
  }

  function test_plugin_dir_is_the_manifest_folder() {
    // A fresh service (make() overrides ctlPath) resolves its own folder.
    var s = createTemporaryObject(serviceComponent, tc)
    var xhr = new XMLHttpRequest()
    xhr.open("GET", "file://" + s.pluginDir + "/manifest.json", false)
    xhr.send()
    verify(xhr.responseText.indexOf("io.github.dxbh0517.evolution-mail") > 0,
      "pluginDir holds manifest.json: " + s.pluginDir)
    compare(s.ctlPath, s.pluginDir + "/bin/evolution-mail-ctl")
  }

  function test_states_from_fixtures() {
    var s = make()
    compare(s.installState, "setup")
    s.applyStatusText(fixture("status-setup.json"), 0)
    compare(s.installState, "setup")
    installed(s, "unread.json")
    compare(s.installState, "unread")
    compare(s.unreadTotal, 3)
    compare(s.recent.length, 3)
    s.applyStateText(fixture("idle.json"))
    compare(s.installState, "idle")
    s.applyStateText(fixture("stopped.json"))
    compare(s.installState, "stopped")
    verify(!s.running)
    s.applyStateText(fixture("truncated.json"))
    compare(s.installState, "idle", "unreadable state.json falls back to ctl status")
  }

  function test_bar_show_preview_off_hides_recent() {
    var s = make()
    installed(s, "unread.json")
    s.applyPrefsText(fixture("prefs-list.txt"))
    compare(s.recent.length, 3)
    s.applyMonitorLine("bar-show-preview: false")
    compare(s.recent.length, 0)
  }

  function test_bootstrap_lifecycle() {
    var s = make()
    s.applyStatusText(fixture("status-setup.json"), 0)
    verify(s.setup([]))
    compare(s.installState, "building")
    var argv = lastLaunch()
    compare(argv[0], "omarchy-launch-floating-terminal-with-presentation")
    verify(argv[1].indexOf("bootstrap-run.sh") > 0)
    verify(argv[1].indexOf("'/run/user/1000/dxbh-evolution-mail'") > 0)
    s.bootstrapLogText = fixture("bootstrap-building.log")
    compare(s.buildProgress.step, "build evolution-data-server")
    // The script writes rc=2 (missing deps) and releases its lock.
    s.building = false
    s.applyBootstrapRc("2\n")
    compare(s.installState, "error")
    compare(s.error.action, "deps")
    verify(s.recover())
    verify(lastLaunch()[1].indexOf("'deps' '--install'") > 0)
  }

  function test_interrupted_bootstrap_offers_resume() {
    var s = make()
    s.applyStatusText(fixture("status-setup.json"), 0)
    s.bootstrapLogPresent = true
    s.bootstrapRc = null
    s.building = false
    s.lockProbed = true
    compare(s.installState, "error")
    compare(s.error.action, "bootstrap")
  }

  function test_actions_go_through_ctl() {
    var s = make()
    verify(!s.openMail(), "nothing to open before setup")
    installed(s, "unread.json")
    verify(s.openMail())
    compare(lastLaunch().join(" "), "/plugin/bin/evolution-mail-ctl open")
    s.compose()
    compare(lastLaunch().join(" "), "/plugin/bin/evolution-mail-ctl compose")
    s.checkMail()
    compare(lastLaunch().join(" "), "/plugin/bin/evolution-mail-ctl check-mail")
    s.openMessage("folder://acct-work/INBOX", "101")
    compare(lastLaunch().join(" "),
      "/plugin/bin/evolution-mail-ctl open-message --folder-uri folder://acct-work/INBOX --uid 101")
    s.applyStateText(fixture("stopped.json"))
    s.checkMail()
    compare(lastLaunch().join(" "), "/plugin/bin/evolution-mail-ctl open", "Check Mail on a closed app opens it")
  }

  function test_set_pref_quotes_gvariant_and_rejects_unknown_keys() {
    var s = make()
    installed(s, "idle.json")
    verify(s.setPref("theme", "signal"))
    compare(lastLaunch(), ["/plugin/bin/evolution-mail-ctl", "prefs", "set", "theme", "'signal'"])
    compare(s.prefs.theme, "signal", "instant feedback before the monitor confirms")
    s.setPref("notify-sound", false)
    compare(lastLaunch()[4], "false")
    verify(!s.setPref("not-a-key", "x"))
  }

  function test_mirrors_omarchy_once_prefs_are_known() {
    var s = make()
    installed(s, "idle.json")
    s.systemColorScheme = "prefer-dark"
    s.mirrorOmarchy()
    compare(Quickshell.launched.length, 0, "nothing mirrored before prefs load")
    s.applyPrefsText(fixture("prefs-list.txt"))
    s.mirrorOmarchy()
    // accent (#66ccaa) and scheme (prefer-dark) already match; only the font differs.
    compare(Quickshell.launched.length, 1, JSON.stringify(Quickshell.launched))
    compare(lastLaunch(), ["/plugin/bin/evolution-mail-ctl", "prefs", "set", "omarchy-mono-font", "'JetBrainsMono Nerd Font'"])
    s.mirrorOmarchy()
    compare(Quickshell.launched.length, 1, "no echo once in sync")
    Commons.Color.accent = "#123456"
    s.mirrorOmarchy()
    compare(lastLaunch()[3], "omarchy-accent")
    compare(lastLaunch()[4], "'#123456'")
    Commons.Color.accent = "#66ccaa"
  }

  function test_monitor_line_updates_theme() {
    var s = make()
    installed(s, "idle.json")
    s.applyPrefsText(fixture("prefs-list.txt"))
    compare(s.activeTheme, "nightfall", "auto + prefer-dark")
    s.applyMonitorLine("theme: 'ink-bone'")
    compare(s.activeTheme, "ink-bone")
  }

  function test_ipc_target_answers() {
    var s = make()
    var ipc = ipcOf(s)
    verify(ipc !== null, "IpcHandler with target dxbh-evolution-mail")
    compare(ipc.installState(), "setup")
    compare(ipc.badgeText(), "")
    installed(s, "unread.json")
    compare(ipc.badgeText(), "3")
    compare(ipc.installState(), "unread")
    compare(ipc.themeName(), "daylight", "auto without a known scheme")
    s.applyStateText(fixture("no-preview.json"))
    compare(ipc.badgeText(), "99+")
    var st = JSON.parse(ipc.status())
    compare(st.unreadTotal, 120)
    s.applyStateText(fixture("stopped.json"))
    compare(ipc.badgeText(), "", "no badge while Mail is closed")
  }
}
