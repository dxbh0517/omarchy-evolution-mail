// SPDX-License-Identifier: MIT
//
// Theme chips: Auto plus the four S4 palettes. Each chip previews its own
// palette (window background, text, accent) — the only hard-coded colours in
// the plugin, and they are data copied from data/themes (Format.THEME_PREVIEWS).
pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Format.js" as Format

Flow {
  id: root
  property string current: "auto"
  property bool systemDark: true
  signal picked(string theme)

  readonly property var names: ["auto", "daylight", "nightfall", "harbor", "ink-bone", "signal"]

  spacing: Style.spacing.lg

  Repeater {
    model: root.names

    delegate: Item {
      id: chip
      required property string modelData
      readonly property bool isAuto: modelData === "auto"
      readonly property var preview: isAuto
        ? Format.THEME_PREVIEWS[root.systemDark ? "nightfall" : "daylight"]
        : Format.THEME_PREVIEWS[modelData]
      readonly property bool selected: root.current === modelData
      objectName: "themeChip_" + modelData
      width: Style.space(58)
      height: swatch.height + label.implicitHeight + Style.spacing.sm

      Rectangle {
        id: swatch
        width: parent.width
        height: Style.space(38)
        radius: Style.cornerRadius
        color: chip.preview.bg
        border.width: chip.selected ? Math.max(2, Style.space(2)) : 1
        border.color: chip.selected ? Commons.Color.accent : Style.normalBorderColor
        scale: mouse.pressed ? 0.96 : 1

        // Auto: half light, half dark.
        Rectangle {
          visible: chip.isAuto
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.margins: parent.border.width
          width: (parent.width - parent.border.width * 2) / 2
          color: Format.THEME_PREVIEWS[root.systemDark ? "daylight" : "nightfall"].bg
        }
        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.md
          anchors.verticalCenter: parent.verticalCenter
          text: "Aa"
          textFormat: Text.PlainText
          color: chip.preview.fg
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
        Rectangle {
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.md
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(9)
          height: width
          radius: width / 2
          color: chip.preview.accent
        }
      }

      Text {
        id: label
        anchors.top: swatch.bottom
        anchors.topMargin: Style.spacing.sm
        anchors.horizontalCenter: parent.horizontalCenter
        text: chip.isAuto ? "Auto" : chip.preview.label
        textFormat: Text.PlainText
        color: chip.selected ? Commons.Color.foreground : Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: chip.selected
      }

      MouseArea {
        id: mouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.picked(chip.modelData)
      }
    }
  }
}
