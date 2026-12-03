import QtQuick
import QtQuick.Layouts
import "../../services"

Item {
    id: root
    visible: Displays.count > 1
    implicitWidth: Displays.count > 1 ? 26 : 0
    implicitHeight: 24
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeOut }
    }

    readonly property bool isActive: mouseArea.containsMouse || Niri.activeBarMenu === "displays"

    // Outer 1px frame
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.accentSoft
        opacity: root.isActive ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
    }

    // Inner solid fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Theme.radius
        color: Theme.accent
        opacity: root.isActive ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
    }

    Text {
        anchors.centerIn: parent
        text: Displays.count > 1 ? "󰍺" : "󰍹"
        color: root.isActive ? Theme.bg : (Displays.count > 1 ? Theme.accent : Theme.sub)
        font.family: Theme.fontFamily
        font.pixelSize: 13

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Displays.refresh();
            const centerX = root.mapToItem(null, root.width / 2, 0).x;
            Niri.toggleBarMenu("displays", centerX);
          }    
    }
}
