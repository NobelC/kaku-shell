import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../"

BarDrawer {
    id: drawer
    menuName: "battery"
    panelWidth: 340
    rightOffset: 62
    contentHeight: root.implicitHeight

    flushHeader: true
    ColumnLayout {
        id: root
        width: parent.width
        spacing: 10

        readonly property color stateColor: {
            if (Battery.charging || Battery.full) return Theme.success;
            if (Battery.capacity <= 15) return Theme.warn;
            if (Battery.capacity <= 30) return Theme.accentWarn2;
            return Theme.info;
        }

        readonly property string statusSubtitle: {
            if (Battery.full) return "FULLY CHARGED";
            if (Battery.charging) {
                return Battery.timeFormatted !== ""
                    ? ("CHARGING // " + Battery.timeFormatted.toUpperCase())
                    : "CHARGING";
            }
            if (Battery.timeFormatted !== "") {
                return Battery.timeFormatted.toUpperCase() + " LEFT";
            }
            return (Battery.status || "DISCHARGING").toUpperCase();
        }

        readonly property int litSegments: Math.max(0, Math.min(10, Math.round(Battery.capacity / 10)))

        function batteryIcon() {
            if (Battery.charging) return "󰂄";
            if (Battery.full) return "󰁹";
            const c = Battery.capacity;
            if (c >= 90) return "󰁹";
            if (c >= 75) return "󰂁";
            if (c >= 55) return "󰁿";
            if (c >= 35) return "󰁽";
            if (c >= 15) return "󰁻";
            return "󰂎";
        }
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
                    implicitWidth: pwrCodeLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: Theme.radius
                    color: Theme.bg

                    Text {
                        id: pwrCodeLbl
                        anchors.centerIn: parent
                        text: "PWR-01"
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
                        text: "電池 // BATTERY"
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
                        text: root.statusSubtitle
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
                    implicitWidth: pctTxt.implicitWidth + 12
                    implicitHeight: 22
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: 1
                    border.color: Theme.bg

                    Text {
                        id: pctTxt
                        anchors.centerIn: parent
                        text: Battery.capacity + "%"
                        color: root.stateColor
                        font.family: Theme.codeTagFont
                        font.pixelSize: 10
                        font.bold: true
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


        // Charge bar and telemetry card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: statsCol.implicitHeight + 24
            radius: Theme.radius
            color: Theme.card
            border.width: Theme.borderWidth
            border.color: Theme.border
            clip: true

            // Side status accent strip
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: Theme.borderWidth
                width: 3
                color: root.stateColor

                Behavior on color { ColorAnimation { duration: Theme.animMedium } }
            }

            ColumnLayout {
                id: statsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                anchors.leftMargin: 15
                anchors.rightMargin: 12
                spacing: 10

                // 10-segment charge bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Repeater {
                        model: 10

                        Rectangle {
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            radius: Theme.radius
                            color: index < root.litSegments ? root.stateColor : Theme.cardAlt

                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        }
                    }
                }

                // Power draw and battery health metrics
                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: Battery.charging ? "CHARGE RATE" : "POWER DRAW"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: Theme.trackingNormal
                    }
                    Text {
                        text: Battery.powerWatts > 0 ? (Battery.powerWatts.toFixed(1) + " W") : "--"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "HEALTH"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: Theme.trackingNormal
                    }
                    Text {
                        text: Battery.healthPercent + "%" + (Battery.cycleCount > 0 ? " // 周期 " + Battery.cycleCount + " CYC" : "")
                        color: Battery.healthPercent < 80 ? Theme.warn : Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }

        // Power profile selector (powerprofilesctl)
        ColumnLayout {
            visible: Battery.hasPowerProfiles
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "PWR-01 // 電力 // POWER PROFILE"
                color: Theme.muted
                font.family: Theme.industrialFont
                font.weight: Font.Black
                font.capitalization: Font.AllUppercase
                font.pixelSize: 9
                font.letterSpacing: Theme.trackingNormal
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { id: "power-saver", label: "SAVER",    glyph: "󰌪" },
                        { id: "balanced",    label: "BALANCED", glyph: "󰗑" },
                        { id: "performance", label: "PERF",     glyph: "󱐋" }
                    ]

                    delegate: Rectangle {
                        id: profBtn
                        required property var modelData
                        readonly property bool selected: Battery.activeProfile === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: Theme.radius
                        color: selected
                            ? Theme.accent
                            : (profHover.containsMouse ? Theme.cardAlt : Theme.card)
                        border.width: Theme.borderWidth
                        border.color: selected
                            ? Theme.accent
                            : (profHover.containsMouse ? Theme.text : Theme.border)

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: profBtn.modelData.glyph
                                color: profBtn.selected ? Theme.bg : Theme.accentSoft
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: profBtn.modelData.label
                                color: profBtn.selected ? Theme.bg : Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                            }
                        }

                        MouseArea {
                            id: profHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Battery.setPowerProfile(profBtn.modelData.id)
                        }
                    }
                }
            }
        }
        }
    }
}
