// SPDX-License-Identifier: MIT
//
// S0 placeholder bar widget (entryPoints.barWidget): an envelope glyph with
// the unread count from the service. Slice S5 replaces this file with the
// real widget and Panel.qml.
import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "dxbh.evolution-mail"

  readonly property string pluginId: "dxbh.evolution-mail"
  readonly property var service: bar && bar.shell
    ? bar.shell.serviceFor(root.pluginId) : null
  readonly property int unreadTotal: service ? service.unreadTotal : 0

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // nf-md-email / nf-md-email_outline
    text: root.unreadTotal > 0 ? "󰇮" : "󰇰"
    slotSize: Style.bar.statusSlot
    tooltipText: root.unreadTotal > 0 ? root.unreadTotal + " unread" : "Mail"

    onPressed: function(b) {
      if (root.bar) root.bar.run("evolution-mail")
    }
  }
}
