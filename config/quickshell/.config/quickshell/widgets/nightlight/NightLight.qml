import QtQuick
import "../../services"

Item {
    id: root
    implicitWidth: 26
    implicitHeight: 24

    readonly property bool isActive: mouseArea.containsMouse
    readonly property color activeColor: {
        if (NightLight.mode === "off") return Theme.muted;
        if (NightLight.mode === "auto") return Theme.accent;
        return Theme.highlight;
    }

    function glyph() {
        if (NightLight.mode === "off") return "󰖨";   // Sun (neutral color)
        if (NightLight.mode === "auto") return "󰔎";  // Solar auto schedule
        return "󰖔";                                  // Moon (fixed warm filter)
    }

    function iconColor() {
        if (NightLight.mode === "off") return Theme.muted;
        if (NightLight.mode === "auto") return Theme.accentSoft;
        return Theme.highlight;
    }

    // Outer 1px frame
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.accentSoft
        opacity: root.isActive ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner solid fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Theme.radius
        color: root.activeColor
        opacity: root.isActive ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    Text {
        anchors.centerIn: parent
        text: root.glyph()
        color: root.isActive ? Theme.bg : root.iconColor()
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
                NightLight.setAuto();
            else
                NightLight.toggle();
        }

        onWheel: wheel => {
            // Scroll up for warmer (-250K), down for cooler (+250K)
            NightLight.stepTemp(wheel.angleDelta.y > 0 ? -250 : 250);
        }
    }
}
