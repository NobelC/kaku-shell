import QtQuick
import Quickshell
import "../../services"
import "../common"

Item {
    id: root
    implicitWidth: 26
    implicitHeight: 24

    readonly property bool isActive: mouseArea.containsMouse || SystemStats.studioOpen
    readonly property color activeColor: Privacy.active ? Theme.warn : Theme.accent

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

    // Inner fill separated by a 3px gap with halftone
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Theme.radius
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.contrastOn(root.activeColor) : root.activeColor
            dotAlpha: root.isActive ? 0.48 : 0.40
            fadeRatio: 0.85
        }
    }

    Text {
        anchors.centerIn: parent
        text: ""
        color: root.isActive ? Theme.contrastOn(root.activeColor) : root.activeColor
        font.family: Theme.fontFamily
        font.pixelSize: 13

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    // Active studio bottom underline
    Rectangle {
        visible: SystemStats.studioOpen
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: root.activeColor
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: SystemStats.toggleStudio()
    }
}
