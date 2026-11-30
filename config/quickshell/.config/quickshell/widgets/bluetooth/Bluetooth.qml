import QtQuick
import QtQuick.Layouts
import "../../services"

Item {
    id: root
    implicitWidth: contentRow.implicitWidth + 16
    implicitHeight: 24

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeOut }
    }

    readonly property bool isActive: mouseArea.containsMouse || Niri.activeBarMenu === "bluetooth"
    readonly property bool showBattery: Bluetooth.powered && Bluetooth.connected && Bluetooth.hasBattery
    readonly property color activeColor: {
        if (!Bluetooth.powered) return Theme.muted;
        if (!Bluetooth.connected) return Theme.accent;
        if (Bluetooth.hasBattery && Bluetooth.batteryPercent <= 20) return Theme.warn;
        return Theme.highlight;
    }

    // Outer 1px frame
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: root.activeColor
        opacity: root.isActive ? 1.0 : (Bluetooth.connected ? 0.65 : 0.0)

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Theme.radius
        color: root.isActive ? root.activeColor : (Bluetooth.connected ? Theme.card : "transparent")

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        // Bluetooth glyph
        Text {
            text: !Bluetooth.powered ? "󰂲" : (Bluetooth.connected ? "󰂱" : "")
            color: root.isActive
                ? Theme.bg
                : (!Bluetooth.powered ? Theme.muted : (Bluetooth.connected ? root.activeColor : Theme.accentSoft))
            font.family: Theme.fontFamily
            font.pixelSize: 12

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Vertical divider
        Rectangle {
            visible: root.showBattery
            Layout.preferredWidth: 1
            Layout.preferredHeight: 10
            color: root.isActive ? Theme.bg : Theme.border
            opacity: 0.75
        }

        // Connected device battery percentage
        Text {
            visible: root.showBattery
            text: Bluetooth.batteryPercent + "%"
            color: root.isActive ? Theme.bg : root.activeColor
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
