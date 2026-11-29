// SPDX-License-Identifier: MIT
// Test stub: Omarchy's Panel base (open state through a controller).
import QtQuick

Item {
  id: root
  property QtObject bar: null
  property string moduleName: ""
  property var settings: ({})
  property string ipcTarget: ""
  property bool manageIpc: true
  property bool popoutSwitchClosing: false
  property bool opened: false
  property QtObject controller: QtObject {
    function show() { root.opened = true }
    function hide() { root.opened = false }
  }
  function open() { controller.show() }
  function close() { controller.hide() }
  function toggle() { opened ? close() : open() }
  function closeForPopoutSwitch() { close() }
}
