import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../services"
import "../common"

// Unified 880x540 WallpaperStudio modal with two-phase rising square and trail animation
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Wallpaper.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: Wallpaper.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-wallpaper"
    WlrLayershell.keyboardFocus: Wallpaper.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Two-phase spawn animation state
    property real riseProgress: 0.0
    property real expandProgress: 0.0
    property real contentOpacity: 0.0
    property real trailStrength: 0.0
    property bool isClosing: false

    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real squareSize: 28
    readonly property real panelWidth: width > 0 ? Math.min(880, Math.max(580, width - 80)) : 880
    readonly property real panelHeight: height > 0 ? Math.min(540, Math.max(440, height - 96)) : 540
    readonly property real startCenterY: (height > 0 ? height : 768) + squareSize
    readonly property real targetCenterY: (height > 0 ? height : 768) / 2
    readonly property real animatedWidth: squareSize + ((panelWidth - squareSize) * expandProgress)
    readonly property real animatedHeight: squareSize + ((panelHeight - squareSize) * expandProgress)
    readonly property real currentCenterY: startCenterY + ((targetCenterY - startCenterY) * riseProgress)
    readonly property color headerAccent: wpView.previewAccent

    function startOpenAnim() {
        closeAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        shockwaveFrame.scale = 1.0;
        isClosing = false;
        riseProgress = 0.0;
        expandProgress = 0.0;
        contentOpacity = 0.0;
        trailStrength = 0.0;
        openAnim.restart();
        keyScope.forceActiveFocus();
    }

    function startCloseAnim() {
        if (isClosing) return;
        openAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        SpawnFX.release();
        isClosing = true;
        closeAnim.restart();
    }

    SequentialAnimation {
        id: openAnim

        // Phase 1: square rises spinning with 6-ghost trail
        ParallelAnimation {
            NumberAnimation {
                target: studioWindow
                property: "riseProgress"
                from: 0.0
                to: 1.0
                duration: 210
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                NumberAnimation { target: studioWindow; property: "trailStrength"; from: 0.0; to: 1.0; duration: 50 }
                PauseAnimation { duration: 110 }
                NumberAnimation { target: studioWindow; property: "trailStrength"; to: 0.0; duration: 50 }
            }
        }

        ScriptAction { script: { SpawnFX.trigger(); shockwaveAnim.restart(); } }

        // Phase 2: expand to full modal and fade in content
        ParallelAnimation {
            NumberAnimation {
                target: studioWindow
                property: "expandProgress"
                from: 0.0
                to: 1.0
                duration: 180
                easing.type: Easing.OutExpo
            }
            SequentialAnimation {
                PauseAnimation { duration: 55 }
                NumberAnimation {
                    target: studioWindow
                    property: "contentOpacity"
                    from: 0.0
                    to: 1.0
                    duration: 115
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closeAnim

        // Phase 1: hide content and collapse back to center square
        ParallelAnimation {
            NumberAnimation { target: studioWindow; property: "contentOpacity"; to: 0.0; duration: 60; easing.type: Easing.InCubic }
            NumberAnimation { target: studioWindow; property: "expandProgress"; to: 0.0; duration: 110; easing.type: Easing.InCubic }
        }

        // Phase 2: fall down spinning with trail
        ParallelAnimation {
            NumberAnimation { target: studioWindow; property: "riseProgress"; to: 0.0; duration: 135; easing.type: Easing.InCubic }
            SequentialAnimation {
                NumberAnimation { target: studioWindow; property: "trailStrength"; to: 0.85; duration: 30 }
                PauseAnimation { duration: 65 }
                NumberAnimation { target: studioWindow; property: "trailStrength"; to: 0.0; duration: 40 }
            }
        }

        onFinished: Wallpaper.finishClose()
    }

    Component.onCompleted: {
        if (Wallpaper.studioOpen) {
            startOpenAnim();
        }
    }

    Component.onDestruction: {
        if (SpawnFX.active) SpawnFX.release();
    }

    Connections {
        target: Wallpaper
        function onStudioOpenChanged() {
            if (Wallpaper.studioOpen) {
                studioWindow.startOpenAnim();
            } else {
                studioWindow.startCloseAnim();
            }
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: Wallpaper.studioOpen

        Keys.onPressed: event => {
            if (wpView.searchActive) return;
            if (event.key === Qt.Key_Escape) {
                if (wpView.searchQuery !== "") {
                    wpView.clearSearch();
                } else {
                    Wallpaper.closeStudio();
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Slash) {
                wpView.focusSearch();
                event.accepted = true;
            } else if (event.key === Qt.Key_F) {
                wpView.toggleCurrentFavorite();
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                wpView.step(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                wpView.step(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                wpView.applyCurrent();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                wpView.pickRandom();
                event.accepted = true;
            } else if (event.key === Qt.Key_1) {
                wpView.setColorIndex(0);
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                wpView.setColorIndex(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_3) {
                wpView.setColorIndex(2);
                event.accepted = true;
            } else if (event.key === Qt.Key_4) {
                wpView.setColorIndex(3);
                event.accepted = true;
            }
        }

        // Click-outside dismiss area (background dim handled by SpawnFX)
        MouseArea {
            anchors.fill: parent
            enabled: Wallpaper.studioOpen
            onClicked: Wallpaper.closeStudio()
        }

        // Rotating 6-square ghost trail
        Repeater {
            model: 6

            delegate: Rectangle {
                required property int index
                readonly property real lag: (index + 1) * 0.085
                readonly property real trailP: studioWindow.isClosing
                    ? Math.min(1.0, studioWindow.riseProgress + lag)
                    : Math.max(0.0, studioWindow.riseProgress - lag)
                readonly property real ghostSize: studioWindow.squareSize * (1.0 - (index * 0.10))

                width: ghostSize
                height: ghostSize
                x: (studioWindow.width - width) / 2
                y: studioWindow.startCenterY + ((studioWindow.targetCenterY - studioWindow.startCenterY) * trailP) - (height / 2)
                rotation: trailP * 360
                radius: Theme.radius
                color: (index % 2 === 0) ? studioWindow.headerAccent : "transparent"
                border.width: Theme.borderWidth
                border.color: studioWindow.headerAccent
                opacity: studioWindow.trailStrength * Math.max(0.08, 0.58 - (index * 0.085))
                visible: studioWindow.trailStrength > 0.01 && trailP > 0.01 && trailP < 0.995
                antialiasing: true
            }
        }

        // Perimeter shockwave frame triggered on Phase 2 expansion
        Rectangle {
            id: shockwaveFrame
            width: studioWindow.panelWidth
            height: studioWindow.panelHeight
            x: (studioWindow.width - width) / 2
            y: studioWindow.targetCenterY - (height / 2)
            radius: Theme.radius
            color: "transparent"
            border.width: Theme.borderWidth
            border.color: studioWindow.headerAccent
            opacity: 0.0
            scale: 1.0
            visible: opacity > 0.01

            ParallelAnimation {
                id: shockwaveAnim
                NumberAnimation { target: shockwaveFrame; property: "scale"; from: 0.88; to: 1.08; duration: 220; easing.type: Easing.OutExpo }
                NumberAnimation { target: shockwaveFrame; property: "opacity"; from: 0.85; to: 0.0; duration: 220; easing.type: Easing.OutCubic }
            }
        }

        // Main animated panel container (28x28 square expanding to full modal)
        Item {
            id: panelWrap
            width: studioWindow.animatedWidth
            height: studioWindow.animatedHeight
            x: (studioWindow.width - width) / 2
            y: studioWindow.currentCenterY - (height / 2)
            rotation: studioWindow.riseProgress * 360

            // Hard offset shadow revealed during expansion
            Rectangle {
                x: studioWindow.shadowSize
                y: studioWindow.shadowSize
                width: parent.width
                height: parent.height
                radius: Theme.radius
                color: studioWindow.headerAccent
                opacity: studioWindow.expandProgress

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }

            // Main brutalist container
            Rectangle {
                id: panelBody
                anchors.fill: parent
                radius: Theme.radius
                color: studioWindow.expandProgress < 0.12 ? studioWindow.headerAccent : Theme.bg
                border.width: Theme.borderWidth
                border.color: studioWindow.expandProgress < 0.12 ? studioWindow.headerAccent : Theme.text
                clip: true

                MouseArea { anchors.fill: parent }

                // Fixed-size content host to prevent layout reflow while expanding
                Item {
                    anchors.centerIn: parent
                    width: studioWindow.panelWidth - (Theme.borderWidth * 2)
                    height: studioWindow.panelHeight - (Theme.borderWidth * 2)
                    opacity: studioWindow.contentOpacity
                    visible: studioWindow.contentOpacity > 0.01

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Flush top header banner
                        Rectangle {
                            id: surfBg_1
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
                                        text: "WLP-01"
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
                                        text: "壁紙 // WALLPAPER STUDIO"
                                        color: Theme.contrastOn(surfBg_1.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 13
                                        font.bold: true
                                        font.capitalization: Font.AllUppercase
                                        font.letterSpacing: Theme.trackingWide
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: wpView.currentItem
                                            ? (wpView.currentItem.name.toUpperCase() + " // MATUGEN PREVIEW")
                                            : "AWWW · MATUGEN THEME ENGINE"
                                        color: Theme.contrastOn(surfBg_1.color)
                                        opacity: 0.85
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                        font.letterSpacing: Theme.trackingTight
                                        elide: Text.ElideRight
                                    }
                                }

                                // Status kanji tag
                                Rectangle {
                                    implicitWidth: statusKanji.implicitWidth + 12
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: Theme.bg
                                    border.width: 1
                                    border.color: Theme.bg

                                    Text {
                                        id: statusKanji
                                        anchors.centerIn: parent
                                        text: wpView.isCurrentActive ? "適用" : "壁紙"
                                        color: studioWindow.headerAccent
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                // Close button
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: Theme.radius
                                    color: closeHover.containsMouse ? Theme.text : Theme.bg
                                    border.width: 1
                                    border.color: Theme.bg

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        color: closeHover.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: closeHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Wallpaper.closeStudio()
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_1
                                        x: closeHover.pressed ? 2 : (closeHover.containsMouse ? -1 : 0)
                                        y: closeHover.pressed ? 2 : (closeHover.containsMouse ? -1 : 0)
                                        Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                        Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    }
                                    Rectangle {
                                        z: -1
                                        x: 2 - tactileTx_1.x
                                        y: 2 - tactileTx_1.y
                                        width: parent.width
                                        height: parent.height
                                        radius: parent.radius
                                        color: closeHover.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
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

                        // Main WallpaperView kanban body
                        WallpaperView {
                            id: wpView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                        }

                        // Compact keybind footer
                        Rectangle {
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
                                    text: "[/] SEARCH   [F] FAV   [1-4] SEED   [R] RANDOM   [↵] APPLY   [ESC] CLOSE"
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingTight
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "WLP-01 // AWWW + MATUGEN"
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
    }
}
