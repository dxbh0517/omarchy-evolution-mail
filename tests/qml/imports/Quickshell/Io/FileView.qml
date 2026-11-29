// SPDX-License-Identifier: MIT
// Test stub: `content` stands in for the file; null means missing.
import QtQuick

QtObject {
  property string path: ""
  property var content: null
  property bool printErrors: true
  property bool watchChanges: false
  signal loaded()
  signal loadFailed(var error)
  signal fileChanged()
  function text() { return content === null ? "" : String(content) }
  function reload() { if (content === null) loadFailed(2); else loaded() }
}
