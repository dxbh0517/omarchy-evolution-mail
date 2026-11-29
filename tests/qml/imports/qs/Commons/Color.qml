// SPDX-License-Identifier: MIT
// Test stub: the slice of Omarchy's Commons.Color the plugin reads.
pragma Singleton
import QtQuick

QtObject {
  property color foreground: "#eeeeee"
  property color background: "#111111"
  property color accent: "#66ccaa"
  property color urgent: "#ee6666"
  property color muted: "#888888"
  readonly property QtObject popups: QtObject {
    property color background: "#111111"
    property color border: "#66ccaa"
  }
}
