// SPDX-License-Identifier: MIT
//
// Popup under the bar entry. One header, then one body by state:
//   setup / building → SetupView (consent, then progress)
//   error            → one-line cause + one recovery action
//   idle / unread / stopped → recent unread + Compose / Check Mail / Open Mail
// The gear swaps the body for SettingsView. Colours come from Commons.Color
// and Style fills; KeyboardPanel supplies the Omarchy popup material.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "Format.js" as Format

Ui.Panel {
  id: root
  // The host declares its style groups as plain QtObjects, so their
  // members are invisible to qmllint; read them through var properties.
  readonly property var fontTokens: Commons.Style.font
  readonly property var spaceTokens: Commons.Style.spacing
  moduleName: "io.github.dxbh0517.evolution-mail"
  ipcTarget: "io.github.dxbh0517.evolution-mail"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property var service: null
  readonly property var barIdentity: hostWidget || root
  // The bar facade, untyped: its scoped callbacks are not on QtObject.
  readonly property var barApi: root.bar

  property bool showSettings: false
  // Ticks the relative times while the panel is open.
  property double now: Date.now()

  readonly property string mailState: service ? service.installState : "setup"
  readonly property int unreadTotal: service ? service.unreadTotal : 0
  readonly property var recent: service ? service.recent : []
  readonly property bool installed: service ? service.installed === true : false
  readonly property string view: showSettings && installed ? "settings"
    : (mailState === "setup" || mailState === "building") ? "setup"
    : mailState === "error" ? "error" : "mail"

  readonly property color fg: Commons.Color.foreground
  readonly property color muted: Commons.Color.muted

  function open() { showSettings = false; now = Date.now(); controller.show() }
  function openFromHotkey() { open() }
  function close() { controller.hide() }
  function toggle() { opened ? close() : open() }
  function switchPanel(direction) {
    if (barApi && typeof barApi.switchPanelFrom === "function") return barApi.switchPanelFrom(barIdentity, direction)
    return false
  }

  // Panel actions close the popup first so the app window lands in front.
  function act(fn) {
    if (!service) return false
    var ok = fn()
    if (ok) close()
    return ok
  }
  function openRecent(item) { return act(function() { return service.openMessage(item.folderUri, item.uid) }) }

  Timer {
    interval: 30000
    repeat: true
    running: root.opened
    onTriggered: root.now = Date.now()
  }

  Ui.KeyboardPanel {
    id: popup
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: popup.loadedContent
    contentWidth: popup.fittedContentWidth(Commons.Style.space(360))
    contentHeight: popup.fittedContentHeight(popup.loadedContentHeight)

    content: Ui.PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      implicitHeight: body.implicitHeight
      onCloseRequested: root.showSettings ? (root.showSettings = false) : root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: body
        objectName: "panelBody"
        width: parent.width
        spacing: root.spaceTokens.panelGap

        // ---- Header
        Item {
          width: parent.width
          height: Math.max(headerText.implicitHeight, gear.height)

          Text {
            id: headerGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: Format.glyphFor(root.mailState)
            textFormat: Text.PlainText
            color: root.mailState === "error" ? Commons.Color.urgent : (root.mailState === "unread" ? Commons.Color.accent : root.fg)
            font.family: root.fontTokens.family
            font.pixelSize: root.fontTokens.display
          }

          Column {
            id: headerText
            anchors.left: headerGlyph.right
            anchors.leftMargin: root.spaceTokens.xxl
            anchors.right: gear.left
            anchors.rightMargin: root.spaceTokens.lg
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.spaceTokens.xxs

            Text {
              objectName: "panelTitle"
              width: parent.width
              text: root.view === "settings" ? "Mail settings" : Format.stateTitle(root.mailState, root.unreadTotal)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.fg
              font.family: root.fontTokens.family
              font.pixelSize: root.fontTokens.heading
              font.bold: true
            }
            Text {
              width: parent.width
              visible: text !== ""
              text: root.view === "settings" ? ("Theme: " + (root.service ? root.service.activeTheme : ""))
                : root.mailState === "building" ? (root.service ? root.service.buildProgress.step : "")
                : Format.accountsSummary(root.service ? root.service.accounts : [])
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.muted
              font.family: root.fontTokens.family
              font.pixelSize: root.fontTokens.bodySmall
            }
          }

          Ui.PanelActionButton {
            id: gear
            objectName: "settingsButton"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.installed
            iconText: root.showSettings ? "\u{F0156}" : "\u{F0493}"  // nf-md-close / nf-md-cog
            tooltipText: root.showSettings ? "Back" : "Settings"
            onClicked: root.showSettings = !root.showSettings
          }
        }

        // ---- Setup / building
        SetupView {
          objectName: "setupView"
          visible: root.view === "setup"
          width: parent.width
          service: root.service
        }

        // ---- Error (DESIGN C5)
        Column {
          objectName: "errorView"
          visible: root.view === "error"
          width: parent.width
          spacing: root.spaceTokens.xxl

          Text {
            objectName: "errorMessage"
            width: parent.width
            text: root.service && root.service.error ? root.service.error.message : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.fg
            font.family: root.fontTokens.family
            font.pixelSize: root.fontTokens.body
          }
          Ui.Button {
            objectName: "recoverButton"
            text: root.service && root.service.error ? root.service.error.actionLabel : ""
            bordered: true
            onClicked: root.act(function() { return root.service.recover() })
          }
        }

        // ---- Mail
        Column {
          objectName: "mailView"
          visible: root.view === "mail"
          width: parent.width
          spacing: root.spaceTokens.lg

          Text {
            objectName: "emptyText"
            visible: root.recent.length === 0
            width: parent.width
            text: root.mailState === "stopped" ? "Evolution Mail is closed. Open it to sync."
              : root.mailState === "unread" ? "Previews are off. Open Mail to read."
              : "You're all caught up."
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.muted
            font.family: root.fontTokens.family
            font.pixelSize: root.fontTokens.body
          }

          Repeater {
            objectName: "recentList"
            model: root.recent

            delegate: Rectangle {
              id: row
              required property var modelData
              required property int index
              objectName: "recentRow" + index
              width: parent ? parent.width : 0
              height: rowColumn.implicitHeight + root.spaceTokens.lg * 2
              radius: Commons.Style.cornerRadius
              color: rowMouse.pressed ? Commons.Style.pressedFill : rowMouse.containsMouse ? Commons.Style.hoverFill : "transparent"

              // Unread dot, accent.
              Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: root.spaceTokens.md
                anchors.top: parent.top
                anchors.topMargin: root.spaceTokens.lg + Commons.Style.space(5)
                width: Commons.Style.space(7)
                height: width
                radius: width / 2
                color: Commons.Color.accent
              }

              Column {
                id: rowColumn
                anchors.left: parent.left
                anchors.leftMargin: root.spaceTokens.md + Commons.Style.space(7) + root.spaceTokens.lg
                anchors.right: parent.right
                anchors.rightMargin: root.spaceTokens.md
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.spaceTokens.xxs

                Item {
                  width: parent.width
                  height: sender.implicitHeight
                  Text {
                    id: sender
                    anchors.left: parent.left
                    anchors.right: when.left
                    anchors.rightMargin: root.spaceTokens.lg
                    text: Format.senderName(row.modelData.from)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.fg
                    font.family: root.fontTokens.family
                    font.pixelSize: root.fontTokens.body
                    font.bold: true
                  }
                  Text {
                    id: when
                    anchors.right: parent.right
                    text: Format.relativeTime(row.modelData.date, root.now)
                    textFormat: Text.PlainText
                    color: root.muted
                    font.family: root.fontTokens.family
                    font.pixelSize: root.fontTokens.caption
                  }
                }
                Text {
                  width: parent.width
                  text: Format.subjectOrPlaceholder(row.modelData.subject)
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: root.muted
                  font.family: root.fontTokens.family
                  font.pixelSize: root.fontTokens.bodySmall
                }
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openRecent(row.modelData)
              }
            }
          }

          Row {
            visible: root.service ? root.service.rebuildAvailable === true : false
            spacing: root.spaceTokens.lg
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: "A new build is ready."
              textFormat: Text.PlainText
              color: root.muted
              font.family: root.fontTokens.family
              font.pixelSize: root.fontTokens.bodySmall
            }
            Ui.Button {
              text: "Rebuild"
              bordered: true
              onClicked: root.act(function() { return root.service.setup([]) })
            }
          }
        }

        // ---- Actions
        Row {
          objectName: "actionsRow"
          visible: root.view === "mail"
          spacing: root.spaceTokens.lg

          Ui.Button {
            objectName: "composeButton"
            text: "Compose"
            iconText: "\u{F03EB}"  // nf-md-pencil
            bordered: true
            onClicked: root.act(function() { return root.service.compose() })
          }
          Ui.Button {
            objectName: "checkMailButton"
            text: "Check Mail"
            iconText: "\u{F0450}"  // nf-md-refresh
            bordered: true
            enabled: root.mailState !== "stopped"
            onClicked: root.act(function() { return root.service.checkMail() })
          }
          Ui.Button {
            objectName: "openMailButton"
            text: "Open Mail"
            iconText: "\u{F01F0}"
            bordered: true
            onClicked: root.act(function() { return root.service.openMail() })
          }
        }

        SettingsView {
          objectName: "settingsView"
          visible: root.view === "settings"
          width: parent.width
          service: root.service
        }
      }
    }
  }
}
