import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../services"

Item {
    id: root

    // Source list (JS array) and unique property for diffing without recreating delegates
    property var items: []
    property string keyProp: ""

    // Visual and layout settings
    property real maxHeight: 280
    property real itemSpacing: 6
    required property Component delegate

    readonly property int count: view.count
    readonly property bool scrollable: view.contentHeight > maxHeight + 1

    Layout.fillWidth: true
    implicitHeight: Math.min(view.contentHeight, maxHeight)
    Layout.preferredHeight: implicitHeight
    visible: view.count > 0

    // ScriptModel compares by keyProp and only inserts or removes the items that have changed
    ScriptModel {
        id: diffModel
        values: root.items || []
        objectProp: root.keyProp
    }

    ListView {
        id: view
        anchors.fill: parent
        anchors.rightMargin: root.scrollable ? 8 : 0
        clip: true
        spacing: root.itemSpacing
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: root.keyProp !== "" ? diffModel : (root.items || [])
        delegate: root.delegate
    }

    // Neo-Brutalist scroll bar (visible only if there is an overflow)
    Rectangle {
        id: scrollTrack
        visible: root.scrollable
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: 4
        radius: Theme.radius
        color: Theme.cardAlt
        border.width: 1
        border.color: Theme.accentSoft

        Rectangle {
            id: scrollThumb
            anchors.left: parent.left
            anchors.right: parent.right
            radius: Theme.radius
            color: scrollDrag.pressed || scrollDrag.containsMouse ? Theme.text : Theme.accent

            readonly property real ratio: view.contentHeight > 0 ? Math.min(1, view.height / view.contentHeight) : 1
            height: Math.max(18, parent.height * ratio)
            y: {
                const maxScroll = Math.max(1, view.contentHeight - view.height);
                const progress = Math.max(0, Math.min(1, view.contentY / maxScroll));
                return progress * (parent.height - height);
            }
        }

        MouseArea {
            id: scrollDrag
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            function jumpTo(mouseY) {
                const maxScroll = Math.max(0, view.contentHeight - view.height);
                const usable = Math.max(1, scrollTrack.height - scrollThumb.height);
                const frac = Math.max(0, Math.min(1, (mouseY - scrollThumb.height / 2) / usable));
                view.contentY = frac * maxScroll;
            }

            onPressed: mouse => jumpTo(mouse.y)
            onPositionChanged: mouse => {
                if (pressed) jumpTo(mouse.y);
            }
        }
    }
}
