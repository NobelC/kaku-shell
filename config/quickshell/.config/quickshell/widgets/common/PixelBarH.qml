import QtQuick
import QtQuick.Layouts
import "../../services"

// Reusable horizontal pixel-pill gauge
RowLayout {
    id: root

    property int segments: 12
    property real ratio: 0.0
    property color activeColor: Theme.accent
    readonly property int litCount: Math.max(0, Math.min(segments, Math.round(ratio * segments)))

    spacing: 2

    Repeater {
        model: root.segments

        delegate: Rectangle {
            required property int index
            readonly property bool lit: index < root.litCount

            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radius
            color: lit ? root.activeColor : Theme.cardAlt
            opacity: lit ? 1.0 : 0.32

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        }
    }
}
