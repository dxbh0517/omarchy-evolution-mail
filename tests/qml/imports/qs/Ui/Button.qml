// SPDX-License-Identifier: MIT
import QtQuick

Item {
  property string text: ""
  property string iconText: ""
  property string tooltipText: ""
  property bool bordered: false
  property bool selected: false
  signal clicked()
  implicitWidth: 80
  implicitHeight: 28
  width: implicitWidth
  height: implicitHeight
}
