import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../services"
import "../common"

// Created centralized CaptureStudio modal overlay replacing CaptureMenu drawer
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Capture.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: Capture.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-capture-studio"
    WlrLayershell.keyboardFocus: Capture.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None


    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(880, Math.max(580, width - 80)) : 880
    readonly property real panelHeight: height > 0 ? Math.min(540, Math.max(440, height - 96)) : 540
    readonly property color headerAccent: Capture.recording ? Theme.warn : Theme.accent

    Component.onCompleted: {
        if (Capture.studioOpen) {
            keyScope.forceActiveFocus();
        }
    }

    Connections {
        target: Capture
        function onStudioOpenChanged() {
            if (Capture.studioOpen) {
                keyScope.forceActiveFocus();
            }
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: Capture.studioOpen

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Capture.closeStudio();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                capView.refreshGallery();
                event.accepted = true;
            } else if (event.key === Qt.Key_S && Capture.recording) {
                capView.triggerCapture("stop");
                event.accepted = true;
            } else if (!Capture.recording && event.key === Qt.Key_1) {
                capView.triggerCapture("region");
                event.accepted = true;
            } else if (!Capture.recording && event.key === Qt.Key_2) {
                capView.triggerCapture("full");
                event.accepted = true;
            } else if (!Capture.recording && event.key === Qt.Key_3) {
                capView.triggerCapture("window");
                event.accepted = true;
            } else if (!Capture.recording && event.key === Qt.Key_4) {
                capView.triggerCapture("record-region");
                event.accepted = true;
            } else if (!Capture.recording && event.key === Qt.Key_5) {
                capView.triggerCapture("record-full");
                event.accepted = true;
            } else if (!Capture.recording && event.key === Qt.Key_6) {
                capView.triggerCapture("gif");
                event.accepted = true;
            }
        }

        // Mechanical CRT shutter container (Option A)
        StudioShutter {
            isOpen: Capture.studioOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: studioWindow.headerAccent
            onDismissRequested: Capture.closeStudio()
            onCloseFinished: Capture.finishClose()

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
                                    text: "CAP-01"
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
                                    text: "撮影 // CAPTURE STUDIO"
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
                                    text: Capture.recording
                                        ? ("REC LIVE // " + Capture.elapsedText)
                                        : "SCREENSHOTS · RECORDING · CLIPBOARD SYNC"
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
                                    text: Capture.recording ? "録画" : "撮影"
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
                                    onClicked: Capture.closeStudio()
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

                    // Main CaptureView kanban body
                    CaptureView {
                        id: capView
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
                                text: Capture.recording
                                    ? "[S] STOP REC   [R] REFRESH   [ESC] CLOSE"
                                    : "[1-3] SHOT   [4-6] REC/GIF   [R] REFRESH   [ESC] CLOSE"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "CAP-01 // WAYLAND"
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
