// SPDX-License-Identifier: MIT
//
// S0 placeholder for the headless service (entryPoints.service).
// Slice S5 replaces this file; see docs/CONTRACT.md for the interface it
// must keep: state.json watcher, gsettings mirror, IpcHandler target
// "dxbh-evolution-mail".
import QtQuick

Item {
  id: root
  visible: false
  width: 0
  height: 0

  // Injected by the shell.
  property var shell: null
  property var manifest: null

  readonly property string pluginId: "dxbh.evolution-mail"

  // Install state shown by the bar: setup | building | idle | unread | stopped | error.
  property string installState: "setup"
  property bool running: false
  property int unreadTotal: 0
  property var accounts: []
  property var recent: []

  function refresh() {}
}
