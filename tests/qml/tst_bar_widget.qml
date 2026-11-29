// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import "../../plugin" as Mail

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
      property bool doNotDisturb: false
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
      property var service: null
      property QtObject shell: QtObject {
        function serviceFor(id) { return id === "dxbh.evolution-mail" ? bar.service : null }
      }
    }
  }

  Component { id: widgetComponent; Mail.BarWidget {} }

  function make(props) {
    var service = createTemporaryObject(serviceComponent, tc, props || {})
    var bar = createTemporaryObject(barComponent, tc)
    bar.service = service
    var w = createTemporaryObject(widgetComponent, tc, { bar: bar })
    tryVerify(function() { return w.service === service })
    return { w: w, s: service, bar: bar, button: findChild(w, "barButton"), pill: findChild(w, "unreadPill") }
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

  function test_right_click_before_setup_opens_the_panel() {
    var h = make({ installState: "setup", installed: false })
    h.button.pressed(Qt.RightButton)
    compare(h.s.opens, 0)
    tryVerify(function() { return h.w.opened })
  }
}
