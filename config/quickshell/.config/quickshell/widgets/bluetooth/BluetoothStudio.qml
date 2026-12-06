import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../services"
import "../common"

// Created centralized BluetoothStudio modal overlay replacing BluetoothMenu drawer
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Bluetooth.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: Bluetooth.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bluetooth-studio"
    WlrLayershell.keyboardFocus: Bluetooth.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None


    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(880, Math.max(580, width - 80)) : 880
    readonly property real panelHeight: height > 0 ? Math.min(540, Math.max(440, height - 96)) : 540

    readonly property color headerAccent: {
        if (!Bluetooth.powered) return Theme.muted;
        if (Bluetooth.hasBattery && Bluetooth.batteryPercent <= 20) return Theme.warn;
        return Bluetooth.connected ? Theme.highlight : Theme.accent;
    }

    Component.onCompleted: {
        if (Bluetooth.studioOpen) {
            keyScope.forceActiveFocus();
        }
    }

    Connections {
        target: Bluetooth
        function onStudioOpenChanged() {
            if (Bluetooth.studioOpen) {
                keyScope.forceActiveFocus();
            }
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: Bluetooth.studioOpen

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Bluetooth.closeStudio();
                event.accepted = true;
            } else if (event.key === Qt.Key_S) {
                btView.toggleScan();
                event.accepted = true;
            } else if (event.key === Qt.Key_P) {
                Bluetooth.togglePower();
                event.accepted = true;
            }
        }

        // Mechanical CRT shutter container (Option A)
        StudioShutter {
            isOpen: Bluetooth.studioOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: studioWindow.headerAccent
            onDismissRequested: Bluetooth.closeStudio()
            onCloseFinished: Bluetooth.finishClose()

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                    // Flush top header banner
                    Rectangle {
                        id: surfBg_1
                        Layout.fillWidth: true
                        implicitHeight: 44
                        color: studioWindow.headerAccent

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
                                    text: "BTH-01"
                                    color: studioWindow.headerAccent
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
                                    text: "接続 // BLUETOOTH CONSOLE"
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
                                    text: !Bluetooth.powered
                                        ? "ADAPTER OFF // BLUEZ IDLE"
                                        : (Bluetooth.connected
                                            ? ("LINKED: " + Bluetooth.deviceName.toUpperCase() + (Bluetooth.hasBattery ? (" // " + Bluetooth.batteryPercent + "%") : ""))
                                            : "ADAPTER ONLINE // NO ACTIVE LINKS")
                                    color: Theme.contrastOn(surfBg_1.color)
                                    opacity: 0.85
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingTight
                                    elide: Text.ElideRight
                                }
                            }

                            // Status kanji tag
                            Rectangle {
                                implicitWidth: statusKanji.implicitWidth + 12
                                implicitHeight: 22
                                radius: Theme.radius
                                color: Theme.bg
                                border.width: 1
                                border.color: Theme.bg

                                Text {
                                    id: statusKanji
                                    anchors.centerIn: parent
                                    text: !Bluetooth.powered ? "停止" : (Bluetooth.connected ? "接続" : "待機")
                                    color: studioWindow.headerAccent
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
                                    onClicked: Bluetooth.closeStudio()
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

                    // Main BluetoothView kanban body
                    BluetoothView {
                        id: btView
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
                                text: "[S] SCAN   [P] POWER   [ESC] CLOSE"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "BTH-01 // BLUEZ"
                                color: studioWindow.headerAccent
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
