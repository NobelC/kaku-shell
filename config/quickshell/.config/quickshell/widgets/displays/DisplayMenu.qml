import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../common"
import "../"


BarDrawer {
    id: drawer
    menuName: "displays"
    panelWidth: 360
    anchorToIcon: true
    contentHeight: root.implicitHeight

    flushHeader: true
    ColumnLayout {
        id: root
        width: parent.width
        spacing: 10
        // Header banner
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 42
            color: Theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Rectangle {
                    implicitWidth: dspCodeLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: Theme.radius
                    color: Theme.bg

                    Text {
                        id: dspCodeLbl
                        anchors.centerIn: parent
                        text: "DSP-01"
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
                        text: "表示 // DISPLAY"
                        color: Theme.bg
                        font.family: Theme.cjkFont
                        font.pixelSize: 12
                        font.bold: true
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: Theme.trackingWide
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "[ " + String(Displays.count).padStart(2, "0") + " ] "
                            + (Displays.count === 1 ? "MONITOR CONNECTED" : "MONITORS CONNECTED")
                        color: Theme.bg
                        opacity: 0.85
                        font.family: Theme.codeTagFont
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: Theme.trackingTight
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    width: 24
                    height: 24
                    radius: Theme.radius
                    color: studioHdrHover.containsMouse ? Theme.text : Theme.bg
                    border.width: 1
                    border.color: Theme.bg

                    Text {
                        anchors.centerIn: parent
                        text: ""
                        color: studioHdrHover.containsMouse ? Theme.bg : Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: studioHdrHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Displays.openStudio(Displays.primary)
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


        // Connected outputs list
        ScrollList {
            id: outList
            items: Displays.outputs
            keyProp: "name"
            maxHeight: 280
            itemSpacing: 8

            delegate: Rectangle {
                id: outCard
                required property var modelData
                readonly property bool isPrim: modelData.isPrimary

                width: ListView.view.width
                implicitHeight: cardRow.implicitHeight + 20
                radius: Theme.radius
                color: Theme.card
                border.width: Theme.borderWidth
                border.color: isPrim ? Theme.accent : Theme.border
                clip: true

                // Primary monitor accent strip
                Rectangle {
                    visible: outCard.isPrim
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: Theme.borderWidth
                    width: 3
                    color: Theme.accent
                }

                RowLayout {
                    id: cardRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: outCard.isPrim ? 14 : 10
                    anchors.rightMargin: 10
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: (outCard.modelData.name + (outCard.modelData.model !== "" ? " // " + outCard.modelData.model : "")).toUpperCase()
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            // Work mode badge
                            Rectangle {
                                implicitWidth: badgeTxt.implicitWidth + 10
                                implicitHeight: 18
                                radius: Theme.radius
                                color: outCard.isPrim
                                    ? Theme.accent
                                    : (outCard.modelData.workMode === "individual" ? Theme.highlight : Theme.bg)
                                border.width: 1
                                border.color: outCard.isPrim
                                    ? Theme.accent
                                    : (outCard.modelData.workMode === "individual" ? Theme.highlight : Theme.border)

                                Text {
                                    id: badgeTxt
                                    anchors.centerIn: parent
                                    text: outCard.isPrim
                                        ? "PRIMARY"
                                        : (outCard.modelData.workMode || "extend").toUpperCase()
                                    color: (outCard.isPrim || outCard.modelData.workMode === "individual")
                                        ? Theme.bg
                                        : Theme.sub
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingTight
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (outCard.modelData.currentMode || (outCard.modelData.width + "x" + outCard.modelData.height))
                                + "  ·  SCALE " + Number(outCard.modelData.scale || 1.0).toFixed(2) + "x"
                                + (outCard.modelData.hasSaved ? "  ·  SAVED" : "")
                            color: Theme.sub
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.letterSpacing: Theme.trackingTight
                            elide: Text.ElideRight
                        }
                    }

                    // Gear button to open DisplayStudio
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: Theme.radius
                        color: gearArea.containsMouse ? Theme.accent : Theme.bg
                        border.width: Theme.borderWidth
                        border.color: gearArea.containsMouse ? Theme.accent : Theme.border

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                        Text {
                            anchors.centerIn: parent
                            text: ""
                            color: gearArea.containsMouse ? Theme.bg : Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: gearArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Displays.openStudio(outCard.modelData.name)
                        }
                    }
                }
            }
        }
        }
    }
}
