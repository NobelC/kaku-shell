import QtQuick
import QtQuick.Layouts
import "../../services"

// Double-frame tactile button with halftone fill, hard offset shadow, and hover scale
Item {
    id: root

    property string text: ""
    property string subtext: ""
    property string glyph: ""
    property bool selected: false
    property color accentColor: Theme.accent
    property color idleBg: Theme.card
    property int fontSize: 9
    property real hoverScale: 1.035

    signal clicked()

    readonly property bool hovered: mouseArea.containsMouse
    readonly property bool activeVisual: selected || hovered
    readonly property color fillColor: selected
        ? accentColor
        : (hovered ? accentColor : idleBg)

    implicitWidth: Math.max(44, contentRow.implicitWidth + 22)
    implicitHeight: subtext !== "" ? 42 : 30
    z: hovered ? 4 : (selected ? 2 : 0)

    scale: mouseArea.pressed ? 0.97 : (hovered ? hoverScale : 1.0)
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

    transform: Translate {
        id: tactileTx
        x: mouseArea.pressed ? 2 : (root.hovered ? -1 : 0)
        y: mouseArea.pressed ? 2 : (root.hovered ? -1 : 0)
        Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
    }

    // Hard offset shadow
    Rectangle {
        z: -1
        x: 2 - tactileTx.x
        y: 2 - tactileTx.y
        width: parent.width
        height: parent.height
        radius: Theme.radius
        color: root.activeVisual ? root.accentColor : Theme.border
        opacity: root.activeVisual ? 0.72 : 0.45
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
    }

    // Outer 1px frame
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.bg
        border.width: 1
        border.color: root.activeVisual ? root.accentColor : Theme.border
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner fill separated by a 3px gap with halftone texture
    Rectangle {
        id: innerFill
        anchors.fill: parent
        anchors.margins: 3
        radius: Theme.radius
        color: root.fillColor
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.activeVisual ? Theme.contrastOn(root.fillColor) : root.accentColor
            dotAlpha: root.activeVisual ? 0.34 : 0.24
            fadeRatio: 0.85
        }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.glyph !== ""
            text: root.glyph
            color: Theme.contrastOn(innerFill.color)
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSize + 3
        }

        ColumnLayout {
            spacing: 0

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.text
                color: Theme.contrastOn(innerFill.color)
                font.family: Theme.codeTagFont
                font.pixelSize: root.fontSize
                font.bold: true
                font.letterSpacing: Theme.trackingNormal
            }

            Text {
                visible: root.subtext !== ""
                Layout.alignment: Qt.AlignHCenter
                text: root.subtext
                color: Theme.contrastOn(innerFill.color)
                opacity: 0.78
                font.family: Theme.codeTagFont
                font.pixelSize: 7
                font.bold: true
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
