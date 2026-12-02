// SPDX-License-Identifier: MIT
//
// Bar entry (entryPoints.barWidget): envelope glyph plus an unread pill.
//   left    toggle the panel
//   middle  Check Mail (opens Mail when it is closed)
//   right   Open Mail (the panel when not installed yet)
// States: setup / building / idle / unread / stopped / error (Service).
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "Format.js" as Format
import "Contrast.js" as Contrast

Ui.BarWidget {
  id: root
  // The host declares its style groups as plain QtObjects, so their
  // members are invisible to qmllint; read them through var properties.
  readonly property var fontTokens: Commons.Style.font
  readonly property var barTokens: Commons.Style.bar
  moduleName: "io.github.dxbh0517.evolution-mail"

  readonly property string pluginId: "io.github.dxbh0517.evolution-mail"
  // Our own service, through the capability-scoped shell facade. Services
  // load lazily and may arrive after the widget, so the lookup retries.
  property var service: null
  // True while a fullscreen window covers the bar (Omarchy 4.6+ hosts).
  // The bar facade and the lazily loaded panel, untyped for the same reason.
  readonly property var barApi: root.bar
  readonly property var panel: panelLoader.item
  readonly property bool underFullscreen: barApi !== null && barApi !== undefined
    && ("underFullscreen" in barApi) && barApi.underFullscreen === true
  readonly property string mailState: service ? service.installState : "setup"
  readonly property int unreadTotal: service ? service.unreadTotal : 0
  readonly property string badge: mailState === "unread" ? Format.badgeText(unreadTotal) : ""
  readonly property bool showPill: badge !== "" && !vertical
  // A vertical bar has no room for a count: a dot marks unread mail instead.
  readonly property bool showDot: badge !== "" && vertical

  function resolveService() {
    var shell = barApi ? barApi.shell : null
    var found = shell && typeof shell.serviceFor === "function" ? shell.serviceFor(root.pluginId) : null
    if (found !== root.service)
      root.service = found
    serviceRetry.tries = 0
    serviceRetry.running = !found && bar !== null
  }

  Timer {
    id: serviceRetry
    property int tries: 0
    interval: 250
    repeat: true
    onTriggered: {
      tries++
      root.resolveService()
      // Give up after a minute; the next bar change tries again.
      if (tries > 240)
        running = false
    }
  }

  // Shape contract for shell.summon/hide/toggle (Bar.findPanelWidget).
  readonly property bool opened: root.panel ? root.panel.opened === true : false
  readonly property bool popoutSwitchClosing: root.panel ? root.panel.popoutSwitchClosing === true : false
  function open() { if (root.panel) root.panel.openFromHotkey() }
  function close() { if (root.panel) root.panel.close() }
  function toggle() { if (root.panel) root.panel.toggle() }
  function closeForPopoutSwitch() { if (root.panel) root.panel.closeForPopoutSwitch() }
  function refresh() { if (service) service.refresh() }

  function injectPanel() {
    var p = root.panel
    if (!p) return
    p.bar = root.bar
    p.settings = root.settings
    p.anchorItem = button
    p.hostWidget = root
    p.service = root.service
  }

  function handlePress(b) {
    if (b === Qt.MiddleButton) {
      if (service && service.installed) service.checkMail()
      return
    }
    if (b === Qt.RightButton && service && service.installed) {
      service.openMail()
      return
    }
    root.toggle()
  }

  implicitWidth: content.width
  implicitHeight: content.height

  Component.onCompleted: resolveService()
  onBarChanged: {
    resolveService()
    injectPanel()
  }
  onSettingsChanged: injectPanel()
  onServiceChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  // The icon and its unread pill grow away from the bar's fixed edge, so the
  // edge the host anchors stays put when the count appears (fixedEdge).
  Item {
    id: content
    width: root.vertical ? button.implicitWidth
      : button.implicitWidth + (root.showPill ? pill.width - Commons.Style.space(4) : 0)
    height: button.implicitHeight
    x: root.vertical ? (root.width - width) / 2
      : root.fixedEdge === "end" ? root.width - width
      : root.fixedEdge === "center" ? (root.width - width) / 2 : 0
    y: !root.vertical ? (root.height - height) / 2
      : root.fixedEdge === "end" ? root.height - height
      : root.fixedEdge === "center" ? (root.height - height) / 2 : 0
  }

  Ui.BarIconButton {
    id: button
    objectName: "barButton"
    x: content.x
    y: content.y
    width: implicitWidth
    height: content.height
    bar: root.bar
    text: Format.glyphFor(root.mailState)
    slotSize: root.barTokens.statusSlot
    // Stopped and setup read quieter; error takes the bar's urgent colour.
    dimmed: root.mailState === "stopped" || root.mailState === "setup" || root.mailState === "building"
    active: root.mailState === "error"
    tooltipText: root.opened ? "" : Format.tooltipFor(root.mailState, root.unreadTotal,
      root.service ? root.service.buildProgress.step : "")
    onPressed: function(b) { root.handlePress(b) }
  }

  // Unread pill: accent fill, text picked for contrast. Tied to the button's
  // press scale so the whole widget gives the same instant feedback.
  Rectangle {
    id: pill
    objectName: "unreadPill"
    visible: root.showPill && !root.underFullscreen
    anchors.left: button.right
    anchors.leftMargin: -Commons.Style.space(4)
    anchors.verticalCenter: button.verticalCenter
    scale: button.pressScale
    height: Math.max(Commons.Style.space(14), pillText.implicitHeight + Commons.Style.space(2))
    width: Math.max(height, pillText.implicitWidth + Commons.Style.space(10))
    radius: height / 2
    color: Commons.Color.accent

    Text {
      id: pillText
      anchors.centerIn: parent
      text: root.badge
      textFormat: Text.PlainText
      color: Contrast.textOn(String(Commons.Color.accent))
      font.family: root.fontTokens.family
      font.pixelSize: root.fontTokens.caption
      font.bold: true
      font.features: { "tnum": 1 }
    }
  }

  // Vertical bars: an accent dot on the icon's corner marks unread mail.
  Rectangle {
    id: dot
    objectName: "unreadDot"
    visible: root.showDot && !root.underFullscreen
    width: Commons.Style.space(6)
    height: width
    radius: width / 2
    color: Commons.Color.accent
    border.width: 1
    border.color: root.barApi && root.barApi.background !== undefined ? root.barApi.background : "transparent"
    x: button.x + button.width - width - Commons.Style.space(3)
    y: button.y + Commons.Style.space(3)
    scale: button.pressScale
  }
}
