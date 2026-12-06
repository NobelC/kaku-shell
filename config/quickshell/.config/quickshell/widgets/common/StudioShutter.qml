import QtQuick
import "../../services"

// Mechanical CRT shutter container (3px horizontal beam -> vertical expand + shockwave)
Item {
    id: shutter
    anchors.fill: parent

    property bool isOpen: false
    property real panelWidth: 880
    property real panelHeight: 540
    property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    property color accentColor: Theme.accent
    property color borderColor: Theme.text

    default property alias body: contentHost.data

    signal dismissRequested()
    signal closeFinished()

    property real lineProgress: 0.0
    property real expandProgress: 0.0
    property real contentOpacity: 0.0
    property real backdropOpacity: 0.0
    property bool isClosing: false

    readonly property real animatedWidth: Math.max(4, panelWidth * lineProgress)
    readonly property real animatedHeight: 3 + ((panelHeight - 3) * expandProgress)

    function startOpenAnim() {
        closeAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        shockwaveFrame.scale = 1.0;
        isClosing = false;
        lineProgress = 0.0;
        expandProgress = 0.0;
        contentOpacity = 0.0;
        backdropOpacity = 0.0;
        openAnim.restart();
    }

    function startCloseAnim() {
        if (isClosing) return;
        openAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        isClosing = true;
        closeAnim.restart();
    }

    onIsOpenChanged: {
        if (isOpen) startOpenAnim();
        else startCloseAnim();
    }

    Component.onCompleted: {
        if (isOpen) startOpenAnim();
    }

    SequentialAnimation {
        id: openAnim

        // Phase 1: horizontal 3px beam flashes across center
        ParallelAnimation {
            NumberAnimation { target: shutter; property: "lineProgress"; from: 0.0; to: 1.0; duration: 55; easing.type: Easing.OutExpo }
            NumberAnimation { target: shutter; property: "backdropOpacity"; from: 0.0; to: 0.45; duration: 55; easing.type: Easing.OutCubic }
        }

        ScriptAction { script: shockwaveAnim.restart() }

        // Phase 2: vertical shutter expansion and content reveal
        ParallelAnimation {
            NumberAnimation { target: shutter; property: "expandProgress"; from: 0.0; to: 1.0; duration: 130; easing.type: Easing.OutExpo }
            NumberAnimation { target: shutter; property: "backdropOpacity"; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 35 }
                NumberAnimation { target: shutter; property: "contentOpacity"; from: 0.0; to: 1.0; duration: 95; easing.type: Easing.OutCubic }
            }
        }
    }

    SequentialAnimation {
        id: closeAnim

        // Phase 1: hide content and snap vertically back to 3px beam
        ParallelAnimation {
            NumberAnimation { target: shutter; property: "contentOpacity"; to: 0.0; duration: 45; easing.type: Easing.InCubic }
            NumberAnimation { target: shutter; property: "expandProgress"; to: 0.0; duration: 95; easing.type: Easing.InExpo }
            NumberAnimation { target: shutter; property: "backdropOpacity"; to: 0.35; duration: 95; easing.type: Easing.InCubic }
        }

        // Phase 2: collapse horizontal beam to center
        ParallelAnimation {
            NumberAnimation { target: shutter; property: "lineProgress"; to: 0.0; duration: 45; easing.type: Easing.InCubic }
            NumberAnimation { target: shutter; property: "backdropOpacity"; to: 0.0; duration: 45; easing.type: Easing.InCubic }
        }

        onFinished: shutter.closeFinished()
    }

    // Scrim backdrop with click-outside dismiss
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.48 * shutter.backdropOpacity)

        MouseArea {
            anchors.fill: parent
            enabled: shutter.isOpen
            onClicked: shutter.dismissRequested()
        }
    }

    // Perimeter shockwave frame triggered on Phase 2 expansion
    Rectangle {
        id: shockwaveFrame
        width: shutter.panelWidth
        height: shutter.panelHeight
        anchors.centerIn: parent
        radius: Theme.radius
        color: "transparent"
        border.width: Theme.borderWidth
        border.color: shutter.accentColor
        opacity: 0.0
        scale: 1.0
        visible: opacity > 0.01

        ParallelAnimation {
            id: shockwaveAnim
            NumberAnimation { target: shockwaveFrame; property: "scale"; from: 0.94; to: 1.05; duration: 190; easing.type: Easing.OutExpo }
            NumberAnimation { target: shockwaveFrame; property: "opacity"; from: 0.85; to: 0.0; duration: 190; easing.type: Easing.OutCubic }
        }
    }

    // Animated panel container
    Item {
        id: panelWrap
        width: shutter.animatedWidth
        height: shutter.animatedHeight
        anchors.centerIn: parent
        visible: shutter.lineProgress > 0.01

        // Hard offset shadow revealed during vertical expansion
        Rectangle {
            x: shutter.shadowSize
            y: shutter.shadowSize
            width: parent.width
            height: parent.height
            radius: Theme.radius
            color: shutter.accentColor
            opacity: shutter.expandProgress

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Main brutalist container
        Rectangle {
            id: panelBody
            anchors.fill: parent
            radius: Theme.radius
            color: shutter.expandProgress < 0.08 ? shutter.accentColor : Theme.bg
            border.width: shutter.expandProgress < 0.08 ? 0 : Theme.borderWidth
            border.color: shutter.borderColor
            clip: true

            MouseArea { anchors.fill: parent }

            // Fixed-size host to prevent layout reflow while expanding
            Item {
                id: contentHost
                anchors.centerIn: parent
                width: shutter.panelWidth - (Theme.borderWidth * 2)
                height: shutter.panelHeight - (Theme.borderWidth * 2)
                opacity: shutter.contentOpacity
                visible: shutter.contentOpacity > 0.01
            }
        }
    }
}
