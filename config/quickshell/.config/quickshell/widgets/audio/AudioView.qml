import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "../../services"
import "../common"

// Created Japanese kanban mosaic view for centralized PipeWire audio control
Item {
    id: root

    property string statusMsg: ""
    property real wavePhase: 0.0

    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property var defaultSource: Pipewire.defaultAudioSource

    function isInternalNode(node) {
        if (!node) return true;
        const n = String(node.name || "").toLowerCase();
        return n.indexOf("effect_input.") === 0
            || n.indexOf("effect_output.") === 0
            || n.indexOf("loopback.") === 0
            || n.indexOf("dummy-driver") !== -1
            || n.indexOf("freewheel-driver") !== -1
            || n.indexOf("midi-bridge") !== -1;
    }

    function isVirtualBus(node) {
        if (!node) return false;
        const n = String(node.name || "").toLowerCase();
        return n.indexOf("bus.") === 0;
    }

    function nodeLabel(node) {
        if (!node) return "NONE";
        const props = node.properties || {};
        return String(
            node.nickname
            || node.description
            || props["node.description"]
            || props["application.name"]
            || node.name
            || "AUDIO"
        );
    }

    function sinkBadge(node) {
        if (!node) return "OUT";
        const s = (String(node.name || "") + " " + String(node.description || "")).toLowerCase();
        if (s.indexOf("bluez") !== -1 || s.indexOf("bluetooth") !== -1) return "BT";
        if (s.indexOf("hdmi") !== -1 || s.indexOf("displayport") !== -1) return "HDMI";
        if (s.indexOf("headphone") !== -1 || s.indexOf("headset") !== -1) return "HDP";
        if (s.indexOf("usb") !== -1) return "USB";
        return "SPK";
    }

    readonly property var physicalSinks: {
        const list = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n || !n.isSink || n.isStream || !n.audio) continue;
            if (isInternalNode(n) || isVirtualBus(n)) continue;
            out.push(n);
        }
        return out;
    }

    readonly property var inputSources: {
        const list = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n || n.isSink || n.isStream || !n.audio) continue;
            if (isInternalNode(n) || isVirtualBus(n)) continue;
            const nName = String(n.name || "").toLowerCase();
            if (nName.indexOf(".monitor") !== -1) continue;
            out.push(n);
        }
        return out;
    }

    readonly property var streamBus: {
        const list = Pipewire.nodes ? Pipewire.nodes.values : [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (n && String(n.name || "").toLowerCase() === "bus.stream_share") return n;
        }
        return null;
    }

    readonly property var musicBus: {
        const list = Pipewire.nodes ? Pipewire.nodes.values : [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (n && String(n.name || "").toLowerCase() === "bus.music") return n;
        }
        return null;
    }

    readonly property var appStreams: {
        const list = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n || !n.isStream || !n.audio) continue;
            if (isInternalNode(n)) continue;
            const mc = String((n.properties && n.properties["media.class"]) || "").toLowerCase();
            if (mc.indexOf("input") !== -1) continue;
            out.push(n);
        }
        return out;
    }

    readonly property var trackedNodes: {
        const all = [];
        if (defaultSink) all.push(defaultSink);
        if (defaultSource) all.push(defaultSource);
        if (streamBus) all.push(streamBus);
        if (musicBus) all.push(musicBus);
        for (let i = 0; i < physicalSinks.length; i++) all.push(physicalSinks[i]);
        for (let j = 0; j < inputSources.length; j++) all.push(inputSources[j]);
        for (let k = 0; k < appStreams.length; k++) all.push(appStreams[k]);
        return all;
    }

    readonly property bool signalActive: !Audio.muted && Audio.volume > 0 && appStreams.length > 0
    readonly property int micVol: (defaultSource && defaultSource.audio)
        ? Math.round(Math.max(0, Math.min(1.0, defaultSource.audio.volume)) * 100)
        : 0
    readonly property bool micMuted: (defaultSource && defaultSource.audio) ? Boolean(defaultSource.audio.muted) : true
    readonly property bool rnnoiseActive: defaultSource !== null
        && String(defaultSource.name || "").toLowerCase().indexOf("rnnoise") !== -1

    function setMasterPercent(pct) {
        const clamped = Math.max(0, Math.min(100, Math.round(pct)));
        if (defaultSink && defaultSink.audio) {
            defaultSink.audio.volume = clamped / 100.0;
        }
        vuCanvas.requestPaint();
    }

    function toggleMicMute() {
        const home = Quickshell.env("HOME");
        Quickshell.execDetached([home + "/.local/bin/mic-toggle"]);
        statusMsg = "MIC TOGGLED";
    }

    function cycleMicSource() {
        const list = inputSources;
        if (!list || list.length <= 1) return;
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (defaultSource && list[i].id === defaultSource.id) {
                idx = (i + 1) % list.length;
                break;
            }
        }
        Pipewire.preferredDefaultAudioSource = list[idx];
        statusMsg = "MIC -> " + nodeLabel(list[idx]).toUpperCase();
    }

    function playTestTone() {
        Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/complete.oga"]);
        statusMsg = "TEST TONE SENT";
    }

    // Bind PipeWire audio properties for all visible nodes
    PwObjectTracker {
        objects: root.trackedNodes
    }

    // Animate VU spectrum only while window is visible and audio streams are active
    Timer {
        id: vuTimer
        interval: 48
        repeat: true
        running: root.visible && root.signalActive
        onTriggered: {
            root.wavePhase = (root.wavePhase + 0.24) % (Math.PI * 200);
            vuCanvas.requestPaint();
        }
    }

    Connections {
        target: Audio
        function onVolumeChanged() { vuCanvas.requestPaint(); }
        function onMutedChanged() { vuCanvas.requestPaint(); }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Master Deck + Physical Outputs
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 54
            spacing: 10

            // TILE AUD-01: Master Volume Deck & Reactive Spectrum VU
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 196
                Layout.maximumHeight: 196
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Audio.muted ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 26
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: a1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Audio.muted ? Theme.warn : Theme.accent

                                Text {
                                    id: a1Tag
                                    anchors.centerIn: parent
                                    text: "AUD-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "出力 // MASTER & SPECTRUM"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.signalActive
                                    ? ("STREAMS:" + String(root.appStreams.length).padStart(2, "0") + " // LIVE")
                                    : (Audio.muted ? "MUTED" : "IDLE // 48KHZ")
                                color: Audio.muted ? Theme.warn : (root.signalActive ? Theme.accent : Theme.sub)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 7

                        // Top readout: Big volume % + active sink + HankoStamp + Mute button
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: Audio.muted ? "MUTE" : (Audio.volume + "%")
                                color: Audio.muted ? Theme.warn : Theme.text
                                font.family: Theme.industrialFont || Theme.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: 28
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: root.nodeLabel(root.defaultSink).toUpperCase()
                                    color: Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 10
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: "ROUTE: " + root.sinkBadge(root.defaultSink)
                                        + "  ·  GAIN: " + (Audio.muted ? "-INF dB" : (Math.round((Audio.volume / 100.0 - 1.0) * 36) + " dB"))
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                            }

                            HankoStamp {
                                kanji: Audio.muted ? "消音" : "出力"
                                stampColor: Audio.muted ? Theme.warn : Theme.accent
                                stampSize: 26
                                vertical: false
                                stampRotation: -4
                            }

                            Rectangle {
                                implicitWidth: 54
                                implicitHeight: 26
                                radius: Theme.radius
                                color: muteBtnMouse.containsMouse
                                    ? Theme.text
                                    : (Audio.muted ? Theme.warn : Theme.card)
                                border.width: 1
                                border.color: Audio.muted ? Theme.warn : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: Audio.muted ? "UNMUTE" : "MUTE"
                                    color: (Audio.muted || muteBtnMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: muteBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Audio.toggleMute()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_1
                                    x: muteBtnMouse.pressed ? 2 : (muteBtnMouse.containsMouse ? -1 : 0)
                                    y: muteBtnMouse.pressed ? 2 : (muteBtnMouse.containsMouse ? -1 : 0)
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
                                    color: muteBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }

                        // 24-band reactive brutalist VU spectrum canvas
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.border
                            clip: true

                            Canvas {
                                id: vuCanvas
                                anchors.fill: parent
                                anchors.margins: 6
                                antialiasing: false

                                Connections {
                                    target: Theme
                                    function onAccentChanged() { vuCanvas.requestPaint(); }
                                    function onTextChanged() { vuCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const bands = 24;
                                    const gap = 3;
                                    const bw = Math.max(4, Math.floor((width - (gap * (bands - 1))) / bands));
                                    const totalW = (bw * bands) + (gap * (bands - 1));
                                    const startX = Math.floor((width - totalW) / 2);

                                    // Reference floor line
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.6).toString();
                                    ctx.lineWidth = 1;
                                    ctx.beginPath();
                                    ctx.moveTo(0, height - 1.5);
                                    ctx.lineTo(width, height - 1.5);
                                    ctx.stroke();

                                    const volScale = Audio.muted ? 0.0 : (Audio.volume / 100.0);
                                    const active = root.signalActive;
                                    const ph = root.wavePhase;

                                    for (let i = 0; i < bands; i++) {
                                        const bx = startX + i * (bw + gap);
                                        let level = 0.06;
                                        if (active) {
                                            const env = Math.sin(((i + 0.5) / bands) * Math.PI);
                                            const h1 = 0.5 + 0.5 * Math.sin(ph + i * 0.55);
                                            const h2 = 0.5 + 0.5 * Math.cos(ph * 1.45 - i * 0.82);
                                            level = Math.max(0.08, Math.min(1.0, (0.25 + 0.75 * (0.6 * h1 + 0.4 * h2) * (0.45 + 0.55 * env)) * volScale));
                                        } else if (!Audio.muted && Audio.volume > 0) {
                                            // Static gain contour when idle so bar still reflects master level
                                            level = ((i + 1) / bands <= volScale) ? 0.22 : 0.06;
                                        }

                                        const bh = Math.max(3, Math.round((height - 4) * level));
                                        const by = height - 2 - bh;

                                        let col = Theme.accent;
                                        if (Audio.muted) col = Theme.border;
                                        else if (level > 0.84) col = Theme.warn;
                                        else if (!active && (i + 1) / bands > volScale) col = Theme.border;

                                        ctx.fillStyle = col.toString();
                                        ctx.fillRect(bx, by, bw, bh);
                                    }
                                }
                            }
                        }

                        // Interactive 20-segment master fader + quick preset chips
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                id: masterFader
                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Theme.radius
                                color: Theme.card
                                border.width: 1
                                border.color: Audio.muted ? Theme.warn : Theme.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    spacing: 2

                                    Repeater {
                                        model: 20
                                        Rectangle {
                                            required property int index
                                            readonly property bool lit: !Audio.muted && index < Math.round(Audio.volume / 5)
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: Theme.radius
                                            color: lit ? Theme.accent : Theme.bg
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => root.setMasterPercent((mouse.x / width) * 100)
                                    onPositionChanged: mouse => {
                                        if (pressed) root.setMasterPercent((mouse.x / width) * 100);
                                    }
                                    onWheel: wheel => {
                                        if (wheel.angleDelta.y > 0) Audio.changeVolume(5);
                                        else if (wheel.angleDelta.y < 0) Audio.changeVolume(-5);
                                    }
                                }
                            }

                            Repeater {
                                model: [25, 50, 75, 100]
                                delegate: Rectangle {
                                    required property int modelData
                                    readonly property bool sel: !Audio.muted && Math.abs(Audio.volume - modelData) <= 2
                                    implicitWidth: 28
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: sel ? Theme.accent : (preMouse.containsMouse ? Theme.border : Theme.card)
                                    border.width: 1
                                    border.color: sel ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: sel ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: preMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.setMasterPercent(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE AUD-02: Physical Output Sinks selector
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 26
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: a2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: a2Tag
                                    anchors.centerIn: parent
                                    text: "AUD-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "機器 // OUTPUT DEVICES"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "[ " + String(root.physicalSinks.length).padStart(2, "0") + " ] SINKS"
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    ListView {
                        id: sinkList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 6
                        spacing: 5
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.physicalSinks

                        delegate: Rectangle {
                            id: sinkRow
                            required property var modelData
                            readonly property bool isDefault: root.defaultSink !== null && root.defaultSink.id === modelData.id
                            readonly property int sVol: modelData.audio ? Math.round(Math.max(0, Math.min(1.5, modelData.audio.volume)) * 100) : 0
                            readonly property bool sMuted: modelData.audio ? Boolean(modelData.audio.muted) : false

                            width: sinkList.width
                            height: 42
                            radius: Theme.radius
                            color: isDefault ? Theme.cardAlt : (sinkHover.containsMouse ? Theme.card : Theme.bg)
                            border.width: Theme.borderWidth
                            border.color: isDefault ? Theme.accent : Theme.border

                            Rectangle {
                                visible: sinkRow.isDefault
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: Theme.borderWidth
                                width: 3
                                color: Theme.accent
                            }

                            MouseArea {
                                id: sinkHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Pipewire.preferredDefaultAudioSink = sinkRow.modelData;
                                    root.statusMsg = "OUT -> " + root.sinkBadge(sinkRow.modelData);
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: sinkRow.isDefault ? 12 : 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Rectangle {
                                    implicitWidth: 34
                                    implicitHeight: 18
                                    radius: Theme.radius
                                    color: sinkRow.isDefault ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: sinkRow.isDefault ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.sinkBadge(sinkRow.modelData)
                                        color: sinkRow.isDefault ? Theme.contrastOn(parent.color) : Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.nodeLabel(sinkRow.modelData)
                                        color: sinkRow.isDefault ? Theme.accent : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: sinkRow.isDefault ? "ACTIVE DEFAULT OUTPUT" : "CLICK TO ROUTE OUTPUT"
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }

                                Text {
                                    text: sinkRow.sMuted ? "MUTE" : (sinkRow.sVol + "%")
                                    color: sinkRow.sMuted ? Theme.warn : (sinkRow.isDefault ? Theme.accent : Theme.sub)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Microphone (98px) + Virtual Buses (74px) + App Mixer (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 46
            spacing: 8

            // TILE AUD-03: Microphone & RNNoise Input Control
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 98
                Layout.maximumHeight: 98
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.micMuted ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: a3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: root.micMuted ? Theme.warn : Theme.accent

                                Text {
                                    id: a3Tag
                                    anchors.centerIn: parent
                                    text: "AUD-03"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "入力 // MICROPHONE"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                visible: root.rnnoiseActive
                                implicitWidth: rnLbl.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: rnLbl
                                    anchors.centerIn: parent
                                    text: "RNNOISE"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 7
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: root.nodeLabel(root.defaultSource).toUpperCase()
                                color: Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: root.micMuted ? "MUTED" : (root.micVol + "%")
                                color: root.micMuted ? Theme.warn : Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            // Mic gain interactive bar
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: Theme.card
                                border.width: 1
                                border.color: root.micMuted ? Theme.warn : Theme.border

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 2
                                    width: root.micMuted ? 0 : Math.round((parent.width - 4) * (root.micVol / 100.0))
                                    color: Theme.accent
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => {
                                        if (root.defaultSource && root.defaultSource.audio) {
                                            root.defaultSource.audio.volume = Math.max(0, Math.min(1.0, mouse.x / width));
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (pressed && root.defaultSource && root.defaultSource.audio) {
                                            root.defaultSource.audio.volume = Math.max(0, Math.min(1.0, mouse.x / width));
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                implicitWidth: 50
                                implicitHeight: 22
                                radius: Theme.radius
                                color: micMuteMouse.containsMouse
                                    ? Theme.text
                                    : (root.micMuted ? Theme.warn : Theme.card)
                                border.width: 1
                                border.color: root.micMuted ? Theme.warn : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.micMuted ? "LIVE" : "MUTE"
                                    color: (root.micMuted || micMuteMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: micMuteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleMicMute()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: micMuteMouse.pressed ? 2 : (micMuteMouse.containsMouse ? -1 : 0)
                                    y: micMuteMouse.pressed ? 2 : (micMuteMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_2.x
                                    y: 2 - tactileTx_2.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: micMuteMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                visible: root.inputSources.length > 1
                                implicitWidth: 42
                                implicitHeight: 22
                                radius: Theme.radius
                                color: nextMicMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "NEXT"
                                    color: nextMicMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: nextMicMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.cycleMicSource()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_3
                                    x: nextMicMouse.pressed ? 2 : (nextMicMouse.containsMouse ? -1 : 0)
                                    y: nextMicMouse.pressed ? 2 : (nextMicMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_3.x
                                    y: 2 - tactileTx_3.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: nextMicMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC AUD-04: Virtual Buses (Stream-Share + Music-Bus) locked to 74px
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                Layout.minimumHeight: 74
                Layout.maximumHeight: 74
                Layout.fillHeight: false
                spacing: 8

                Repeater {
                    model: [
                        { code: "AUD-04A", jp: "配信", label: "STREAM BUS", node: root.streamBus },
                        { code: "AUD-04B", jp: "音楽", label: "MUSIC BUS",  node: root.musicBus  }
                    ]

                    delegate: Rectangle {
                        id: busTile
                        required property var modelData
                        readonly property var busNode: modelData.node
                        readonly property bool hasBus: busNode !== null && busNode.audio !== null
                        readonly property int busVol: hasBus ? Math.round(Math.max(0, Math.min(1.0, busNode.audio.volume)) * 100) : 0
                        readonly property bool busMuted: hasBus ? Boolean(busNode.audio.muted) : true

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: Theme.bg
                        border.width: Theme.borderWidth
                        border.color: (hasBus && busMuted) ? Theme.warn : Theme.border

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 5

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: busTile.modelData.code + " // " + busTile.modelData.jp
                                    color: busTile.hasBus ? Theme.accent : Theme.muted
                                    font.family: Theme.cjkFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: !busTile.hasBus ? "OFF" : (busTile.busMuted ? "MUTE" : (busTile.busVol + "%"))
                                    color: !busTile.hasBus ? Theme.muted : (busTile.busMuted ? Theme.warn : Theme.text)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 2
                                        width: (!busTile.hasBus || busTile.busMuted) ? 0 : Math.round((parent.width - 4) * (busTile.busVol / 100.0))
                                        color: Theme.accent
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: busTile.modelData.label
                                        // Switch text contrast when accent fill covers center of bar
                                        color: (busTile.hasBus && !busTile.busMuted && busTile.busVol >= 50)
                                            ? Theme.contrastOn(Theme.accent)
                                            : Theme.contrastOn(Theme.card)
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true

                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: busTile.hasBus
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: mouse => {
                                            busTile.busNode.audio.volume = Math.max(0, Math.min(1.0, mouse.x / width));
                                        }
                                        onPositionChanged: mouse => {
                                            if (pressed) busTile.busNode.audio.volume = Math.max(0, Math.min(1.0, mouse.x / width));
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: 24
                                    Layout.fillHeight: true
                                    radius: Theme.radius
                                    color: (busTile.hasBus && busTile.busMuted) ? Theme.warn : Theme.card
                                    border.width: 1
                                    border.color: (busTile.hasBus && busTile.busMuted) ? Theme.warn : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: busTile.busMuted ? "󰝟" : ""
                                        color: (busTile.hasBus && busTile.busMuted) ? Theme.contrastOn(parent.color) : (busTile.hasBus ? Theme.text : Theme.muted)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: busTile.hasBus
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: busTile.busNode.audio.muted = !busTile.busNode.audio.muted
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE AUD-05: Per-App Playback Mixer & Audio Utility Strip
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: a5Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: a5Tag
                                    anchors.centerIn: parent
                                    text: "AUD-05"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "混合 // APP MIXER"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.statusMsg !== ""
                                    ? root.statusMsg
                                    : ("[ " + String(root.appStreams.length).padStart(2, "0") + " ] ACTIVE")
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.maximumWidth: 130
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 6

                        // Empty state when no playback streams are running
                        Item {
                            visible: root.appStreams.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "󰝛"
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 20
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "NO ACTIVE PLAYBACK STREAMS"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }

                        // Active streams list with draggable volume bars
                        ListView {
                            id: appList
                            visible: root.appStreams.length > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 5
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.appStreams

                            delegate: Rectangle {
                                id: appRow
                                required property var modelData
                                readonly property int aVol: modelData.audio ? Math.round(Math.max(0, Math.min(1.0, modelData.audio.volume)) * 100) : 0
                                readonly property bool aMuted: modelData.audio ? Boolean(modelData.audio.muted) : false

                                width: appList.width
                                height: 34
                                radius: Theme.radius
                                color: Theme.card
                                border.width: 1
                                border.color: aMuted ? Theme.warn : Theme.border
                                clip: true

                                // Proportional volume background fill
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 1
                                    width: appRow.aMuted ? 0 : Math.round((parent.width - 2) * (appRow.aVol / 100.0))
                                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.rightMargin: 32
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => {
                                        if (appRow.modelData.audio) {
                                            appRow.modelData.audio.volume = Math.max(0, Math.min(1.0, mouse.x / width));
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (pressed && appRow.modelData.audio) {
                                            appRow.modelData.audio.volume = Math.max(0, Math.min(1.0, mouse.x / width));
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.nodeLabel(appRow.modelData).toUpperCase()
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: appRow.aMuted ? "MUTE" : (appRow.aVol + "%")
                                        color: appRow.aMuted ? Theme.warn : Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }

                                    Rectangle {
                                        implicitWidth: 22
                                        implicitHeight: 22
                                        radius: Theme.radius
                                        color: appRow.aMuted ? Theme.warn : Theme.bg
                                        border.width: 1
                                        border.color: appRow.aMuted ? Theme.warn : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: appRow.aMuted ? "󰝟" : ""
                                            color: appRow.aMuted ? Theme.contrastOn(parent.color) : Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (appRow.modelData.audio) {
                                                    appRow.modelData.audio.muted = !appRow.modelData.audio.muted;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Bottom quick actions strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: testMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "TEST TONE"
                                    color: testMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: testMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.playTestTone()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_4
                                    x: testMouse.pressed ? 2 : (testMouse.containsMouse ? -1 : 0)
                                    y: testMouse.pressed ? 2 : (testMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_4.x
                                    y: 2 - tactileTx_4.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: testMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: syncMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "SYNC MIC LED"
                                    color: syncMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: syncMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/mic-toggle", "--sync"]);
                                        root.statusMsg = "MIC LED SYNCED";
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_5
                                    x: syncMouse.pressed ? 2 : (syncMouse.containsMouse ? -1 : 0)
                                    y: syncMouse.pressed ? 2 : (syncMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_5.x
                                    y: 2 - tactileTx_5.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: syncMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: mixMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "TUI MIXER"
                                    color: mixMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: mixMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Audio.closeStudio();
                                        Audio.openMixer();
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_6
                                    x: mixMouse.pressed ? 2 : (mixMouse.containsMouse ? -1 : 0)
                                    y: mixMouse.pressed ? 2 : (mixMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_6.x
                                    y: 2 - tactileTx_6.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: mixMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }
        }
    }
}
