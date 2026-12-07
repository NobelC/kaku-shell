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

    readonly property bool isActive: mouseArea.containsMouse || Network.studioOpen
    readonly property bool isConnected: Network.connectionType === "ethernet" || (Network.wifiEnabled && Network.connectionType === "wifi")

    readonly property color trustColor: {
        if (!root.isConnected) return Theme.muted;
        if (NetTrust.profile === "low") return Theme.warn;
        if (NetTrust.profile === "med") return Theme.accentWarn2;
        return Theme.accent;
    }

    readonly property string trustGlyph: {
        if (NetTrust.profile === "high") return "󰒘";
        if (NetTrust.profile === "med") return "󰦝";
        return "󰦞";
    }

    readonly property string trustLabel: {
        if (NetTrust.profile === "high") return "HIGH";
        if (NetTrust.profile === "med") return "MED";
        return "LOW";
    }

    function networkIcon() {
        if (Network.connectionType === "ethernet") return "󰈀";
        if (!Network.wifiEnabled) return "󰤭";
        if (Network.connectionType !== "wifi") return "󰤮";

        if (Network.signal >= 80) return "󰤨";
        if (Network.signal >= 60) return "󰤥";
        if (Network.signal >= 40) return "󰤢";
        if (Network.signal >= 20) return "󰤟";
        return "󰤯";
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
        color: root.trustColor
        opacity: (mouseArea.containsMouse || mouseArea.pressed || root.isActive) ? 0.72 : 0.0
        Behavior on opacity { NumberAnimation { duration: 60 } }
        Behavior on color { ColorAnimation { duration: 60 } }
    }

    // Outer 1px frame (always visible)
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.accent
        opacity: root.isActive ? 1.0 : 0.65

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Inner fill separated by a 3px gap
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Theme.radius
        color: root.isActive ? root.trustColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: Theme.barDotOn(root.isActive, root.trustColor)
            dotAlpha: root.isActive ? 0.48 : 0.42
            fadeRatio: 0.85
        }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        // Network status glyph
        Text {
            text: root.networkIcon()
            color: root.isActive ? Theme.contrastOn(root.trustColor) : (root.isConnected ? Theme.barGlyphFor(root.trustColor) : Theme.muted)
            font.family: Theme.fontFamily
            font.pixelSize: 12

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Vertical divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 10
            color: root.isActive ? Theme.contrastOn(root.trustColor) : Theme.border
            opacity: 0.75
        }

        // NetTrust shield and profile badge when connected
        Row {
            visible: root.isConnected
            spacing: 3

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.trustGlyph
                color: root.isActive ? Theme.contrastOn(root.trustColor) : Theme.contrastOn(root.isActive ? root.trustColor : Theme.card)
                font.family: Theme.fontFamily
                font.pixelSize: 10

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.trustLabel
                color: root.isActive ? Theme.contrastOn(root.trustColor) : Theme.contrastOn(root.isActive ? root.trustColor : Theme.card)
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: Theme.trackingTight

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }
        }

        // Offline placeholder when Wi-Fi is off or disconnected
        Text {
            visible: !root.isConnected
            text: "---"
            color: root.isActive ? Theme.contrastOn(root.trustColor) : Theme.muted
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
                Network.toggleWifi();
            } else {
                // Open NetworkStudio directly instead of the removed WifiMenu drawer
                Network.toggleStudio();
            }
        }
    }
}
