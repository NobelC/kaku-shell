import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import "../../services"
import "../common"

// Upgraded MediaMenu to unified StudioShutter modal console matching AudioStudio
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: true
    exclusionMode: ExclusionMode.Ignore
    mask: isOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-media-studio"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property bool isOpen: Niri.activeBarMenu === "media"
    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(720, Math.max(540, width - 80)) : 720
    readonly property real panelHeight: height > 0 ? Math.min(350, Math.max(300, height - 96)) : 350

    property var allowedPlayers: ["spotify", "simpmusic"]

    function norm(s) {
        return (s ? String(s) : "").toLowerCase().replace(/[^a-z0-9]/g, "");
    }

    function isAllowed(p) {
        const id = studioWindow.norm(p.identity) + " " + studioWindow.norm(p.desktopEntry) + " " + studioWindow.norm(p.dbusName);
        for (let i = 0; i < studioWindow.allowedPlayers.length; i++) {
            if (id.indexOf(studioWindow.allowedPlayers[i]) !== -1)
                return true;
        }
        return false;
    }

    // Prefer playing allowed player, fallback to any active MPRIS player
    readonly property var player: {
        const list = Mpris.players.values;
        let firstAllowed = null;
        let firstAny = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (firstAny === null) firstAny = p;
            if (studioWindow.isAllowed(p)) {
                if (p.isPlaying) return p;
                if (firstAllowed === null) firstAllowed = p;
            }
        }
        if (firstAllowed !== null) return firstAllowed;
        for (let i = 0; i < list.length; i++) {
            if (list[i].isPlaying) return list[i];
        }
        return firstAny;
    }

    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: hasPlayer && player.isPlaying
    readonly property color headerAccent: isPlaying ? Theme.accent : Theme.accentSoft
    readonly property real length: hasPlayer && player.lengthSupported ? player.length : 0
    readonly property real pos: hasPlayer && player.positionSupported ? player.position : 0
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, pos / length)) : 0

    function fmt(sec) {
        if (!isFinite(sec) || sec < 0) return "0:00";
        const s = Math.floor(sec);
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    Timer {
        interval: 1000
        repeat: true
        running: studioWindow.isOpen && studioWindow.isPlaying
        onTriggered: if (studioWindow.player) studioWindow.player.positionChanged()
    }

    Component.onCompleted: {
        if (studioWindow.isOpen) keyScope.forceActiveFocus();
    }

    onIsOpenChanged: {
        if (studioWindow.isOpen) keyScope.forceActiveFocus();
    }

    Region { id: emptyRegion }

    // Tactile transport button component
    component CtrlButton: Item {
        id: btn

        property string glyph: ""
        property string label: ""
        property real btnWidth: label !== "" ? 84 : 38
        property real btnHeight: 34
        property bool filled: false
        property bool usable: true
        signal clicked

        implicitWidth: btnWidth
        implicitHeight: btnHeight
        opacity: usable ? 1.0 : 0.35

        transform: Translate {
            y: btnArea.pressed ? 1 : (btnArea.containsMouse && btn.usable ? -1 : 0)
            Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            id: btnBg
            anchors.fill: parent
            radius: Theme.radius
            color: btn.filled
                ? Theme.accent
                : (btnArea.containsMouse && btn.usable ? Theme.accent : Theme.card)
            border.width: Theme.borderWidth
            border.color: btn.filled || (btnArea.containsMouse && btn.usable) ? Theme.accent : Theme.border

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

            Row {
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: btn.glyph
                    color: Theme.contrastOn(btnBg.color)
                    font.family: Theme.fontFamily
                    font.pixelSize: btn.filled ? 14 : 13
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: btn.label !== ""
                    text: btn.label
                    color: Theme.contrastOn(btnBg.color)
                    font.family: Theme.codeTagFont
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: Theme.trackingTight
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            enabled: btn.usable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: studioWindow.isOpen

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Niri.closeBarMenu();
                event.accepted = true;
            } else if (event.key === Qt.Key_Space && studioWindow.hasPlayer && studioWindow.player.canTogglePlaying) {
                studioWindow.player.togglePlaying();
                event.accepted = true;
            } else if (event.key === Qt.Key_Left && studioWindow.hasPlayer && studioWindow.player.canGoPrevious) {
                studioWindow.player.previous();
                event.accepted = true;
            } else if (event.key === Qt.Key_Right && studioWindow.hasPlayer && studioWindow.player.canGoNext) {
                studioWindow.player.next();
                event.accepted = true;
            }
        }

        StudioShutter {
            isOpen: studioWindow.isOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: studioWindow.headerAccent
            onDismissRequested: Niri.closeBarMenu()

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Flush top header banner matching AudioStudio
                Rectangle {
                    id: headerBg
                    Layout.fillWidth: true
                    implicitHeight: 44
                    color: studioWindow.headerAccent

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            implicitWidth: codeLbl.implicitWidth + 12
                            implicitHeight: 22
                            radius: Theme.radius
                            color: Theme.bg

                            Text {
                                id: codeLbl
                                anchors.centerIn: parent
                                text: "MED-01"
                                color: studioWindow.headerAccent
                                font.family: Theme.codeTagFont
                                font.pixelSize: Theme.codeTagSize
                                font.bold: true
                                font.letterSpacing: Theme.trackingNormal
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: "音楽 // MEDIA CONSOLE"
                                color: Theme.contrastOn(headerBg.color)
                                font.family: Theme.cjkFont
                                font.pixelSize: 13
                                font.bold: true
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: Theme.trackingWide
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: studioWindow.hasPlayer
                                    ? ("SOURCE: " + (studioWindow.player.identity || "MPRIS").toUpperCase() + " // " + (studioWindow.isPlaying ? "PLAYING" : "PAUSED"))
                                    : "NO ACTIVE PLAYER // MPRIS2"
                                color: Theme.contrastOn(headerBg.color)
                                opacity: 0.85
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            implicitWidth: kanjiTag.implicitWidth + 12
                            implicitHeight: 24
                            radius: Theme.radius
                            color: Theme.bg

                            Text {
                                id: kanjiTag
                                anchors.centerIn: parent
                                text: studioWindow.isPlaying ? "再生" : "待機"
                                color: studioWindow.headerAccent
                                font.family: Theme.cjkFont
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        Rectangle {
                            id: closeBtn
                            width: 26
                            height: 26
                            radius: Theme.radius
                            color: closeHover.containsMouse ? Theme.text : Theme.bg
                            border.width: 1
                            border.color: Theme.bg

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: Theme.contrastOn(closeBtn.color)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: closeHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Niri.closeBarMenu()
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Theme.borderWidth
                        color: Theme.text
                    }
                }

                // Main modular body
                Rectangle {
                    id: bodyBg
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.bg

                    // Empty state card
                    Rectangle {
                        id: emptyCard
                        visible: !studioWindow.hasPlayer
                        anchors.fill: parent
                        anchors.margins: 12
                        radius: Theme.radius
                        color: Theme.card
                        border.width: Theme.borderWidth
                        border.color: Theme.border

                        Column {
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰎈"
                                color: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: 32
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "MED-01 // 再生停止 // NOTHING PLAYING"
                                color: Theme.contrastOn(emptyCard.color)
                                font.family: Theme.cjkFont
                                font.pixelSize: 13
                                font.bold: true
                                font.letterSpacing: Theme.trackingWide
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "LAUNCH SPOTIFY OR SIMPMUSIC TO BIND MPRIS2 TELEMETRY"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.letterSpacing: Theme.trackingNormal
                            }
                        }
                    }

                    // Active player split layout
                    RowLayout {
                        visible: studioWindow.hasPlayer
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        // Left card: Cover art
                        Rectangle {
                            id: artCard
                            Layout.preferredWidth: 214
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Theme.card
                            border.width: Theme.borderWidth
                            border.color: Theme.border

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        implicitWidth: artCode.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text

                                        Text {
                                            id: artCode
                                            anchors.centerIn: parent
                                            text: "MED-01"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "表紙 // COVER"
                                        color: Theme.contrastOn(artCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Item {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width, parent.height) - 6
                                        height: width

                                        Rectangle {
                                            x: 4
                                            y: 4
                                            width: parent.width
                                            height: parent.height
                                            radius: Theme.radius
                                            color: studioWindow.headerAccent
                                        }

                                        Rectangle {
                                            id: artFrame
                                            anchors.fill: parent
                                            radius: Theme.radius
                                            color: Theme.bg
                                            border.width: Theme.borderWidth
                                            border.color: Theme.text
                                            clip: true

                                            Image {
                                                id: artImg
                                                anchors.fill: parent
                                                anchors.margins: Theme.borderWidth
                                                source: studioWindow.hasPlayer ? (studioWindow.player.trackArtUrl || "") : ""
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                cache: true
                                                visible: status === Image.Ready
                                            }

                                            Text {
                                                visible: artImg.status !== Image.Ready
                                                anchors.centerIn: parent
                                                text: "󰎈"
                                                color: studioWindow.headerAccent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 38
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Right card: Metadata, timeline, and transport controls
                        Rectangle {
                            id: deckCard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Theme.card
                            border.width: Theme.borderWidth
                            border.color: Theme.border

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 10

                                // Sub-header row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        implicitWidth: deckCode.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text

                                        Text {
                                            id: deckCode
                                            anchors.centerIn: parent
                                            text: "MED-02"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "再生 // PLAYBACK DECK"
                                        color: Theme.contrastOn(deckCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        implicitWidth: statePillTxt.implicitWidth + 10
                                        implicitHeight: 18
                                        radius: Theme.radius
                                        color: studioWindow.isPlaying ? Theme.accent : Theme.cardAlt
                                        border.width: 1
                                        border.color: studioWindow.isPlaying ? Theme.accent : Theme.border

                                        Text {
                                            id: statePillTxt
                                            anchors.centerIn: parent
                                            text: studioWindow.isPlaying ? "LIVE" : "PAUSED"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                            font.letterSpacing: Theme.trackingNormal
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    color: Theme.border
                                }

                                // Track title, artist, album
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    Text {
                                        Layout.fillWidth: true
                                        text: (studioWindow.hasPlayer && studioWindow.player.trackTitle)
                                            ? studioWindow.player.trackTitle
                                            : "UNKNOWN TITLE"
                                        color: Theme.contrastOn(deckCard.color)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 16
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (studioWindow.hasPlayer && studioWindow.player.trackArtist)
                                            ? studioWindow.player.trackArtist
                                            : "UNKNOWN ARTIST"
                                        color: Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 11
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: (studioWindow.hasPlayer && studioWindow.player.trackAlbum)
                                            ? ("ALBUM // " + studioWindow.player.trackAlbum.toUpperCase())
                                            : ""
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        elide: Text.ElideRight
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                // Interactive timeline bar
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    RowLayout {
                                        Layout.fillWidth: true

                                        Text {
                                            text: studioWindow.fmt(studioWindow.pos)
                                            color: Theme.contrastOn(deckCard.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 9
                                            font.bold: true
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            text: studioWindow.fmt(studioWindow.length)
                                            color: Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        id: seekTrack
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 16
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 2
                                            width: Math.round((parent.width - 4) * studioWindow.progress)
                                            radius: Theme.radius
                                            color: studioWindow.headerAccent
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: studioWindow.hasPlayer && studioWindow.player.canSeek && studioWindow.length > 0
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: mouse => {
                                                const ratio = Math.max(0, Math.min(1, mouse.x / width));
                                                studioWindow.player.position = ratio * studioWindow.length;
                                            }
                                        }
                                    }
                                }

                                // Transport buttons row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    CtrlButton {
                                        glyph: "󰒮"
                                        usable: studioWindow.hasPlayer && studioWindow.player.canGoPrevious
                                        onClicked: studioWindow.player.previous()
                                    }

                                    CtrlButton {
                                        glyph: studioWindow.isPlaying ? "󰏤" : "󰐊"
                                        label: studioWindow.isPlaying ? "PAUSE" : "PLAY"
                                        btnWidth: 96
                                        filled: true
                                        usable: studioWindow.hasPlayer && studioWindow.player.canTogglePlaying
                                        onClicked: studioWindow.player.togglePlaying()
                                    }

                                    CtrlButton {
                                        glyph: "󰒭"
                                        usable: studioWindow.hasPlayer && studioWindow.player.canGoNext
                                        onClicked: studioWindow.player.next()
                                    }

                                    Item { Layout.fillWidth: true }
                                }
                            }
                        }
                    }
                }

                // Compact keybind footer matching AudioStudio
                Rectangle {
                    id: footerBg
                    Layout.fillWidth: true
                    implicitHeight: 26
                    color: Theme.bg

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: Theme.borderWidth
                        color: Theme.border
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14

                        Text {
                            text: "[SPACE] PLAY/PAUSE   [←/→] PREV/NEXT   [ESC] CLOSE"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingTight
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "MED-01 // MPRIS2"
                            color: studioWindow.headerAccent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingNormal
                        }
                    }
                }
            }
        }
    }
}
