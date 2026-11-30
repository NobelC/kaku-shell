import QtQuick
import Quickshell
import "../../services"
import "../common"

Item {
    id: root
    implicitWidth: clockRow.implicitWidth + 20
    implicitHeight: 24

    readonly property var enLocale: Qt.locale("en_US")
    readonly property bool isActive: mouseArea.containsMouse || Niri.activeBarMenu === "dashboard"
    readonly property color activeColor: Theme.accent
    readonly property color fgColor: isActive ? Theme.bg : Theme.text

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    // Outer 1px frame
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: root.activeColor
        opacity: root.isActive ? 1.0 : 0.65

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner fill with inverted left halftone
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Theme.radius
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.bg : root.activeColor
            dotAlpha: root.isActive ? 0.48 : 0.42
        }
    }

    Row {
        id: clockRow
        anchors.centerIn: parent
        spacing: 0

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.enLocale.toString(sysClock.date, "CLK-01 // MMM dd // ddd // ").toUpperCase()
            color: root.fgColor
            font.family: Theme.codeTagFont
            font.pixelSize: Theme.codeTagSize
            font.bold: true
            font.letterSpacing: Theme.trackingNormal

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        FlipDigit {
            anchors.verticalCenter: parent.verticalCenter
            value: root.enLocale.toString(sysClock.date, "hh")
            fontFamily: Theme.fontFamily
            fontSize: 11
            fontBold: true
            letterSpacing: Theme.trackingNormal
            textColor: root.fgColor
            showPlaque: false
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: ":"
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: true

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        FlipDigit {
            anchors.verticalCenter: parent.verticalCenter
            value: root.enLocale.toString(sysClock.date, "mm")
            fontFamily: Theme.fontFamily
            fontSize: 11
            fontBold: true
            letterSpacing: Theme.trackingNormal
            textColor: root.fgColor
            showPlaque: false
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.enLocale.toString(sysClock.date, " AP").toUpperCase()
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: true
            font.letterSpacing: Theme.trackingNormal

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Niri.toggleBarMenu("dashboard")
    }
}
