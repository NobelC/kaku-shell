import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import "../../services"
import "../common"

Item {
    id: root

    readonly property var allowedPlayers: ["spotify", "simpmusic"]

    function norm(s) {
        return (s ? String(s) : "").toLowerCase().replace(/[^a-z0-9]/g, "");
    }

    function isAllowed(p) {
        const id = root.norm(p.identity) + " " + root.norm(p.desktopEntry) + " " + root.norm(p.dbusName);
        for (let i = 0; i < root.allowedPlayers.length; i++) {
            if (id.indexOf(root.allowedPlayers[i]) !== -1)
                return true;
        }
        return false;
    }

    readonly property var player: {
        const list = Mpris.players.values;
        let first = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!root.isAllowed(p))
                continue;
            if (p.isPlaying)
                return p;
            if (first === null)
                first = p;
        }
        return first;
    }

    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: hasPlayer && player.isPlaying
    readonly property bool isActive: hoverArea.containsMouse || Niri.activeBarMenu === "media"
    readonly property color activeColor: isPlaying ? Theme.accent : Theme.sub

    implicitWidth: hasPlayer ? (contentRow.implicitWidth + 16) : 0
    implicitHeight: 24
    visible: implicitWidth > 0.5
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeOut }
    }

    function syncAnchor() {
        if (root.visible && root.width > 0) {
            Niri.registerBarAnchor("media", root.mapToItem(null, root.width / 2, 0).x);
        } else {
            Niri.registerBarAnchor("media", -1);
        }
    }

    onVisibleChanged: syncAnchor()
    onWidthChanged: syncAnchor()
    onXChanged: syncAnchor()
    Component.onCompleted: syncAnchor()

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

        // Playback state glyph
        Text {
            text: root.isPlaying ? "󰎈" : "󰏤"
            color: root.isActive ? Theme.bg : (root.isPlaying ? Theme.accentSoft : Theme.sub)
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

        // Compact playback status badge
        Text {
            text: root.isPlaying ? "PLAY" : "PAUS"
            color: root.isActive ? Theme.bg : root.activeColor
            font.family: Theme.fontFamily
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: Theme.trackingTight

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if ((mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) && root.hasPlayer && root.player.canTogglePlaying) {
                root.player.togglePlaying();
            } else {
                const centerX = root.mapToItem(null, root.width / 2, 0).x;
                Niri.toggleBarMenu("media", centerX);
            }
        }

        onWheel: wheel => {
            if (!root.hasPlayer) return;
            if (wheel.angleDelta.y > 0 && root.player.canGoNext) {
                root.player.next();
            } else if (wheel.angleDelta.y < 0 && root.player.canGoPrevious) {
                root.player.previous();
            }
        }
    }
}
