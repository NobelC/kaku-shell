import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../services"
import "../common"

// Dedicated Night Light studio modal (NLT-01)
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: NightLight.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: NightLight.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-nightlight-studio"
    WlrLayershell.keyboardFocus: NightLight.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(720, Math.max(540, width - 80)) : 720
    readonly property real panelHeight: height > 0 ? Math.min(476, Math.max(410, height - 96)) : 476
    readonly property color headerAccent: NightLight.mode === "off"
        ? Theme.accentSoft
        : (NightLight.mode === "on" ? Theme.highlight : Theme.accent)

    readonly property int minTemp: 3000
    readonly property int maxTemp: 6000
    readonly property real tempRatio: Math.max(0.0, Math.min(1.0, (NightLight.temp - minTemp) / (maxTemp - minTemp)))

    readonly property color swatchColor: {
        // Warm amber (3000K) to crisp neutral white (6000K)
        const r = 1.0;
        const g = 0.62 + (0.34 * tempRatio);
        const b = 0.28 + (0.66 * tempRatio);
        return Qt.rgba(r, g, b, 1.0);
    }

    function setFromRatio(ratio) {
        const clamped = Math.max(0.0, Math.min(1.0, ratio));
        const raw = minTemp + clamped * (maxTemp - minTemp);
        const snapped = Math.round(raw / 250) * 250;
        NightLight.setTemp(snapped);
    }

    function setBrightnessFromRatio(ratio) {
        const clamped = Math.max(0.05, Math.min(1.0, ratio));
        const snapped = Math.max(5, Math.min(100, Math.round((clamped * 100) / 5) * 5));
        Brightness.setPercent(snapped);
    }

    function brightnessGlyph() {
        if (Brightness.brightness < 35) return "󰃞";
        if (Brightness.brightness < 70) return "󰃟";
        return "󰃠";
    }

    Component.onCompleted: {
        if (NightLight.studioOpen) keyScope.forceActiveFocus();
    }

    Connections {
        target: NightLight
        function onStudioOpenChanged() {
            if (NightLight.studioOpen) keyScope.forceActiveFocus();
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: NightLight.studioOpen

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                NightLight.closeStudio();
                event.accepted = true;
            } else if (event.key === Qt.Key_1) {
                NightLight.setMode("off");
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                NightLight.setMode("auto");
                event.accepted = true;
            } else if (event.key === Qt.Key_3) {
                NightLight.setMode("on");
                event.accepted = true;
            } else if (event.key === Qt.Key_Space) {
                NightLight.cycleMode();
                event.accepted = true;
            } else if (event.key === Qt.Key_Left) {
                NightLight.stepTemp(-250);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right) {
                NightLight.stepTemp(250);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                Brightness.step(-5);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                Brightness.step(5);
                event.accepted = true;
            }
        }

        StudioShutter {
            isOpen: NightLight.studioOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: studioWindow.headerAccent
            onDismissRequested: NightLight.closeStudio()
            onCloseFinished: NightLight.finishClose()

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Flush top header banner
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
                                text: "NLT-01"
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
                                text: "夜間光 // NIGHT LIGHT CONSOLE"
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
                                text: "MODE: " + NightLight.mode.toUpperCase()
                                    + "  //  TARGET: " + NightLight.temp + "K  //  BRI: " + Brightness.brightness + "%"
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
                                text: NightLight.mode === "off" ? "解除" : (NightLight.mode === "auto" ? "自動" : "夜間")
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
                                onClicked: NightLight.closeStudio()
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

                // Main body: top split (NLT-01/02) + bottom backlight strip (NLT-03)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.bg

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10

                        // Left card: Active readout + mode selector
                        Rectangle {
                            id: modeCard
                            Layout.preferredWidth: 276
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
                                        implicitWidth: mTag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text

                                        Text {
                                            id: mTag
                                            anchors.centerIn: parent
                                            text: "NLT-01"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "状態 // MODE CONTROL"
                                        color: Theme.contrastOn(modeCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                // Large Kelvin readout + tint swatch
                                Rectangle {
                                    id: readoutBox
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 74
                                    radius: Theme.radius
                                    color: Theme.bg
                                    border.width: 1
                                    border.color: Theme.border

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 10

                                        // Visual warmth swatch
                                        Rectangle {
                                            Layout.preferredWidth: 44
                                            Layout.preferredHeight: 44
                                            radius: Theme.radius
                                            color: NightLight.mode === "off" ? Theme.cardAlt : studioWindow.swatchColor
                                            border.width: Theme.borderWidth
                                            border.color: Theme.text

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: NightLight.mode === "off" ? "󰖨" : (NightLight.mode === "auto" ? "󰔎" : "󰖔")
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 18
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: NightLight.mode === "off" ? "BYPASS" : (NightLight.temp + "K")
                                                color: Theme.contrastOn(readoutBox.color)
                                                font.family: Theme.displayFont
                                                font.pixelSize: 26
                                            }

                                            Text {
                                                text: NightLight.mode === "off"
                                                    ? "GAMMA: NATIVE 6500K"
                                                    : (NightLight.mode === "auto"
                                                        ? "SOLAR: 6500K → " + NightLight.temp + "K"
                                                        : "FIXED WARMTH LOCKED")
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }
                                    }
                                }

                                // 3 Mode selector tiles
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 6

                                    Repeater {
                                        model: [
                                            { id: "off",  key: "1", glyph: "󰖨", title: "OFF // NATIVE",  sub: "DISABLE GAMMA FILTER" },
                                            { id: "auto", key: "2", glyph: "󰔎", title: "AUTO // SOLAR",  sub: "SUNSET TRANSITION" },
                                            { id: "on",   key: "3", glyph: "󰖔", title: "ON // MANUAL",   sub: "LOCK SELECTED KELVIN" }
                                        ]

                                        delegate: Rectangle {
                                            id: modeTile
                                            required property var modelData
                                            readonly property bool selected: NightLight.mode === modelData.id

                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: Theme.radius
                                            color: selected
                                                ? studioWindow.headerAccent
                                                : (modeMouse.containsMouse ? Theme.cardAlt : Theme.bg)
                                            border.width: 1
                                            border.color: selected
                                                ? Theme.text
                                                : (modeMouse.containsMouse ? studioWindow.headerAccent : Theme.border)

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            transform: Translate {
                                                y: modeMouse.pressed ? 1 : (modeMouse.containsMouse ? -1 : 0)
                                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 8

                                                Text {
                                                    text: modeTile.modelData.glyph
                                                    color: Theme.contrastOn(modeTile.color)
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 14
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 0

                                                    Text {
                                                        text: modeTile.modelData.title
                                                        color: Theme.contrastOn(modeTile.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                    }
                                                    Text {
                                                        text: modeTile.modelData.sub
                                                        color: Theme.contrastOn(modeTile.color)
                                                        opacity: modeTile.selected ? 0.85 : 0.60
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 7
                                                    }
                                                }

                                                Text {
                                                    text: "[" + modeTile.modelData.key + "]"
                                                    color: Theme.contrastOn(modeTile.color)
                                                    opacity: 0.75
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 8
                                                    font.bold: true
                                                }
                                            }

                                            MouseArea {
                                                id: modeMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NightLight.setMode(modeTile.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Right card: Kelvin pixel-pill tuner + spectrum + quick presets
                        Rectangle {
                            id: tunerCard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Theme.card
                            border.width: Theme.borderWidth
                            border.color: Theme.border

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        implicitWidth: tTag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text

                                        Text {
                                            id: tTag
                                            anchors.centerIn: parent
                                            text: "NLT-02"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "色温度 // KELVIN TUNER"
                                        color: Theme.contrastOn(tunerCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: "3000K – 6000K"
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                // Interactive pixel-pill bar with -250K / +250K buttons
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            id: minusBtn
                                            Layout.preferredWidth: 56
                                            Layout.preferredHeight: 28
                                            radius: Theme.radius
                                            color: minusMouse.containsMouse ? studioWindow.headerAccent : Theme.bg
                                            border.width: 1
                                            border.color: minusMouse.containsMouse ? studioWindow.headerAccent : Theme.border

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "-250K"
                                                color: Theme.contrastOn(minusBtn.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }

                                            MouseArea {
                                                id: minusMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NightLight.stepTemp(-250)
                                            }
                                        }

                                        Rectangle {
                                            id: kelvinTrack
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 28
                                            radius: Theme.radius
                                            color: Theme.bg
                                            border.width: 1
                                            border.color: Theme.border

                                            PixelBarH {
                                                anchors.fill: parent
                                                anchors.margins: 4
                                                segments: 12
                                                ratio: studioWindow.tempRatio
                                                activeColor: studioWindow.swatchColor
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onPressed: mouse => studioWindow.setFromRatio(mouse.x / width)
                                                onPositionChanged: mouse => {
                                                    if (pressed) studioWindow.setFromRatio(mouse.x / width);
                                                }
                                                onWheel: wheel => {
                                                    NightLight.stepTemp(wheel.angleDelta.y > 0 ? -250 : 250);
                                                }
                                            }
                                        }

                                        Rectangle {
                                            id: plusBtn
                                            Layout.preferredWidth: 56
                                            Layout.preferredHeight: 28
                                            radius: Theme.radius
                                            color: plusMouse.containsMouse ? studioWindow.headerAccent : Theme.bg
                                            border.width: 1
                                            border.color: plusMouse.containsMouse ? studioWindow.headerAccent : Theme.border

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "+250K"
                                                color: Theme.contrastOn(plusBtn.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }

                                            MouseArea {
                                                id: plusMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NightLight.stepTemp(250)
                                            }
                                        }
                                    }

                                    // Warm-to-cool reference spectrum strip with current marker
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 14

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width
                                            height: 6
                                            radius: Theme.radius
                                            border.width: 1
                                            border.color: Theme.border
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: "#ff9e47" }
                                                GradientStop { position: 0.5; color: "#ffd5a3" }
                                                GradientStop { position: 1.0; color: "#fff5eb" }
                                            }
                                        }

                                        Rectangle {
                                            width: 4
                                            height: 14
                                            radius: Theme.radius
                                            x: Math.round((parent.width - width) * studioWindow.tempRatio)
                                            color: Theme.text
                                            border.width: 1
                                            border.color: Theme.bg

                                            Behavior on x { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "3000K WARM"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Text { text: "4500K MID"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Text { text: "6000K COOL"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                    }
                                }

                                // 4 Quick Kelvin presets
                                Text {
                                    text: "QUICK TEMPERATURE PRESETS"
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingWide
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    rowSpacing: 6
                                    columnSpacing: 6

                                    Repeater {
                                        model: [
                                            { k: 3000, label: "DEEP AMBER",  sub: "LATE NIGHT" },
                                            { k: 3750, label: "WARM STUDY",  sub: "READING" },
                                            { k: 4500, label: "BALANCED",    sub: "EVENING" },
                                            { k: 5500, label: "CRISP TINT",  sub: "LIGHT FILTER" }
                                        ]

                                        delegate: Rectangle {
                                            id: presetTile
                                            required property var modelData
                                            readonly property bool isMatch: NightLight.mode !== "off" && Math.abs(NightLight.temp - modelData.k) <= 125

                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: Theme.radius
                                            color: isMatch
                                                ? studioWindow.headerAccent
                                                : (pMouse.containsMouse ? Theme.cardAlt : Theme.bg)
                                            border.width: 1
                                            border.color: isMatch
                                                ? Theme.text
                                                : (pMouse.containsMouse ? studioWindow.headerAccent : Theme.border)

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            transform: Translate {
                                                y: pMouse.pressed ? 1 : (pMouse.containsMouse ? -1 : 0)
                                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                            }

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 1

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Text {
                                                        text: presetTile.modelData.k + "K"
                                                        color: Theme.contrastOn(presetTile.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 11
                                                        font.bold: true
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    Text {
                                                        text: presetTile.modelData.sub
                                                        color: Theme.contrastOn(presetTile.color)
                                                        opacity: 0.72
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 7
                                                        font.bold: true
                                                    }
                                                }

                                                Text {
                                                    text: presetTile.modelData.label
                                                    color: Theme.contrastOn(presetTile.color)
                                                    opacity: 0.85
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 8
                                                }
                                            }

                                            MouseArea {
                                                id: pMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NightLight.setTemp(presetTile.modelData.k)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        }

                        // Bottom card: NLT-03 screen backlight control
                        Rectangle {
                            id: briCard
                            Layout.fillWidth: true
                            Layout.preferredHeight: 82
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
                                    spacing: 8

                                    Rectangle {
                                        implicitWidth: bTag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text

                                        Text {
                                            id: bTag
                                            anchors.centerIn: parent
                                            text: "NLT-03"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        text: "輝度 // BACKLIGHT"
                                        color: Theme.contrastOn(briCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: studioWindow.brightnessGlyph() + " " + Brightness.brightness + "%"
                                        color: Theme.highlight
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Item { Layout.fillWidth: true }

                                    // Quick brightness preset chips
                                    Row {
                                        spacing: 4

                                        Repeater {
                                            model: [25, 50, 75, 100]

                                            delegate: Rectangle {
                                                id: briPreset
                                                required property int modelData
                                                readonly property bool activeChip: Math.abs(Brightness.brightness - modelData) <= 2

                                                implicitWidth: bpTxt.implicitWidth + 10
                                                height: 18
                                                radius: Theme.radius
                                                color: activeChip
                                                    ? Theme.highlight
                                                    : (bpMouse.containsMouse ? Theme.cardAlt : Theme.bg)
                                                border.width: 1
                                                border.color: activeChip
                                                    ? Theme.text
                                                    : (bpMouse.containsMouse ? Theme.highlight : Theme.border)

                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                                Text {
                                                    id: bpTxt
                                                    anchors.centerIn: parent
                                                    text: briPreset.modelData + "%"
                                                    color: Theme.contrastOn(briPreset.color)
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 8
                                                    font.bold: true
                                                }

                                                MouseArea {
                                                    id: bpMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Brightness.setPercent(briPreset.modelData)
                                                }
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        id: briMinusBtn
                                        Layout.preferredWidth: 46
                                        Layout.preferredHeight: 26
                                        radius: Theme.radius
                                        color: briMinusMouse.containsMouse ? Theme.highlight : Theme.bg
                                        border.width: 1
                                        border.color: briMinusMouse.containsMouse ? Theme.highlight : Theme.border

                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "-5%"
                                            color: Theme.contrastOn(briMinusBtn.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: briMinusMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Brightness.step(-5)
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        PixelBarH {
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            segments: 20
                                            ratio: Brightness.brightness / 100.0
                                            activeColor: Theme.highlight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onPressed: mouse => studioWindow.setBrightnessFromRatio(mouse.x / width)
                                            onPositionChanged: mouse => {
                                                if (pressed) studioWindow.setBrightnessFromRatio(mouse.x / width);
                                            }
                                            onWheel: wheel => {
                                                Brightness.step(wheel.angleDelta.y > 0 ? 5 : -5);
                                            }
                                        }
                                    }

                                    Rectangle {
                                        id: briPlusBtn
                                        Layout.preferredWidth: 46
                                        Layout.preferredHeight: 26
                                        radius: Theme.radius
                                        color: briPlusMouse.containsMouse ? Theme.highlight : Theme.bg
                                        border.width: 1
                                        border.color: briPlusMouse.containsMouse ? Theme.highlight : Theme.border

                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "+5%"
                                            color: Theme.contrastOn(briPlusBtn.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: briPlusMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Brightness.step(5)
                                        }
                                    }
                                }
                            }
                        }
                    }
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
                            text: "[1/2/3] MODE   [←/→] ±250K   [↑/↓] ±5% BRI   [SPACE] CYCLE   [ESC] CLOSE"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingTight
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "NLT-01 // WLSUNSET"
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
