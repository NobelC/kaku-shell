import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../services"
PanelWindow {
    id: osdWindow

    anchors {
        bottom: true
    }
    margins {
        bottom: 0
    }

    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 3
    readonly property int cardHeight: 40
    readonly property real cardWidth: isBarMode ? 248 : Math.min(380, Math.max(220, contentRow.implicitWidth + 28))

    implicitWidth: cardWidth + (shadowSize * 2)
    implicitHeight: cardHeight
    color: "transparent"
    visible: isShown || cardWrapper.height > 0.5
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"

    property string mode: "audio" // "audio" | "audio-device" | "brightness" | "capslock" | "layout" | "privacy"
    property bool isShown: false
    property string deviceSwitchName: ""
    property string deviceSwitchIcon: "󰓃"

    readonly property bool isBarMode: mode === "audio" || mode === "brightness"
    readonly property bool isDeviceMode: mode === "audio-device"
    readonly property int currentValue: mode === "audio" ? Audio.volume : Brightness.brightness
    readonly property bool isMuted: mode === "audio" && Audio.muted
    readonly property int totalSegments: 10
    readonly property int litSegments: isMuted ? 0 : Math.max(0, Math.min(totalSegments, Math.round(currentValue / 10)))

    function osdIcon() {
        if (mode === "audio-device") return deviceSwitchIcon;
        if (mode === "layout") return "󰌌";
        if (mode === "capslock") return "󰪛";
        if (mode === "privacy") return Privacy.active ? "󰈉" : "󰒘";
        if (mode === "brightness") {
            if (Brightness.brightness < 35) return "󰃞";
            if (Brightness.brightness < 70) return "󰃟";
            return "󰃠";
        }
        if (Audio.muted || Audio.volume === 0) return "󰝟";
        if (Audio.volume < 35) return "";
        if (Audio.volume < 70) return "";
        return "";
    }

    function osdJpTag() {
        if (mode === "audio-device") return "出力";
        if (mode === "brightness") return "輝度";
        if (mode === "layout") return "言語";
        if (mode === "capslock") return "固定";
        if (mode === "privacy") return "保護";
        return "音量";
    }

    function osdAccentColor() {
        if (mode === "audio-device") return Theme.accent;
        if (mode === "layout") {
            return Niri.keyboardLayoutCode === "ES" ? Theme.highlight : Theme.accentSoft;
        }
        if (mode === "capslock") {
            return CapsLock.active ? Theme.warn : Theme.sub;
        }
        if (mode === "privacy") {
            return Privacy.active ? Theme.warn : Theme.accentSoft;
        }
        if (mode === "brightness") return Theme.highlight;
        if (Audio.muted) return Theme.warn;
        return Theme.accent;
    }

    function osdLabelText() {
        if (mode === "audio-device") return deviceSwitchName.toUpperCase();
        if (mode === "layout") {
            return Niri.keyboardLayoutCode === "ES" ? "LAY-01 // ES LATAM" : "LAY-02 // EN US";
        }
        if (mode === "capslock") {
            return CapsLock.active ? "KBD-01 // CAPS ON" : "KBD-00 // CAPS OFF";
        }
        if (mode === "privacy") {
            return Privacy.active ? "PRV-01 // PRIVACY ON" : "PRV-00 // PRIVACY OFF";
        }
        return osdWindow.isMuted ? "MUTE" : (String(osdWindow.currentValue).padStart(2, "0") + "%");
    }

    function showOsd(newMode, durationMs) {
        osdWindow.mode = newMode;
        osdWindow.isShown = true;
        hideTimer.interval = durationMs || 1400;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer
        interval: 1400
        onTriggered: osdWindow.isShown = false
    }

    Connections {
        target: Audio
        function onOsdTriggered() {
            osdWindow.showOsd("audio", 1400);
        }
        function onSinkSwitched(deviceName, deviceIcon) {
            osdWindow.deviceSwitchName = deviceName;
            osdWindow.deviceSwitchIcon = deviceIcon;
            osdWindow.showOsd("audio-device", 1900);
        }
    }

    Connections {
        target: Privacy
        function onOsdTriggered() { osdWindow.showOsd("privacy", 1700); }
    }

    Connections {
        target: Brightness
        function onOsdTriggered() { osdWindow.showOsd("brightness", 1400); }
    }

    Connections {
        target: CapsLock
        function onOsdTriggered() { osdWindow.showOsd("capslock", 1400); }
    }

    Connections {
        target: Niri
        function onKeyboardLayoutOsdTriggered() { osdWindow.showOsd("layout", 1400); }
    }

    TextMetrics {
        id: labelMetrics
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.bold: true
        text: osdWindow.osdLabelText()
    }

    Item {
        id: cardWrapper
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: osdWindow.isShown ? osdWindow.cardHeight : 0
        clip: true

        Behavior on height {
            NumberAnimation {
                duration: osdWindow.isShown ? Theme.animMedium : Theme.animFast
                easing.type: osdWindow.isShown ? Theme.easeOut : Theme.easeIn
            }
        }

        function syncOsdSeam() {
            if (osdWindow.isShown || height > 0.5) {
                Niri.activeOsdScreen = (osdWindow.screen && osdWindow.screen.name) ? osdWindow.screen.name : "";
                Niri.activeOsdWidth = Math.max(0, osdWindow.cardWidth - (Theme.borderWidth * 2));
            } else {
                Niri.activeOsdWidth = 0;
                Niri.activeOsdScreen = "";
            }
        }

        onHeightChanged: syncOsdSeam()
        Connections {
            target: osdWindow
            function onCardWidthChanged() { cardWrapper.syncOsdSeam(); }
            function onIsShownChanged() { cardWrapper.syncOsdSeam(); }
        }

        // Right-side hard offset shadow lowered vertically and flush with bottom edge
        Rectangle {
            x: osdWindow.shadowSize * 2
            y: osdWindow.shadowSize
            width: osdWindow.cardWidth
            height: Math.max(0, osdWindow.cardHeight - osdWindow.shadowSize)
            radius: Theme.radius
            color: osdWindow.osdAccentColor()

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Main card body without bottom border so it merges with the screen frame
        Rectangle {
            id: card
            x: osdWindow.shadowSize
            y: 0
            width: osdWindow.cardWidth
            height: osdWindow.cardHeight
            radius: Theme.radius
            color: Theme.card
            clip: true

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            // Top border
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Theme.borderWidth
                color: Theme.text
            }

            // Left border
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Theme.borderWidth
                color: Theme.text
            }

            // Right border
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Theme.borderWidth
                color: Theme.text
            }

            Row {
                id: contentRow
                anchors.centerIn: parent
                spacing: 10

                // Inverted mode badge with fixed width in bar mode
                Rectangle {
                    id: surfBg_1
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: osdWindow.isBarMode ? 52 : (badgeRow.implicitWidth + 12)
                    implicitHeight: 24
                    radius: Theme.radius
                    color: osdWindow.osdAccentColor()

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Row {
                        id: badgeRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: osdWindow.osdIcon()
                            color: Theme.contrastOn(surfBg_1.color)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: osdWindow.osdJpTag()
                            color: Theme.contrastOn(surfBg_1.color)
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                // 10-segment level bar (volume / brightness)
                Row {
                    visible: osdWindow.isBarMode
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Repeater {
                        model: osdWindow.totalSegments

                        Rectangle {
                            required property int index
                            width: 8
                            height: 14
                            radius: Theme.radius
                            color: index < osdWindow.litSegments
                                ? osdWindow.osdAccentColor()
                                : Theme.cardAlt

                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        }
                    }
                }

                // Value or state label
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: osdWindow.isBarMode ? 36 : Math.min(Math.ceil(labelMetrics.advanceWidth) + 8, 230)
                    horizontalAlignment: osdWindow.isBarMode ? Text.AlignRight : Text.AlignLeft
                    elide: Text.ElideRight
                    text: osdWindow.osdLabelText()
                    color: Theme.contrastOn(card.color)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: osdWindow.isBarMode ? 0.4 : 1.0
                }
            }
        }
    }
}
