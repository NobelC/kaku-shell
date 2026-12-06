import QtQuick
import "../../services"

// Reusable tactile neo-brutalist button with stationary hard offset shadow
Rectangle {
    id: root

    property string text: ""
    property color fillColor: Theme.card
    property color hoverFillColor: Theme.text
    property color borderColor: Theme.border
    property color hoverBorderColor: Theme.accent
    property color textColor: Theme.text
    property color hoverTextColor: Theme.bg
    property color shadowColor: Theme.border
    property color hoverShadowColor: Theme.accent
    property int fontSize: 9
    property int horizontalPadding: 12

    readonly property bool hovered: btnMouse.containsMouse
    readonly property bool pressed: btnMouse.pressed

    signal clicked()

    implicitWidth: lbl.implicitWidth + (horizontalPadding * 2)
    implicitHeight: 26
    radius: Theme.radius
    color: (enabled && hovered) ? hoverFillColor : fillColor
    border.width: 1
    border.color: (enabled && hovered) ? hoverBorderColor : borderColor
    opacity: enabled ? 1.0 : 0.45

    Behavior on color { ColorAnimation { duration: 60 } }
    Behavior on border.color { ColorAnimation { duration: 60 } }

    transform: Translate {
        id: btnTx
        x: (root.enabled && root.pressed) ? 2 : ((root.enabled && root.hovered) ? -1 : 0)
        y: (root.enabled && root.pressed) ? 2 : ((root.enabled && root.hovered) ? -1 : 0)
        Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
    }

    // Stationary hard offset shadow behind button
    Rectangle {
        z: -1
        x: 2 - btnTx.x
        y: 2 - btnTx.y
        width: parent.width
        height: parent.height
        radius: parent.radius
        color: (root.enabled && root.hovered) ? root.hoverShadowColor : root.shadowColor
        opacity: 0.8
        Behavior on color { ColorAnimation { duration: 60 } }
    }

    Text {
        id: lbl
        anchors.centerIn: parent
        text: root.text
        color: (root.enabled && root.hovered) ? root.hoverTextColor : root.textColor
        font.family: Theme.codeTagFont
        font.pixelSize: root.fontSize
        font.bold: true
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
