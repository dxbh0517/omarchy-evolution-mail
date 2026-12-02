// SPDX-License-Identifier: MIT
//
// Panel settings: theme, accent, fonts, sound and bar preview. Every control
// writes through Service.setPref → `evolution-mail-ctl prefs set`; the
// Service's gsettings monitor brings changes made in Evolution back here.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "Contrast.js" as Contrast
import "StateModel.js" as StateModel

Column {
  id: root
  // The host declares its style groups as plain QtObjects, so their
  // members are invisible to qmllint; read them through var properties.
  readonly property var fontTokens: Commons.Style.font
  readonly property var spaceTokens: Commons.Style.spacing
  property var service: null

  readonly property var prefs: service ? service.prefs : ({})
  function pref(key, fallback) {
    var v = prefs ? prefs[key] : undefined
    return v === undefined || v === null ? fallback : v
  }
  function set(key, value) { return service ? service.setPref(key, value) : false }

  readonly property bool customAccent: pref("accent-source", "omarchy") === "custom"
  readonly property string accentHex: customAccent
    ? Contrast.normalizeHex(pref("accent-custom", ""))
    : Contrast.normalizeHex(String(Commons.Color.accent))

  spacing: root.spaceTokens.xxl

  component SectionLabel: Ui.PanelSectionHeader {
    width: parent ? parent.width : 0
  }

  component SwitchRow: Item {
    id: sw
    property string label: ""
    property string key: ""
    property bool fallback: false
    width: parent ? parent.width : 0
    height: Math.max(swLabel.implicitHeight, toggle.implicitHeight)

    Text {
      id: swLabel
      anchors.left: parent.left
      anchors.right: toggle.left
      anchors.verticalCenter: parent.verticalCenter
      text: sw.label
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: Commons.Color.foreground
      font.family: root.fontTokens.family
      font.pixelSize: root.fontTokens.body
    }
    Ui.ToggleSwitch {
      id: toggle
      objectName: "toggle_" + sw.key
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: root.pref(sw.key, sw.fallback) === true
      onToggled: root.set(sw.key, !checked)
    }
  }

  // ---- Theme
  SectionLabel { text: "Theme" }
  ThemePicker {
    objectName: "themePicker"
    width: parent.width
    current: root.pref("theme", "auto")
    systemDark: StateModel.isDarkScheme(root.pref("omarchy-color-scheme", root.service ? root.service.systemColorScheme : ""))
    onPicked: function(theme) { root.set("theme", theme) }
  }

  // ---- Accent
  SectionLabel { text: "Accent" }
  Row {
    spacing: root.spaceTokens.lg
    Ui.Button {
      objectName: "accentOmarchy"
      text: "Omarchy"
      bordered: true
      selected: !root.customAccent
      onClicked: root.set("accent-source", "omarchy")
    }
    Ui.Button {
      objectName: "accentCustom"
      text: "Custom"
      bordered: true
      selected: root.customAccent
      onClicked: root.set("accent-source", "custom")
    }
    Rectangle {
      objectName: "accentSwatch"
      anchors.verticalCenter: parent.verticalCenter
      width: root.spaceTokens.controlHeight
      height: width
      radius: Commons.Style.cornerRadius
      color: root.accentHex !== "" ? root.accentHex : "transparent"
      border.width: 1
      border.color: Commons.Style.normalBorderColor
      Text {
        anchors.centerIn: parent
        text: "Aa"
        textFormat: Text.PlainText
        color: Contrast.textOn(root.accentHex)
        font.family: root.fontTokens.family
        font.pixelSize: root.fontTokens.caption
      }
    }
  }
  Ui.TextField {
    id: accentField
    objectName: "accentField"
    visible: root.customAccent
    width: parent.width
    placeholderText: "#0068d6"
    text: root.pref("accent-custom", "")
    onAccepted: if (Contrast.isValidHex(text)) root.set("accent-custom", Contrast.normalizeHex(text))
    onEditingFinished: if (Contrast.isValidHex(text)) root.set("accent-custom", Contrast.normalizeHex(text))
  }
  Text {
    visible: root.customAccent && accentField.text !== "" && !Contrast.isValidHex(accentField.text)
    width: parent.width
    text: "Use a hex colour like #0068d6."
    textFormat: Text.PlainText
    color: Commons.Color.urgent
    font.family: root.fontTokens.family
    font.pixelSize: root.fontTokens.bodySmall
  }

  // ---- Fonts
  SectionLabel { text: "Fonts" }
  Ui.TextField {
    objectName: "uiFontField"
    width: parent.width
    placeholderText: "Interface: system sans"
    text: root.pref("ui-font", "")
    onEditingFinished: if (text !== root.pref("ui-font", "")) root.set("ui-font", text.trim())
  }
  Ui.TextField {
    objectName: "monoFontField"
    width: parent.width
    placeholderText: "Monospace: " + root.pref("omarchy-mono-font", root.fontTokens.family)
    text: root.pref("mono-font", "")
    onEditingFinished: if (text !== root.pref("mono-font", "")) root.set("mono-font", text.trim())
  }

  // ---- Notifications and bar
  SectionLabel { text: "Notifications" }
  SwitchRow { label: "Play a sound for new mail"; key: "notify-sound"; fallback: true }
  SwitchRow { label: "Show senders and subjects here"; key: "bar-show-preview"; fallback: true }
  SwitchRow { label: "Keep checking mail when closed"; key: "keep-running"; fallback: true }
}
