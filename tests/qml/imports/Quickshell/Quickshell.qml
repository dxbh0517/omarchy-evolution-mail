// SPDX-License-Identifier: MIT
// Test stub: env() reads a table tests can fill; execDetached() records.
pragma Singleton
import QtQuick

QtObject {
  property var envTable: ({ HOME: "/home/test", XDG_RUNTIME_DIR: "/run/user/1000" })
  property var launched: []
  function env(name) { return envTable[name] !== undefined ? envTable[name] : "" }
  function execDetached(command) { launched = launched.concat([command]) }
  function reset() { launched = [] }
}
