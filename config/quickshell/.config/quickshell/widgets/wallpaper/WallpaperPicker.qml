import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services"
import "../common"

PanelWindow {
    id: pickerWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: isOpen || animActive
    exclusionMode: ExclusionMode.Ignore
    mask: isOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-wallpaper"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string home: Quickshell.env("HOME")
    readonly property string wallpaperDir: home + "/Pictures/Wallpapers"
    readonly property string setScript: home + "/Projects/neo-brutalism-desktop/scripts/set-wallpaper"

    readonly property real cardWidth: 272
    readonly property real thumbHeight: 153
    readonly property real cardHeight: thumbHeight + 36
    readonly property real cardSpacing: 14
    readonly property real panelWidth: (cardWidth * 3) + (cardSpacing * 2) + 56
    readonly property real panelHeight: cardHeight + 104

    property bool isOpen: false
    property bool animActive: false
    property bool isClosing: false
    property var wallpapers: []
    property int currentIndex: 0

    // Two-phase animation state
    property real riseProgress: 0.0
    property real expandProgress: 0.0
    property real contentOpacity: 0.0
    property real trailStrength: 0.0

    readonly property real squareSize: 28
    readonly property real startCenterY: (pickerWindow.height > 0 ? pickerWindow.height : 768) + squareSize
    readonly property real targetCenterY: (pickerWindow.height > 0 ? pickerWindow.height : 768) / 2
    readonly property real animatedWidth: squareSize + ((panelWidth - squareSize) * expandProgress)
    readonly property real animatedHeight: squareSize + ((panelHeight - squareSize) * expandProgress)
    readonly property real currentCenterY: startCenterY + ((targetCenterY - startCenterY) * riseProgress)

    // Dynamic palette for focused wallpaper
    property var previewSwatches: [Theme.bg, Theme.cardAlt, Theme.accent, Theme.accentSoft, Theme.highlight]
    property var paletteCache: ({})
    readonly property color activeAccent: previewSwatches[2] || Theme.accent

    readonly property var ringWallpapers: {
        const n = wallpapers.length;
        if (n === 0) return [];
        if (n >= 5) return wallpapers;
        const out = [];
        const target = Math.max(5, n * 3);
        for (let i = 0; i < target; i++) {
            out.push(wallpapers[i % n]);
        }
        return out;
    }

    function fileNameOf(path) {
        if (!path) return "";
        const idx = path.lastIndexOf("/");
        return idx >= 0 ? path.slice(idx + 1) : path;
    }

    onCurrentIndexChanged: previewDebounce.restart()
    onIsOpenChanged: Niri.notifyLauncherState(isOpen)

    SequentialAnimation {
        id: openAnim

        // Fase 1: sube girando y dejando estela
        ParallelAnimation {
            NumberAnimation {
                target: pickerWindow
                property: "riseProgress"
                from: 0.0
                to: 1.0
                duration: 210
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                NumberAnimation { target: pickerWindow; property: "trailStrength"; from: 0.0; to: 1.0; duration: 50 }
                PauseAnimation { duration: 110 }
                NumberAnimation { target: pickerWindow; property: "trailStrength"; to: 0.0; duration: 50 }
            }
        }

        // Trigger dim and basket weave when square finishes rising
        ScriptAction { script: { SpawnFX.trigger(); shockwaveAnim.restart(); } }
        // Fase 2: se expande en el centro y muestra el carrusel
        ParallelAnimation {
            NumberAnimation {
                target: pickerWindow
                property: "expandProgress"
                from: 0.0
                to: 1.0
                duration: 180
                easing.type: Easing.OutExpo
            }
            SequentialAnimation {
                PauseAnimation { duration: 55 }
                NumberAnimation {
                    target: pickerWindow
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

        // Fase 1: oculta contenido y colapsa al cuadrado
        ParallelAnimation {
            NumberAnimation { target: pickerWindow; property: "contentOpacity"; to: 0.0; duration: 60; easing.type: Easing.InCubic }
            NumberAnimation { target: pickerWindow; property: "expandProgress"; to: 0.0; duration: 110; easing.type: Easing.InCubic }
        }

        // Fase 2: cae girando con estela
        ParallelAnimation {
            NumberAnimation { target: pickerWindow; property: "riseProgress"; to: 0.0; duration: 135; easing.type: Easing.InCubic }
            SequentialAnimation {
                NumberAnimation { target: pickerWindow; property: "trailStrength"; to: 0.85; duration: 30 }
                PauseAnimation { duration: 65 }
                NumberAnimation { target: pickerWindow; property: "trailStrength"; to: 0.0; duration: 40 }
            }
        }

        onFinished: {
            if (!pickerWindow.isOpen) pickerWindow.animActive = false;
        }
    }

    Region { id: emptyRegion }

    Timer {
        id: openDelayTimer
        interval: 20
        repeat: false
        onTriggered: {
            if (pickerWindow.isOpen) openAnim.restart();
        }
    }

    Timer {
        id: previewDebounce
        interval: 45
        repeat: false
        onTriggered: pickerWindow.requestPreviewPalette()
    }

    function requestPreviewPalette() {
        if (wallpapers.length === 0) return;
        const path = wallpapers[currentIndex];
        if (!path) return;

        if (paletteCache[path]) {
            previewSwatches = paletteCache[path];
            return;
        }

        if (paletteProc.running) paletteProc.running = false;
        paletteProc.targetPath = path;
        paletteProc.command = [
            "bash", "-c",
            "img=\"$1\"; " +
            "cache_dir=\"${XDG_CACHE_HOME:-$HOME/.cache}/arch-niri/wallpapers\"; mkdir -p \"$cache_dir\"; " +
            "h=\"$(stat -c '%s-%Y-%n' \"$img\" 2>/dev/null | cksum | awk '{print $1}')\"; " +
            "cfile=\"$cache_dir/${h}-swatches.json\"; " +
            "if [ -s \"$cfile\" ]; then cat \"$cfile\"; exit 0; fi; " +
            "tmp_s=\"$(mktemp /tmp/wp-swatch-XXXXXX.jpg)\"; " +
            "if python3 -c \"import sys; from PIL import Image; im=Image.open(sys.argv[1]).convert('RGB'); im.thumbnail((64,36)); im.save(sys.argv[2], quality=80)\" \"$img\" \"$tmp_s\" 2>/dev/null; then src=\"$tmp_s\"; else src=\"$img\"; fi; " +
            "json=\"$(matugen image \"$src\" -t scheme-vibrant --source-color-index 0 --resize-filter nearest --json hex --dry-run 2>/dev/null || true)\"; " +
            "rm -f \"$tmp_s\"; " +
            "if [ -n \"$json\" ]; then " +
            "  printf '%s' \"$json\" | jq -c '[" +
            "    (.colors.surface.default // .colors.surface.dark // .colors.dark.surface // empty)," +
            "    (.colors.surface_container_high.default // .colors.surface_container_high.dark // .colors.dark.surface_container_high // empty)," +
            "    (.colors.primary.default // .colors.primary.dark // .colors.dark.primary // empty)," +
            "    (.colors.secondary.default // .colors.secondary.dark // .colors.dark.secondary // empty)," +
            "    (.colors.tertiary.default // .colors.tertiary.dark // .colors.dark.tertiary // empty)" +
            "  ] | map(if type == \"object\" then (.color // empty) else . end)' | tee \"$cfile\"; " +
            "fi",
            "bash", path
        ];
        paletteProc.running = true;
    }

    Process {
        id: paletteProc
        property string targetPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text.trim();
                if (!raw) return;
                try {
                    const arr = JSON.parse(raw);
                    if (Array.isArray(arr) && arr.length === 5 && arr.every(c => typeof c === "string" && c.startsWith("#"))) {
                        const updated = Object.assign({}, pickerWindow.paletteCache);
                        updated[paletteProc.targetPath] = arr;
                        pickerWindow.paletteCache = updated;
                        if (pickerWindow.wallpapers[pickerWindow.currentIndex] === paletteProc.targetPath) {
                            pickerWindow.previewSwatches = arr;
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: scanProc
        command: [
            "bash", "-c",
            "mkdir -p \"$1\" && find -L \"$1\" -maxdepth 2 -type f " +
            "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.avif' \\) " +
            "| sort -V",
            "bash", pickerWindow.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0);
                pickerWindow.wallpapers = lines;

                const cur = LockState.currentWallpaper;
                const idx = lines.indexOf(cur);
                const startIdx = idx >= 0 ? idx : 0;
                pickerWindow.currentIndex = startIdx;
                carouselView.currentIndex = startIdx;
                carouselView.positionViewAtIndex(startIdx, PathView.Center);
                pickerWindow.requestPreviewPalette();
            }
        }
    }

    Process { id: applyProc }

    function openPicker() {
        if (pickerWindow.isOpen) return;
        closeAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        shockwaveFrame.scale = 1.0;
        pickerWindow.previewSwatches = [Theme.bg, Theme.cardAlt, Theme.accent, Theme.accentSoft, Theme.highlight];
        pickerWindow.isClosing = false;
        pickerWindow.riseProgress = 0.0;
        pickerWindow.expandProgress = 0.0;
        pickerWindow.contentOpacity = 0.0;
        pickerWindow.trailStrength = 0.0;
        pickerWindow.animActive = true;
        pickerWindow.isOpen = true;
        scanProc.running = true;
        openDelayTimer.restart();
        keyHandler.forceActiveFocus();
    }

    function closePicker() {
        if (!pickerWindow.isOpen) return;
        openDelayTimer.stop();
        openAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        SpawnFX.release();
        pickerWindow.isClosing = true;
        pickerWindow.isOpen = false;
        closeAnim.restart();
    }

    function move(delta) {
        if (ringWallpapers.length === 0) return;
        if (delta < 0) carouselView.decrementCurrentIndex();
        else if (delta > 0) carouselView.incrementCurrentIndex();
    }

    function applySelected() {
        if (wallpapers.length === 0) return;
        const selected = wallpapers[currentIndex];
        if (!selected) return;

        LockState.currentWallpaper = selected;
        applyProc.running = false;
        applyProc.command = ["bash", pickerWindow.setScript, selected];
        applyProc.running = true;
        closePicker();
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void {
            if (!pickerWindow.isOpen) pickerWindow.openPicker();
            else pickerWindow.closePicker();
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: pickerWindow.isOpen
        onClicked: pickerWindow.closePicker()
    }

    // Rotating square trail
    Repeater {
        model: 6

        delegate: Rectangle {
            required property int index

            readonly property real lag: (index + 1) * 0.085
            readonly property real trailP: pickerWindow.isClosing
                ? Math.min(1.0, pickerWindow.riseProgress + lag)
                : Math.max(0.0, pickerWindow.riseProgress - lag)
            readonly property real ghostSize: pickerWindow.squareSize * (1.0 - (index * 0.10))

            width: ghostSize
            height: ghostSize
            x: (pickerWindow.width - width) / 2
            y: pickerWindow.startCenterY + ((pickerWindow.targetCenterY - pickerWindow.startCenterY) * trailP) - (height / 2)
            rotation: trailP * 360

            radius: Theme.radius
            color: (index % 2 === 0) ? pickerWindow.activeAccent : "transparent"
            border.width: Theme.borderWidth
            border.color: pickerWindow.activeAccent
            opacity: pickerWindow.trailStrength * Math.max(0.08, 0.58 - (index * 0.085))
            visible: pickerWindow.trailStrength > 0.01 && trailP > 0.01 && trailP < 0.995
            antialiasing: true
        }
    }

    // Perimeter shockwave frame on Phase 2 expansion
    Rectangle {
        id: shockwaveFrame
        width: pickerWindow.panelWidth
        height: pickerWindow.panelHeight
        x: (pickerWindow.width - width) / 2
        y: pickerWindow.targetCenterY - (height / 2)
        radius: Theme.radius
        color: "transparent"
        border.width: Theme.borderWidth
        border.color: Theme.accent
        scale: 1.0
        opacity: 0.0
        visible: opacity > 0.01
        antialiasing: false

        ParallelAnimation {
            id: shockwaveAnim
            // Longer outward pulse with slower fade so the frame stays readable
            NumberAnimation {
                target: shockwaveFrame
                property: "scale"
                from: 1.0
                to: 1.32
                duration: 340
                easing.type: Easing.OutQuart
            }
            NumberAnimation {
                target: shockwaveFrame
                property: "opacity"
                from: 1.0
                to: 0.0
                duration: 340
                easing.type: Easing.OutQuad
            }
        }
    }

    // Main container (square to picker)
    Item {
        id: dockContainer
        width: pickerWindow.animatedWidth
        height: pickerWindow.animatedHeight
        x: (pickerWindow.width - width) / 2
        y: pickerWindow.currentCenterY - (height / 2)
        rotation: pickerWindow.riseProgress * 360
        visible: pickerWindow.animActive

        // Hard offset shadow (aparece al expandirse)
        Rectangle {
            x: Theme.shadowOffset * pickerWindow.expandProgress
            y: Theme.shadowOffset * pickerWindow.expandProgress
            width: parent.width
            height: parent.height
            radius: Theme.radius
            color: pickerWindow.activeAccent
            opacity: Math.min(1.0, pickerWindow.expandProgress * 1.4)
            visible: pickerWindow.expandProgress > 0.02

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Caja principal
        Rectangle {
            id: panelBox
            anchors.fill: parent
            radius: Theme.radius
            color: Theme.bg
            border.width: Theme.borderWidth
            border.color: pickerWindow.expandProgress > 0.15 ? Theme.text : pickerWindow.activeAccent
            clip: true
            antialiasing: pickerWindow.riseProgress < 0.999

            // Solid accent core while flying as a square
            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: Theme.radius
                color: pickerWindow.activeAccent
                opacity: Math.max(0.0, 1.0 - (pickerWindow.expandProgress * 3.5))
                visible: opacity > 0.01
            }

            MouseArea { anchors.fill: parent }

            Item {
                id: keyHandler
                anchors.fill: parent
                focus: pickerWindow.isOpen

                Keys.onLeftPressed: pickerWindow.move(-1)
                Keys.onRightPressed: pickerWindow.move(1)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_H) {
                        pickerWindow.move(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_L) {
                        pickerWindow.move(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        pickerWindow.applySelected();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        pickerWindow.closePicker();
                        event.accepted = true;
                    }
                }
            }

            // Centered full-size content
            Item {
                id: innerContent
                anchors.centerIn: parent
                width: pickerWindow.panelWidth
                height: pickerWindow.panelHeight
                visible: pickerWindow.expandProgress > 0.05
                opacity: pickerWindow.contentOpacity

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    // Header
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            Text {
                                text: "壁紙 // WALLPAPER"
                                color: Theme.text
                                font.family: Theme.industrialFont || Theme.fontFamily
                                font.weight: Font.Black
                                font.capitalization: Font.AllUppercase
                                font.pixelSize: 12
                                font.letterSpacing: Theme.trackingWide
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: pickerWindow.wallpapers.length > 0
                                text: "[ " + String(pickerWindow.currentIndex + 1).padStart(2, "0") + " / " + String(pickerWindow.wallpapers.length).padStart(2, "0") + " ]"
                                color: pickerWindow.activeAccent
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true

                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                            }

                            Text {
                                text: "·  ← → BROWSE  ·  ↵ APPLY  ·  ESC CLOSE"
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.letterSpacing: Theme.trackingNormal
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

                    // Circular horizontal carousel
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            visible: pickerWindow.wallpapers.length === 0
                            text: "NO WALLPAPERS FOUND IN ~/Pictures/Wallpapers"
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.letterSpacing: Theme.trackingNormal
                        }

                        PathView {
                            id: carouselView
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            visible: pickerWindow.ringWallpapers.length > 0
                            clip: true

                            model: pickerWindow.ringWallpapers
                            onCurrentIndexChanged: {
                                if (pickerWindow.wallpapers.length > 0) {
                                    pickerWindow.currentIndex = currentIndex % pickerWindow.wallpapers.length;
                                }
                            }

                            pathItemCount: 5
                            preferredHighlightBegin: 0.5
                            preferredHighlightEnd: 0.5
                            highlightRangeMode: PathView.StrictlyEnforceRange
                            highlightMoveDuration: 180
                            snapMode: PathView.SnapToItem
                            interactive: true
                            dragMargin: height

                            readonly property real stepX: pickerWindow.cardWidth + pickerWindow.cardSpacing
                            readonly property real spanX: stepX * 2.5

                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: event => {
                                    const delta = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y)
                                        ? event.angleDelta.x
                                        : event.angleDelta.y;
                                    if (delta > 0) carouselView.decrementCurrentIndex();
                                    else if (delta < 0) carouselView.incrementCurrentIndex();
                                }
                            }

                            path: Path {
                                startX: (carouselView.width / 2) - carouselView.spanX
                                startY: carouselView.height / 2

                                PathAttribute { name: "cardOpacity"; value: 0.0 }
                                PathAttribute { name: "cardZ"; value: 0 }

                                PathLine { x: (carouselView.width / 2) - carouselView.stepX; y: carouselView.height / 2 }
                                PathAttribute { name: "cardOpacity"; value: 0.62 }
                                PathAttribute { name: "cardZ"; value: 1 }

                                PathLine { x: carouselView.width / 2; y: carouselView.height / 2 }
                                PathAttribute { name: "cardOpacity"; value: 1.0 }
                                PathAttribute { name: "cardZ"; value: 3 }

                                PathLine { x: (carouselView.width / 2) + carouselView.stepX; y: carouselView.height / 2 }
                                PathAttribute { name: "cardOpacity"; value: 0.62 }
                                PathAttribute { name: "cardZ"; value: 1 }

                                PathLine { x: (carouselView.width / 2) + carouselView.spanX; y: carouselView.height / 2 }
                                PathAttribute { name: "cardOpacity"; value: 0.0 }
                                PathAttribute { name: "cardZ"; value: 0 }
                            }

                            delegate: Item {
                                id: cardDelegate
                                required property string modelData
                                required property int index

                                readonly property bool isCenter: PathView.isCurrentItem
                                readonly property bool isActiveWall: modelData === LockState.currentWallpaper
                                readonly property color cardAccent: isCenter ? pickerWindow.activeAccent : Theme.card

                                width: pickerWindow.cardWidth
                                height: pickerWindow.cardHeight
                                opacity: PathView.cardOpacity !== undefined ? PathView.cardOpacity : 0.62
                                z: PathView.cardZ !== undefined ? PathView.cardZ : 1

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.radius
                                    color: "transparent"
                                    border.width: 1
                                    border.color: cardDelegate.cardAccent
                                    opacity: cardDelegate.isCenter ? 1.0 : 0.0

                                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    radius: Theme.radius
                                    color: cardDelegate.cardAccent
                                    border.width: cardDelegate.isCenter ? 0 : Theme.borderWidth
                                    border.color: Theme.border

                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    Image {
                                        id: thumb
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.margins: 5
                                        height: pickerWindow.thumbHeight - 10
                                        source: cardDelegate.modelData !== "" ? "file://" + cardDelegate.modelData : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: true
                                        sourceSize.width: 544
                                        sourceSize.height: 306
                                        clip: true
                                    }

                                    Rectangle {
                                        visible: cardDelegate.isActiveWall
                                        anchors.top: thumb.top
                                        anchors.left: thumb.left
                                        anchors.margins: 6
                                        implicitWidth: activeLbl.implicitWidth + 10
                                        implicitHeight: 18
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.accent

                                        Text {
                                            id: activeLbl
                                            anchors.centerIn: parent
                                            text: "ACTIVE"
                                            color: Theme.accent
                                            font.family: Theme.industrialFont || Theme.fontFamily
                                            font.weight: Font.Black
                                            font.pixelSize: 8
                                            font.letterSpacing: Theme.trackingWide
                                        }
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        anchors.bottomMargin: 6
                                        text: pickerWindow.fileNameOf(cardDelegate.modelData)
                                        color: cardDelegate.isCenter ? Theme.bg : Theme.sub
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: cardDelegate.isCenter
                                        elide: Text.ElideMiddle
                                        horizontalAlignment: Text.AlignHCenter

                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (cardDelegate.isCenter) {
                                            pickerWindow.applySelected();
                                        } else {
                                            carouselView.currentIndex = cardDelegate.index;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Footer with dynamic palette
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        color: Theme.card

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: Theme.borderWidth
                            color: Theme.border
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 10

                            Text {
                                text: "配色 // PALETTE PREVIEW"
                                color: Theme.muted
                                font.family: Theme.industrialFont || Theme.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: 9
                                font.letterSpacing: Theme.trackingWide
                            }

                            Row {
                                spacing: 4
                                Repeater {
                                    model: pickerWindow.previewSwatches
                                    delegate: Rectangle {
                                        required property color modelData
                                        width: 14
                                        height: 14
                                        color: modelData
                                        border.width: 1
                                        border.color: Theme.text

                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: pickerWindow.wallpapers.length > 0
                                text: pickerWindow.fileNameOf(pickerWindow.wallpapers[pickerWindow.currentIndex]).toUpperCase()
                                color: Theme.sub
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.letterSpacing: Theme.trackingTight
                                elide: Text.ElideMiddle
                                Layout.maximumWidth: 320
                            }

                            HankoStamp {
                                kanji: "壁紙"
                                stampColor: pickerWindow.activeAccent
                                stampSize: 20
                                vertical: false
                                stampRotation: -3
                            }
                        }
                    }
                }
            }
        }
    }
}
