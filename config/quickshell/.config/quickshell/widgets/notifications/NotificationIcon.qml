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

    readonly property bool isActive: mouseArea.containsMouse || Notifications.studioOpen
    readonly property color activeColor: {
        if (Notifications.effectiveDnd) return Theme.muted;
        if (Notifications.unreadCount > 0) return Theme.highlight;
        return Theme.accent;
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

    // Outer 1px frame (always visible like Bluetooth)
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
            dotColor: Theme.barDotOn(root.isActive, root.activeColor)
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
                ? Theme.contrastOn(root.activeColor)
                : (Notifications.effectiveDnd
                    ? Theme.muted
                    : Theme.barGlyphFor(root.activeColor))
            font.family: Theme.fontFamily
            font.pixelSize: 12

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Vertical divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 10
            color: root.isActive ? Theme.contrastOn(root.activeColor) : Theme.border
            opacity: 0.75
        }

        // Unread notification counter in white
        Text {
            text: String(Notifications.unreadCount).padStart(2, "0")
            color: root.isActive ? Theme.contrastOn(root.activeColor) : Theme.contrastOn(root.isActive ? root.activeColor : Theme.card)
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
                // Open NotificationStudio directly instead of the removed NotificationMenu drawer
                Notifications.toggleStudio();
        }
    }
}
