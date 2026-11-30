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

    readonly property bool isActive: mouseArea.containsMouse || Niri.activeBarMenu === "notifications"
    readonly property color activeColor: Notifications.effectiveDnd ? Theme.warn : Theme.accent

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
        anchors.margins: 3
        radius: Theme.radius
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.bg : root.activeColor
            dotAlpha: root.isActive ? 0.48 : 0.42
            fadeRatio: 0.85
        }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        // Notification bell glyph
        Text {
            text: Notifications.effectiveDnd
                ? "󰂛"
                : (Notifications.unreadCount > 0 ? "󱅫" : "󰂚")
            color: root.isActive
                ? Theme.bg
                : (Notifications.effectiveDnd
                    ? Theme.warn
                    : (Notifications.unreadCount > 0 ? Theme.accent : Theme.sub))
            font.family: Theme.fontFamily
            font.pixelSize: 12

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Vertical divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 10
            color: root.isActive ? Theme.bg : Theme.border
            opacity: 0.75
        }

        // Unread notification counter (always visible, even in DND)
        Text {
            text: String(Notifications.unreadCount).padStart(2, "0")
            color: root.isActive
                ? Theme.bg
                : (Notifications.effectiveDnd
                    ? Theme.warn
                    : (Notifications.unreadCount > 0 ? Theme.accent : Theme.sub))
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
            if (mouse.button === Qt.RightButton)
                Notifications.toggleDnd();
            else
                Niri.toggleBarMenu("notifications");
        }
    }
}
