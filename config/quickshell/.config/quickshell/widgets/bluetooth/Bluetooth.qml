import QtQuick
import QtQuick.Layouts
import "../../services"
import "../common"

Item {
    id: root
    implicitWidth: contentRow.implicitWidth + 16
    implicitHeight: 24

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeOut }
    }

    readonly property bool isActive: mouseArea.containsMouse || Niri.activeBarMenu === "bluetooth"
    readonly property color activeColor: {
        if (!Bluetooth.powered) return Theme.muted;
        if (!Bluetooth.connected) return Theme.accent;
        if (Bluetooth.hasBattery && Bluetooth.batteryPercent <= 20) return Theme.warn;
        return Theme.highlight;
    }

    readonly property string statusText: {
        if (!Bluetooth.powered || !Bluetooth.connected) return "---";
        if (Bluetooth.hasBattery) return Bluetooth.batteryPercent + "%";
        return String(Bluetooth.connectedCount).padStart(2, "0");
    }

    // Outer 1px frame (always visible)
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.accentSoft
        opacity: root.isActive ? 1.0 : 0.65

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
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

        // Bluetooth glyph
        Text {
            text: !Bluetooth.powered ? "󰂲" : (Bluetooth.connected ? "󰂱" : "")
            color: root.isActive
                ? Theme.textOnAccent
                : (!Bluetooth.powered ? Theme.muted : (Bluetooth.connected ? root.activeColor : Theme.accentSoft))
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

        // Battery percentage, connected count, or --- when off/disconnected
        Text {
            text: root.statusText
            color: root.isActive ? Theme.textOnAccent : "#ffffff"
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
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                Bluetooth.togglePower();
            } else {
                Niri.toggleBarMenu("bluetooth");
            }
        }
    }
}
