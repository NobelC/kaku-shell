import QtQuick
import QtQuick.Layouts
import "../../services"
import "../common"

Item {
    id: root
    visible: Battery.available
    implicitWidth: Battery.available ? (contentRow.implicitWidth + 16) : 0
    implicitHeight: 24
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeOut }
    }

    readonly property bool isActive: mouseArea.containsMouse || Battery.studioOpen
    readonly property color activeColor: {
        if (Battery.charging || Battery.full) return Theme.accent;
        if (Battery.capacity <= 15) return Theme.warn;
        if (Battery.capacity <= 30) return Theme.accentWarn2;
        return Theme.accent;
    }

    function batteryIcon() {
        if (Battery.charging) return "󰂄";
        if (Battery.full) return "󰁹";

        const c = Battery.capacity;
        if (c >= 95) return "󰁹";
        if (c >= 85) return "󰂂";
        if (c >= 75) return "󰂁";
        if (c >= 65) return "󰂀";
        if (c >= 55) return "󰁿";
        if (c >= 45) return "󰁾";
        if (c >= 35) return "󰁽";
        if (c >= 25) return "󰁼";
        if (c >= 15) return "󰁻";
        if (c >= 5)  return "󰁺";
        return "󰂎";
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

    // Inner fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Theme.radius
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.textOnAccent : root.activeColor
            dotAlpha: root.isActive ? 0.48 : 0.42
            fadeRatio: 0.85
        }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        // Battery glyph
        Text {
            text: root.batteryIcon()
            color: root.isActive ? Theme.textOnAccent : (Battery.capacity <= 30 && !Battery.charging && !Battery.full ? root.activeColor : Theme.accentSoft)
            font.family: Theme.fontFamily
            font.pixelSize: 12

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Vertical divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 10
            color: root.isActive ? Theme.textOnAccent : Theme.border
            opacity: 0.75
        }

        // Charge percentage
        Text {
            text: Battery.capacity + "%"
            color: root.isActive ? Theme.textOnAccent : Theme.contrastOn(root.isActive ? root.activeColor : Theme.card)
            font.family: Theme.fontFamily
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: Theme.trackingTight

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Battery.refresh();
            // Open BatteryStudio directly instead of the removed BatteryMenu drawer
            Battery.toggleStudio();
        }
    }
}
