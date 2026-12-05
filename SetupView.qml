// SPDX-License-Identifier: MIT
//
// First run (DESIGN C1): what setup does, what it costs, one primary action.
// While building (DESIGN C2): the current step and, when the build reports
// it, a determinate bar. Never a spinner on its own.
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
Column {
  id: root
  // The host declares its style groups as plain QtObjects, so their
  // members are invisible to qmllint; read them through var properties.
  readonly property var fontTokens: Commons.Style.font
  readonly property var spaceTokens: Commons.Style.spacing
  property var service: null

  readonly property bool building: service ? service.installState === "building" : false
  readonly property var progress: service ? service.buildProgress : ({ step: "", fraction: -1, done: 0, total: 0 })

  spacing: root.spaceTokens.xxl

  Text {
    objectName: "setupConsent"
    visible: !root.building
    width: parent.width
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
    color: Commons.Color.foreground
    font.family: root.fontTokens.family
    font.pixelSize: root.fontTokens.body
    lineHeight: 1.15
    text: "Setup builds GNOME Evolution 3.62.2 and its data server into your home folder. "
      + "It downloads about 25 MB of verified source, uses about 1.5 GB of disk and takes "
      + "10 to 20 minutes. Missing packages are installed with your password in a terminal. "
      + "Nothing is written to /usr. While active it takes over the Evolution launcher and "
      + "data-server services in your home folder; any file of yours there is set aside, "
      + "not overwritten. Removing the plugin removes the build and puts those files back."
  }

  Ui.Button {
    objectName: "setupButton"
    visible: !root.building
    text: "Set up Mail"
    iconText: "\u{F01EE}"
    bordered: true
    selected: true
    onClicked: if (root.service) root.service.setup([])
  }

  Text {
    objectName: "buildStep"
    visible: root.building
    width: parent.width
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
    color: Commons.Color.foreground
    font.family: root.fontTokens.family
    font.pixelSize: root.fontTokens.body
    text: root.progress.step !== "" ? root.progress.step : "Starting setup in a terminal…"
  }

  // Determinate only: shown when ninja reports [done/total].
  Rectangle {
    objectName: "buildBar"
    visible: root.building && root.progress.fraction >= 0
    width: parent.width
    height: Commons.Style.space(4)
    radius: height / 2
    color: Commons.Style.normalFill

    Rectangle {
      width: parent.width * Math.max(0, root.progress.fraction)
      height: parent.height
      radius: parent.radius
      color: Commons.Color.accent
      Behavior on width {
        NumberAnimation { duration: Commons.Style.duration(120) }
      }
    }
  }

  Text {
    visible: root.building
    width: parent.width
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
    color: Commons.Color.muted
    font.family: root.fontTokens.family
    font.pixelSize: root.fontTokens.bodySmall
    text: (root.progress.total > 0 ? root.progress.done + " of " + root.progress.total + " build steps. " : "")
      + "You can close this panel; the terminal keeps going."
  }
}
