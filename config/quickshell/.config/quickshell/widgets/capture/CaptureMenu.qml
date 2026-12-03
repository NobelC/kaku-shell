import QtQuick
import QtQuick.Layouts
import "../../services"
import "../"

BarDrawer {
    id: drawer
    menuName: "capture"
    panelWidth: 330
    anchorToIcon: true
    contentHeight: root.implicitHeight    
    flushHeader: true

    component ActionTile: Rectangle {
        id: tile
        required property string glyph
        required property string title
        required property string sub
        property bool danger: false
        signal triggered()

        Layout.fillWidth: true
        height: 44
        radius: Theme.radius
        color: tileMouse.containsMouse ? (tile.danger ? Theme.warn : Theme.accent) : Theme.card
        border.width: Theme.borderWidth
        border.color: tileMouse.containsMouse ? (tile.danger ? Theme.warn : Theme.accent) : Theme.border

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            Text {
                text: tile.glyph
                color: "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: 15
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: tile.title
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: Theme.trackingTight
                }

                Text {
                    text: tile.sub
                    color: "#ffffff"
                    opacity: tileMouse.containsMouse ? 0.85 : 1.0
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.letterSpacing: Theme.trackingTight
                }
            }

            Text {
                text: "→"
                color: "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.bold: true
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.triggered()
        }
    }

    ColumnLayout {
        id: root
        width: parent.width
        spacing: 10
        // Header banner
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 42
            color: Capture.recording ? Theme.warn : Theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Rectangle {
                    implicitWidth: capCodeLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: Theme.radius
                    color: Theme.bg

                    Text {
                        id: capCodeLbl
                        anchors.centerIn: parent
                        text: "CAP-01"
                        color: "#ffffff"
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
                        text: "撮影 // SCREEN CAPTURE"
                        color: "#ffffff"
                        font.family: Theme.cjkFont
                        font.pixelSize: 12
                        font.bold: true
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: Theme.trackingWide
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Capture.recording
                            ? ("REC ACTIVE // " + Capture.elapsedText)
                            : "AUTO-SAVE  ·  CLIPBOARD SYNC"
                        color: "#ffffff"
                        opacity: 0.88
                        font.family: Theme.codeTagFont
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: Theme.trackingTight
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    implicitWidth: capStateTxt.implicitWidth + 12
                    implicitHeight: 22
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: 1
                    border.color: Theme.contrastOn(Theme.accent)

                    Text {
                        id: capStateTxt
                        anchors.centerIn: parent
                        text: Capture.recording ? "REC" : "READY"
                        color: "#ffffff"
                        font.family: Theme.codeTagFont
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: Theme.trackingNormal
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

        // Padded body
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            spacing: 10


        // Screenshots
        Text {
            text: "SYS-01 // 静止 // SCREENSHOTS"
            color: "#ffffff"
            font.family: Theme.industrialFont
            font.weight: Font.Black
            font.capitalization: Font.AllUppercase
            font.pixelSize: 9
            font.letterSpacing: Theme.trackingNormal
        }

        ActionTile {
            glyph: "󰩭"
            title: "CAPTURE REGION"
            sub: "SELECT AREA  ·  PNG + CLIPBOARD"
            onTriggered: Capture.captureRegion()
        }

        ActionTile {
            glyph: "󰹑"
            title: "CAPTURE SCREEN"
            sub: "FOCUSED OUTPUT  ·  PNG + CLIPBOARD"
            onTriggered: Capture.captureFull()
        }

        ActionTile {
            glyph: "󰖯"
            title: "CAPTURE WINDOW"
            sub: "ACTIVE WINDOW  ·  PNG + CLIPBOARD"
            onTriggered: Capture.captureWindow()
        }

        // Screen recording
        Text {
            text: "SYS-01 // 動画 // RECORDING"
            color: "#ffffff"
            font.family: Theme.industrialFont
            font.weight: Font.Black
            font.capitalization: Font.AllUppercase
            font.pixelSize: 9
            font.letterSpacing: Theme.trackingNormal
        }

        ActionTile {
            visible: !Capture.recording
            glyph: "󰕧"
            title: "RECORD REGION"
            sub: "SELECT AREA  ·  MP4 H.264"
            onTriggered: Capture.toggleRecordRegion()
        }

        ActionTile {
            visible: !Capture.recording
            glyph: "󰻂"
            title: "RECORD SCREEN"
            sub: "FOCUSED OUTPUT  ·  MP4 H.264"
            onTriggered: Capture.toggleRecordFull()
        }

        ActionTile {
            visible: !Capture.recording
            glyph: "󰵸"
            title: "RECORD GIF (8S)"
            sub: "SELECT AREA  ·  PALETTE GIF + CLIPBOARD"
            onTriggered: Capture.toggleRecordGif()
        }

        ActionTile {
            visible: Capture.recording
            danger: true
            glyph: "󰓛"
            title: "STOP RECORDING (" + Capture.elapsedText + ")"
            sub: "FINALIZE & COPY PATH"
            onTriggered: Capture.stopRecording()
        }

        // Folder shortcuts footer
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: Theme.radius
                color: shotFolderMouse.containsMouse ? Theme.cardAlt : Theme.card
                border.width: 1
                border.color: shotFolderMouse.containsMouse ? Theme.accent : Theme.border

                Text {
                    anchors.centerIn: parent
                    text: "󰉋 SCREENSHOTS"
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                }

                MouseArea {
                    id: shotFolderMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Capture.openScreenshots()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: Theme.radius
                color: recFolderMouse.containsMouse ? Theme.cardAlt : Theme.card
                border.width: 1
                border.color: recFolderMouse.containsMouse ? Theme.accent : Theme.border

                Text {
                    anchors.centerIn: parent
                    text: "󰉋 RECORDINGS"
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                }

                MouseArea {
                    id: recFolderMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Capture.openRecordings()
                }
            }
        }
      }
    }
}
