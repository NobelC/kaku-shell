import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../services"
import "../common"

// Simplified NetworkStudio into a single-window modal hosting only RadarTab
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Network.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: Network.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-network-studio"
    WlrLayershell.keyboardFocus: Network.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None


    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    // Sized directly to fit RadarTab kanban mosaic without wasted space
    readonly property real panelWidth: width > 0 ? Math.min(880, Math.max(580, width - 80)) : 880
    readonly property real panelHeight: height > 0 ? Math.min(540, Math.max(440, height - 96)) : 540

    readonly property bool isConnected: Network.connectionType === "ethernet"
        || (Network.wifiEnabled && Network.connectionType === "wifi")

    Component.onCompleted: {
        if (Network.studioOpen) {
            keyScope.forceActiveFocus();
        }
    }

    Connections {
        target: Network
        function onStudioOpenChanged() {
            if (Network.studioOpen) {
                keyScope.forceActiveFocus();
            }
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: Network.studioOpen

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Network.closeStudio();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                radarView.refreshAll(true);
                event.accepted = true;
            }
        }

        // Mechanical CRT shutter container (Option A)
        StudioShutter {
            isOpen: Network.studioOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: Theme.accent
            onDismissRequested: Network.closeStudio()
            onCloseFinished: Network.finishClose()

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                    // Flush top header banner
                    Rectangle {
                        id: surfBg_1
                        Layout.fillWidth: true
                        implicitHeight: 44
                        color: Theme.accent

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            Rectangle {
                                implicitWidth: codeLbl.implicitWidth + 12
                                implicitHeight: 22
                                radius: Theme.radius
                                color: Theme.bg

                                Text {
                                    id: codeLbl
                                    anchors.centerIn: parent
                                    text: "NET-01"
                                    color: Theme.accent
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: Theme.codeTagSize
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingNormal
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    text: "通信 // NETWORK RADAR"
                                    color: Theme.contrastOn(surfBg_1.color)
                                    font.family: Theme.cjkFont
                                    font.pixelSize: 13
                                    font.bold: true
                                    font.capitalization: Font.AllUppercase
                                    font.letterSpacing: Theme.trackingWide
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: (studioWindow.isConnected ? "LINK ONLINE // " : "LINK OFFLINE // ")
                                        + "TRUST: " + String(NetTrust.profile || "MED").toUpperCase()
                                    color: Theme.contrastOn(surfBg_1.color)
                                    opacity: 0.85
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingTight
                                    elide: Text.ElideRight
                                }
                            }

                            // Compact NetTrust profile switcher replacing WifiMenu trust selector
                            Rectangle {
                                visible: studioWindow.isConnected
                                implicitWidth: trustRow.implicitWidth + 6
                                implicitHeight: 24
                                radius: Theme.radius
                                color: Theme.bg
                                border.width: 1
                                border.color: Theme.bg

                                Row {
                                    id: trustRow
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Repeater {
                                        model: [
                                            { id: "high", label: "HIGH" },
                                            { id: "med",  label: "MED"  },
                                            { id: "low",  label: "LOW"  }
                                        ]

                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool sel: NetTrust.profile === modelData.id
                                            readonly property color pillColor: modelData.id === "low"
                                                ? Theme.warn
                                                : (modelData.id === "med" ? Theme.accentWarn2 : Theme.accent)

                                            implicitWidth: tLbl.implicitWidth + 10
                                            implicitHeight: 18
                                            radius: Theme.radius
                                            color: sel ? pillColor : (tHover.containsMouse ? Theme.cardAlt : "transparent")

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            Text {
                                                id: tLbl
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                color: sel
                                                    ? Theme.contrastOn(pillColor)
                                                    : (tHover.containsMouse ? Theme.contrastOn(Theme.cardAlt) : Theme.sub)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true

                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                            }

                                            MouseArea {
                                                id: tHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NetTrust.setProfile(modelData.id)
                                            }
                                        }
                                    }
                                }
                            }

                            // Status kanji tag
                            Rectangle {
                                implicitWidth: statusKanji.implicitWidth + 12
                                implicitHeight: 24
                                radius: Theme.radius
                                color: Theme.bg
                                border.width: 1
                                border.color: Theme.bg

                                Text {
                                    id: statusKanji
                                    anchors.centerIn: parent
                                    text: studioWindow.isConnected ? "接続" : "遮断"
                                    color: studioWindow.isConnected ? Theme.accent : Theme.warn
                                    font.family: Theme.cjkFont
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            // Close button
                            Rectangle {
                                width: 26
                                height: 26
                                radius: Theme.radius
                                color: closeHover.containsMouse ? Theme.text : Theme.bg
                                border.width: 1
                                border.color: Theme.bg

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: closeHover.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                MouseArea {
                                    id: closeHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Network.closeStudio()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_1
                                    x: closeHover.pressed ? 2 : (closeHover.containsMouse ? -1 : 0)
                                    y: closeHover.pressed ? 2 : (closeHover.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_1.x
                                    y: 2 - tactileTx_1.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: closeHover.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.text
                        }
                    }

                    // Direct single-view RadarTab body
                    RadarTab {
                        id: radarView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }

                    // Compact keybind footer
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 26
                        color: Theme.bg

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: Theme.borderWidth
                            color: Theme.border
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14

                            Text {
                                text: "[R] RESCAN   [ESC] CLOSE"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "NET-01 // RADAR"
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingNormal
                            }
                        }
                    }
            }
        }
    }
}
