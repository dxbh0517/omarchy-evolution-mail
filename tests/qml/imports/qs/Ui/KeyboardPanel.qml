// SPDX-License-Identifier: MIT
// Test stub: KeyboardPanel loads its content Component while open.
import QtQuick

Item {
  id: root
  property Item anchorItem: null
  property QtObject bar: null
  property var owner: null
  property bool open: false
  property bool centerOnBar: false
  property Item focusTarget: null
  property int contentWidth: 360
  property int contentHeight: 200
  property Component content: null
  readonly property Item loadedContent: loader.item
  readonly property real loadedContentHeight: loader.item ? loader.item.implicitHeight : 0
  function fittedContentWidth(w) { return w }
  function fittedContentHeight(h) { return h }
  width: contentWidth
  height: contentHeight
  Loader {
    id: loader
    width: root.contentWidth
    height: root.contentHeight
    active: root.open
    sourceComponent: root.content
  }
}
