// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import Quickshell
import "../.." as Mail

TestCase {
  id: tc
  name: "BarWidget"
  width: 200
  height: 60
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
      property var prefs: ({})
      property string activeTheme: "nightfall"
      property string systemColorScheme: "prefer-dark"
      property int opens: 0
      property int checks: 0
      function openMail() { opens++; return true }
      function checkMail() { checks++; return true }
      function refresh() {}
    }
  }

  Component {
    id: barComponent
    QtObject {
      id: bar
      property bool vertical: false
      property bool underFullscreen: false
      property var service: null
      property QtObject shell: QtObject {
        function serviceFor(id) { return id === "io.github.dxbh0517.evolution-mail" ? bar.service : null }
      }
    }
  }

  Component { id: widgetComponent; Mail.BarWidget {} }

  function fixture(file) {
    var xhr = new XMLHttpRequest()
    xhr.open("GET", Qt.resolvedUrl("../fixtures/state/" + file), false)
    xhr.send()
    return xhr.responseText
  }

  function ipcOf(s) {
    for (var i = 0; i < s.data.length; i++)
      if (s.data[i] && s.data[i].target === "dxbh-evolution-mail") return s.data[i]
    return null
  }

  function make(props) {
    var service = createTemporaryObject(serviceComponent, tc, props || {})
    var bar = createTemporaryObject(barComponent, tc)
    bar.service = service
    var w = createTemporaryObject(widgetComponent, tc, { bar: bar })
    tryVerify(function() { return w.service === service })
    return { w: w, s: service, bar: bar, button: findChild(w, "barButton"), pill: findChild(w, "unreadPill") }
  }

  function makeNullService() {
    var bar = createTemporaryObject(barComponent, tc)   // shell.serviceFor -> null
    var w = createTemporaryObject(widgetComponent, tc, { bar: bar })
    tryVerify(function() { return w.shellServiceNull })
    // The minute-long retry window has run out: the widget gives up and
    // embeds its own service instead of showing an empty badge.
    w.triesExhausted = true
    w.embedFallback()
    return { w: w, bar: bar, button: findChild(w, "barButton"), pill: findChild(w, "unreadPill") }
  }

  function test_idle_is_a_plain_envelope() {
    var h = make()
    compare(h.button.text, "\u{F01F0}")
    verify(!h.pill.visible)
    verify(!h.button.dimmed)
    verify(!h.button.active)
  }

  function test_unread_shows_the_pill() {
    var h = make({ installState: "unread", unreadTotal: 4 })
    compare(h.button.text, "\u{F01EE}")
    verify(h.pill.visible)
    compare(findChild(h.pill, "") === null, false)
    compare(h.w.badge, "4")
    h.s.unreadTotal = 250
    compare(h.w.badge, "99+")
    verify(h.w.implicitWidth > h.button.implicitWidth, "pill widens the widget")
    compare(h.button.tooltipText, "99+ unread messages")
  }

  function test_vertical_bar_has_no_pill_but_keeps_the_count_in_the_tooltip() {
    var h = make({ installState: "unread", unreadTotal: 2 })
    h.bar.vertical = true
    verify(!h.pill.visible)
    compare(h.button.tooltipText, "2 unread messages")
  }

  function test_vertical_bar_marks_unread_with_a_dot() {
    var h = make({ installState: "unread", unreadTotal: 2 })
    var dot = findChild(h.w, "unreadDot")
    verify(!dot.visible, "horizontal bars use the pill")
    h.bar.vertical = true
    verify(dot.visible)
    h.s.installState = "idle"
    verify(!dot.visible, "no unread, no dot")
  }

  function test_grows_away_from_the_fixed_edge() {
    var h = make({ installState: "unread", unreadTotal: 3 })
    h.w.width = 200
    h.w.fixedEdge = "start"
    compare(h.button.x, 0)
    h.w.fixedEdge = "end"
    compare(h.pill.x + h.pill.width, 200, "the end edge stays put")
    h.w.fixedEdge = "center"
    verify(h.button.x > 0 && h.pill.x + h.pill.width < 200)
  }

  function test_service_that_loads_after_the_widget() {
    var service = createTemporaryObject(serviceComponent, tc, {})
    var bar = createTemporaryObject(barComponent, tc)
    var w = createTemporaryObject(widgetComponent, tc, { bar: bar })
    compare(w.service, null)
    bar.service = service
    tryVerify(function() { return w.service === service }, 2000, "the lookup retries until the service exists")
  }

  function test_hides_badges_under_fullscreen() {
    var h = make({ installState: "unread", unreadTotal: 1 })
    verify(h.pill.visible)
    h.bar.underFullscreen = true
    verify(!h.pill.visible)
  }

  function test_quiet_and_alert_states() {
    var h = make({ installState: "stopped", unreadTotal: 5 })
    verify(h.button.dimmed)
    verify(!h.pill.visible, "a closed app shows no stale count")
    h.s.installState = "setup"
    verify(h.button.dimmed)
    h.s.installState = "building"
    verify(h.button.dimmed)
    h.s.installState = "error"
    verify(h.button.active, "error uses the bar's urgent colour")
    verify(!h.button.dimmed)
  }

  function test_clicks() {
    var h = make({ installState: "unread", unreadTotal: 1 })
    h.button.pressed(Qt.MiddleButton)
    compare(h.s.checks, 1)
    h.button.pressed(Qt.RightButton)
    compare(h.s.opens, 1)
    verify(!h.w.opened)
    h.button.pressed(Qt.LeftButton)
    tryVerify(function() { return h.w.opened })
    h.button.pressed(Qt.LeftButton)
    tryVerify(function() { return !h.w.opened })
  }

  function test_null_service_embeds_a_local_service_and_keeps_the_badge() {
    // Issue #12: a replacement bar's facade can answer null even while the
    // headless service runs; the widget then embeds its own Service.
    var h = makeNullService()
    var local = h.w.localService
    verify(local !== null, "the widget embeds a local service")
    verify(h.w.service === local)
    local.applyStateText(fixture("unread.json"))
    compare(h.w.mailState, "unread")
    compare(h.w.badge, "3")
    verify(h.pill.visible, "the badge survives without the shell service")
    local.applyStateText(fixture("idle.json"))
    compare(h.w.mailState, "idle")
  }

  function test_embedded_service_has_no_ipc_and_no_mirroring() {
    var h = makeNullService()
    var local = h.w.localService
    var ipc = ipcOf(local)
    verify(ipc !== null, "the embedded service still owns an ipc target object")
    compare(ipc.enabled, false,
      "the embedded service never claims the ipc target a second time")
    Quickshell.reset()
    local.systemColorScheme = "prefer-dark"
    local.applyPrefsText(fixture("prefs-list.txt"))
    compare(Quickshell.launched.length, 0,
      "mirroring writes nothing: the headless service already keeps prefs in sync")
  }

  function test_right_click_before_setup_opens_the_panel() {
    var h = make({ installState: "setup", installed: false })
    h.button.pressed(Qt.RightButton)
    compare(h.s.opens, 0)
    tryVerify(function() { return h.w.opened })
  }
}
