import QtQuick
import QtQuick.Layouts
import "../../services"
import "../common"

// Standalone bar module for active Pomodoro countdown with a separate frame
Item {
    id: root

    // Keep module hidden until Pomodoro timer starts
    readonly property bool activeTimer: ClockService.pomoRunning
    readonly property bool isFocus: ClockService.pomoMode === "focus"
    readonly property bool isActive: pillMouse.containsMouse || ClockService.studioOpen
    readonly property color pillColor: isFocus ? Theme.warn : Theme.accent

    visible: activeTimer
    implicitWidth: activeTimer ? (pillRow.implicitWidth + 16) : 0
    implicitHeight: 24

    z: (pillMouse.containsMouse || pillMouse.pressed || root.isActive) ? 4 : 0

    // Tactile lift on hover and press
    transform: Translate {
        id: barTactileTx
        x: pillMouse.pressed ? 1 : (pillMouse.containsMouse ? -1 : 0)
        y: pillMouse.pressed ? 1 : (pillMouse.containsMouse ? -1 : 0)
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
        color: Theme.accent
        opacity: (pillMouse.containsMouse || pillMouse.pressed || root.isActive) ? 0.72 : 0.0
        Behavior on opacity { NumberAnimation { duration: 60 } }
        Behavior on color { ColorAnimation { duration: 60 } }
    }

    // Outer 1px frame
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: root.pillColor
        opacity: root.isActive ? 1.0 : 0.85

        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Theme.radius
        color: root.isActive ? root.pillColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.contrastOn(root.pillColor) : root.pillColor
            dotAlpha: root.isActive ? 0.48 : 0.42
        }
    }

    RowLayout {
        id: pillRow
        anchors.centerIn: parent
        spacing: 5

        Text {
            text: "󰔛"
            color: root.isActive ? Theme.contrastOn(root.pillColor) : root.pillColor
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 10
            color: root.isActive ? Theme.contrastOn(root.pillColor) : Theme.border
            opacity: 0.75
        }

        Text {
            text: (root.isFocus ? "FOC " : "BRK ") + ClockService.formatMinSec(ClockService.pomoRemainingSec)
            color: Theme.contrastOn(root.isActive ? root.pillColor : Theme.card)
            font.family: Theme.codeTagFont
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: Theme.trackingTight
        }
    }

    MouseArea {
        id: pillMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                ClockService.togglePomo();
            } else {
                ClockService.openStudio();
            }
        }
    }
}
