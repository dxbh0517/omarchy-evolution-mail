// SPDX-License-Identifier: MIT
// Test stub: the slice of Omarchy's Commons.Style the plugin reads.
pragma Singleton
import QtQuick

QtObject {
  property string fontFamily: "JetBrainsMono Nerd Font"
  property int cornerRadius: 6
  property bool reduceMotion: true
  function space(v) { return Math.round(Number(v)) }
  function spaceReal(v) { return Number(v) }
  function duration(ms) { return reduceMotion ? 0 : ms }
  function tint(c, a) { var q = Qt.color(c); return Qt.rgba(q.r, q.g, q.b, a) }
  readonly property color normalFill: tint("#eeeeee", 0.04)
  readonly property color hoverFill: tint("#eeeeee", 0.08)
  readonly property color pressedFill: tint("#eeeeee", 0.22)
  readonly property color normalBorderColor: tint("#eeeeee", 0.4)
  readonly property QtObject font: QtObject {
    readonly property string family: "JetBrainsMono Nerd Font"
    readonly property int caption: 10
    readonly property int bodySmall: 11
    readonly property int body: 12
    readonly property int heading: 16
    readonly property int display: 24
    readonly property int icon: 16
  }
  readonly property QtObject spacing: QtObject {
    readonly property int xxs: 2
    readonly property int sm: 4
    readonly property int md: 6
    readonly property int lg: 8
    readonly property int xxl: 12
    readonly property int controlHeight: 28
    readonly property int panelGap: 14
  }
  readonly property QtObject bar: QtObject {
    readonly property int statusSlot: 30
  }
}
