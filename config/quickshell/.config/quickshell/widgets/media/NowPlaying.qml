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

    readonly property string trackLabel: {
        if (!hasPlayer) return "";
        const title = (player.trackTitle || "").trim();
        const artist = (player.trackArtist || "").trim();
        if (title !== "" && artist !== "") return (title + " — " + artist).toUpperCase();
        if (title !== "") return title.toUpperCase();
        return (player.identity || "MEDIA").toUpperCase();
    }

  
    readonly property real viewportWidth: 60
    readonly property real rawTextWidth: Math.ceil(measureText.advanceWidth)
    readonly property bool needsMarquee: rawTextWidth > viewportWidth
    readonly property real loopGap: 14

  
    implicitWidth: hasPlayer ? (39 + viewportWidth) : 0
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

    TextMetrics {
        id: measureText
        font.family: Theme.fontFamily
        font.pixelSize: 10
        font.weight: Font.Black
        font.letterSpacing: 0.2
        text: root.trackLabel
    }

    z: (hoverArea.containsMouse || hoverArea.pressed || root.isActive) ? 4 : 0

    // Tactile lift on hover and press
    transform: Translate {
        id: barTactileTx
        x: hoverArea.pressed ? 1 : (hoverArea.containsMouse ? -1 : 0)
        y: hoverArea.pressed ? 1 : (hoverArea.containsMouse ? -1 : 0)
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
        opacity: (hoverArea.containsMouse || hoverArea.pressed || root.isActive) ? 0.72 : 0.0
        Behavior on opacity { NumberAnimation { duration: 60 } }
        Behavior on color { ColorAnimation { duration: 60 } }
    }

    // Outer 1px frame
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
        color: root.isActive ? root.activeColor : Theme.card
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        BarModuleHalftone {
            dotColor: root.isActive ? Theme.contrastOn(root.activeColor) : root.activeColor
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
            color: root.isActive ? Theme.contrastOn(root.activeColor) : (root.isPlaying ? Theme.accentSoft : Theme.sub)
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

        // Compact high-density marquee viewport
        Item {
            id: marqueeViewport
            Layout.preferredWidth: root.viewportWidth
            Layout.preferredHeight: 16
            clip: true

            property real scrollX: 0

            function resetScroll() {
                marqueeAnim.stop();
                scrollX = 0;
                if (root.hasPlayer && root.isPlaying && root.needsMarquee) {
                    marqueeAnim.restart();
                }
            }

            Connections {
                target: root
                function onTrackLabelChanged() { marqueeViewport.resetScroll(); }
                function onIsPlayingChanged() { marqueeViewport.resetScroll(); }
            }

            SequentialAnimation {
                id: marqueeAnim
                running: root.hasPlayer && root.isPlaying && root.needsMarquee
                loops: Animation.Infinite

                PauseAnimation { duration: 700 }
                NumberAnimation {
                    target: marqueeViewport
                    property: "scrollX"
                    from: 0
                    to: -(root.rawTextWidth + root.loopGap)
                    duration: Math.max(1800, (root.rawTextWidth + root.loopGap) * 24)
                    easing.type: Easing.Linear
                }
                PropertyAction { target: marqueeViewport; property: "scrollX"; value: 0 }
            }

            Row {
                x: marqueeViewport.scrollX
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.loopGap

                Text {
                    text: root.trackLabel
                    color: root.isActive ? Theme.contrastOn(root.activeColor) : root.activeColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Black
                    font.letterSpacing: 0.2

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                Text {
                    visible: root.needsMarquee
                    text: root.trackLabel
                    color: root.isActive ? Theme.contrastOn(root.activeColor) : root.activeColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Black
                    font.letterSpacing: 0.2

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }
            }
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
