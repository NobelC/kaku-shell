import QtQuick
import Quickshell
import "../../services"
import "../common"

// Updated Clock bar module to display live Pomodoro countdown while active
Item {
    id: root
    implicitWidth: clockRow.implicitWidth + 20
    implicitHeight: 24

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeOut }
    }

    readonly property var enLocale: Qt.locale("en_US")
    readonly property bool isActive: mouseArea.containsMouse || ClockService.studioOpen
    readonly property color activeColor: Theme.accent
    readonly property color fgColor: Theme.contrastOn(root.isActive ? root.activeColor : Theme.card)

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    z: (mouseArea.containsMouse || mouseArea.pressed || root.isActive) ? 4 : 0

    // Tactile lift on hover and press
    transform: Translate {
        id: barTactileTx
        x: mouseArea.pressed ? 1 : (mouseArea.containsMouse ? -1 : 0)
        y: mouseArea.pressed ? 1 : (mouseArea.containsMouse ? -1 : 0)
        Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
    }

    // Hard offset shadow on hover and click
    Rectangle {
        z: -1
        x: 1 - barTactileTx.x
        y: 1 - barTactileTx.y
        width: parent.width
        height: parent.height
        radius: Theme.radius
        color: root.activeColor
        opacity: (mouseArea.containsMouse || mouseArea.pressed || root.isActive) ? 0.72 : 0.0
        Behavior on opacity { NumberAnimation { duration: 60 } }
        Behavior on color { ColorAnimation { duration: 60 } }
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
        anchors.margins: 1
        radius: Theme.radius
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.contrastOn(root.activeColor) : root.activeColor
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
            // Use explicit 24-hour format
            value: root.enLocale.toString(sysClock.date, "HH")
            fontFamily: Theme.fontFamily
            fontSize: 11
            fontBold: true
            letterSpacing: Theme.trackingNormal
            textColor: root.fgColor
            showPlaque: false
            seamColor: "transparent"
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
            seamColor: "transparent"
        }

    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                ClockService.togglePomo();
            } else {
                ClockService.toggleStudio();
            }
        }
    }
}
