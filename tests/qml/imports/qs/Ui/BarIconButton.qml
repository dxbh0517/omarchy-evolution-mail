// SPDX-License-Identifier: MIT
// Test stub: Omarchy's BarIconButton (WidgetButton) surface.
import QtQuick

Item {
  property var bar: null
  property string text: ""
  property bool active: false
  property bool dimmed: false
  property real slotSize: 30
  property string tooltipText: ""
  property real pressScale: 1
  signal pressed(int button)
  implicitWidth: slotSize
  implicitHeight: 24
}
