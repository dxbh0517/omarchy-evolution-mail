// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import "../../plugin" as Mail

TestCase {
  id: tc
  name: "Panel"
  width: 420
  height: 700
  visible: true
  when: windowShown

  Component {
    id: serviceComponent
    QtObject {
      property string installState: "idle"
      property int unreadTotal: 0
      property bool installed: true
      property var recent: []
      property var accounts: []
      property var buildProgress: ({ step: "", fraction: -1, done: 0, total: 0 })
      property var error: null
      property bool rebuildAvailable: false
      property var prefs: ({ theme: "auto", "accent-source": "omarchy", "notify-sound": true, "bar-show-preview": true })
      property string activeTheme: "nightfall"
      property string systemColorScheme: "prefer-dark"
      property bool doNotDisturb: false
      property var calls: []
      function log(x) { calls = calls.concat([x]); return true }
      function openMail() { return log("open") }
      function compose() { return log("compose") }
      function checkMail() { return log("check") }
      function openMessage(f, u) { return log("message " + f + " " + u) }
      function setup(a) { return log("setup " + a.join(" ")) }
      function recover() { return log("recover") }
      function setPref(k, v) { prefs = Object.assign({}, prefs, { [k]: v }); return log("pref " + k + "=" + v) }
    }
  }

  Component { id: panelComponent; Mail.Panel {} }

  function make(props) {
    var s = createTemporaryObject(serviceComponent, tc, props || {})
    var p = createTemporaryObject(panelComponent, tc, { service: s })
    p.open()
    tryVerify(function() { return findChild(p, "panelBody") !== null })
    return { p: p, s: s }
  }

  function visibleChild(p, name) {
    var c = findChild(p, name)
    return c !== null && c.visible
  }

  function test_setup_shows_consent_and_one_action() {
    var h = make({ installState: "setup", installed: false })
    compare(h.p.view, "setup")
    verify(visibleChild(h.p, "setupConsent"))
    verify(visibleChild(h.p, "setupButton"))
    verify(!visibleChild(h.p, "settingsButton"), "no settings before install")
    verify(!visibleChild(h.p, "actionsRow"))
    findChild(h.p, "setupButton").clicked()
    compare(h.s.calls[0], "setup ")
  }

  function test_building_shows_the_step_and_a_determinate_bar() {
    var h = make({ installState: "building", installed: false,
      buildProgress: { step: "build evolution", fraction: 0.25, done: 1, total: 4 } })
    verify(!visibleChild(h.p, "setupButton"))
    verify(visibleChild(h.p, "buildStep"))
    compare(findChild(h.p, "buildStep").text, "build evolution")
    verify(visibleChild(h.p, "buildBar"))
    h.s.buildProgress = { step: "fetch", fraction: -1, done: 0, total: 0 }
    verify(!visibleChild(h.p, "buildBar"), "no fake progress")
  }

  function test_error_shows_cause_and_one_recovery() {
    var h = make({ installState: "error", installed: false,
      error: { code: 2, message: "Some build packages are missing.", action: "deps", actionLabel: "Install packages" } })
    compare(h.p.view, "error")
    compare(findChild(h.p, "errorMessage").text, "Some build packages are missing.")
    compare(findChild(h.p, "recoverButton").text, "Install packages")
    findChild(h.p, "recoverButton").clicked()
    compare(h.s.calls[0], "recover")
    verify(!h.p.opened, "panel closes after acting")
  }

  function test_unread_lists_recent_and_opens_a_message() {
    var h = make({ installState: "unread", unreadTotal: 2, recent: [
      { folderUri: "folder://w/INBOX", uid: "101", from: "Ada <ada@x.test>", subject: "Notes", date: "2026-11-29T13:49:00Z" },
      { folderUri: "folder://w/INBOX", uid: "102", from: "b@x.test", subject: "", date: "" }
    ] })
    compare(h.p.view, "mail")
    verify(!visibleChild(h.p, "emptyText"))
    var row = findChild(h.p, "recentRow0")
    verify(row !== null)
    verify(findChild(h.p, "recentRow1") !== null)
    mouseClick(row)
    compare(h.s.calls[0], "message folder://w/INBOX 101")
    verify(!h.p.opened)
  }

  function test_actions_row() {
    var h = make({ installState: "idle" })
    verify(visibleChild(h.p, "emptyText"))
    findChild(h.p, "composeButton").clicked()
    h.p.open()
    findChild(h.p, "checkMailButton").clicked()
    h.p.open()
    findChild(h.p, "openMailButton").clicked()
    compare(h.s.calls.join(","), "compose,check,open")
  }

  function test_stopped_disables_check_mail() {
    var h = make({ installState: "stopped" })
    verify(!findChild(h.p, "checkMailButton").enabled)
    compare(findChild(h.p, "emptyText").text, "Evolution Mail is closed. Open it to sync.")
  }

  function test_settings_view_writes_prefs() {
    var h = make({ installState: "idle" })
    findChild(h.p, "settingsButton").clicked()
    compare(h.p.view, "settings")
    verify(visibleChild(h.p, "settingsView"))
    verify(!visibleChild(h.p, "mailView"))
    var chip = findChild(h.p, "themeChip_graphite")
    verify(chip !== null)
    waitForRendering(chip)
    mouseClick(chip)
    compare(h.s.calls[h.s.calls.length - 1], "pref theme=graphite")
    findChild(h.p, "accentCustom").clicked()
    compare(h.s.prefs["accent-source"], "custom")
    tryVerify(function() { return visibleChild(h.p, "accentField") })
    var sound = findChild(h.p, "toggle_notify-sound")
    verify(sound.checked)
    sound.toggled()
    compare(h.s.calls[h.s.calls.length - 1], "pref notify-sound=false")
    tryVerify(function() { return !sound.checked })
  }

  function test_reopening_returns_to_mail() {
    var h = make({ installState: "idle" })
    h.p.showSettings = true
    h.p.close()
    h.p.open()
    compare(h.p.view, "mail")
  }
}
