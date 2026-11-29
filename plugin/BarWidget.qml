// SPDX-License-Identifier: MIT
//
// Bar entry (entryPoints.barWidget): envelope glyph plus an unread pill.
//   left    toggle the panel
//   middle  Check Mail (opens Mail when it is closed)
//   right   Open Mail (the panel when not installed yet)
// States: setup / building / idle / unread / stopped / error (Service).
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format
import "Contrast.js" as Contrast

BarWidget {
  id: root
  moduleName: "dxbh.evolution-mail"

  readonly property string pluginId: "dxbh.evolution-mail"
  readonly property var service: bar && bar.shell && typeof bar.shell.serviceFor === "function"
    ? bar.shell.serviceFor(root.pluginId) : null
  readonly property string mailState: service ? service.installState : "setup"
  readonly property int unreadTotal: service ? service.unreadTotal : 0
  readonly property string badge: mailState === "unread" ? Format.badgeText(unreadTotal) : ""
  readonly property bool showPill: badge !== "" && !vertical

  // Shape contract for shell.summon/hide/toggle (Bar.findPanelWidget).
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false
  function open() { if (panelLoader.item) panelLoader.item.openFromHotkey() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function toggle() { if (panelLoader.item) panelLoader.item.toggle() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }
  function refresh() { if (service) service.refresh() }

  function injectPanel() {
    var p = panelLoader.item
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

  implicitWidth: button.implicitWidth + (showPill ? pill.width + Style.space(2) : 0)
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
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

  BarIconButton {
    id: button
    objectName: "barButton"
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    bar: root.bar
    text: Format.glyphFor(root.mailState)
    slotSize: Style.bar.statusSlot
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
    visible: root.showPill
    anchors.left: button.right
    anchors.leftMargin: -Style.space(4)
    anchors.verticalCenter: parent.verticalCenter
    scale: button.pressScale
    height: Math.max(Style.space(14), pillText.implicitHeight + Style.space(2))
    width: Math.max(height, pillText.implicitWidth + Style.space(10))
    radius: height / 2
    color: Commons.Color.accent

    Text {
      id: pillText
      anchors.centerIn: parent
      text: root.badge
      textFormat: Text.PlainText
      color: Contrast.textOn(String(Commons.Color.accent))
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.bold: true
      font.features: { "tnum": 1 }
    }
  }
}
