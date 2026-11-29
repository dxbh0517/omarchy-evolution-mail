// SPDX-License-Identifier: MIT
// Test stub: Omarchy's BarWidget base.
import QtQuick

Item {
  property QtObject bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property bool vertical: bar ? bar.vertical === true : false
}
