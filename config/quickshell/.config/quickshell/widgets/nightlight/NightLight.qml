import QtQuick
import "../../services"
import "../common"

Item {
    id: root
    implicitWidth: 26
    implicitHeight: 24

    readonly property bool isActive: mouseArea.containsMouse || NightLight.studioOpen
    readonly property color activeColor: {
        if (NightLight.mode === "off") return Theme.muted;
        if (NightLight.mode === "auto") return Theme.accent;
        return Theme.highlight;
    }

    function glyph() {
        if (NightLight.mode === "off") return "󰖨";
        if (NightLight.mode === "auto") return "󰔎";
        return "󰖔";
    }

    function iconColor() {
        if (NightLight.mode === "off") return Theme.muted;
        if (NightLight.mode === "auto") return Theme.accentSoft;
        return Theme.highlight;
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

    // Inner fill separated by a 3px gap with halftone
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Theme.radius
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: Theme.barDotOn(root.isActive, root.activeColor)
            dotAlpha: root.isActive ? 0.48 : 0.38
            fadeRatio: 0.85
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.glyph()
        color: root.isActive ? Theme.contrastOn(root.activeColor) : (NightLight.mode === "off" ? Theme.muted : Theme.barGlyphFor(root.activeColor))
        font.family: Theme.fontFamily
        font.pixelSize: 13

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                NightLight.cycleMode();
            else
                NightLight.toggleStudio();
        }

        onWheel: wheel => {
            NightLight.stepTemp(wheel.angleDelta.y > 0 ? -250 : 250);
        }
    }
}
