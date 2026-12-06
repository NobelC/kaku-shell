import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../common"

// Created Japanese kanban mosaic view for centralized multi-monitor configuration
Item {
    id: root

    property string selName: ""
    property string selMode: ""
    property real selScale: 1.0
    property string selTransform: "normal"
    property string selWorkMode: "extend"
    property string selPosition: "right"
    property string statusMsg: ""

    readonly property var targetObj: Displays.outputByName(selName)
    readonly property bool isPrimary: targetObj ? Boolean(targetObj.isPrimary) : true
    readonly property var availableModes: (targetObj && targetObj.modes) ? targetObj.modes : []

    // Store drawn monitor hitboxes for click-to-select on topology canvas
    property var canvasBoxes: []

    function loadFromTarget(name) {
        const list = Displays.outputs || [];
        const o = Displays.outputByName(name) || (list.length > 0 ? list[0] : null);
        if (!o) return;
        selName = o.name || "";
        selMode = o.currentMode || "";
        selScale = Number(o.scale || 1.0);
        selTransform = o.transform || "normal";
        selWorkMode = o.isPrimary ? "primary" : (o.workMode || "extend");
        selPosition = o.position || "right";
        topoCanvas.requestPaint();
    }

    function selectByIndex(idx) {
        const list = Displays.outputs || [];
        if (idx >= 0 && idx < list.length && list[idx]) {
            loadFromTarget(list[idx].name);
        }
    }

    function parseDims(modeStr, transformStr) {
        const m = /^(\d+)x(\d+)/.exec(String(modeStr || ""));
        let w = m ? parseInt(m[1], 10) : 1920;
        let h = m ? parseInt(m[2], 10) : 1080;
        if (transformStr === "90" || transformStr === "270") {
            const tmp = w; w = h; h = tmp;
        }
        return { w: w, h: h };
    }

    function shortMode(modeStr) {
        const s = String(modeStr || "--");
        const parts = s.split("@");
        if (parts.length === 2) {
            const hz = Math.round(parseFloat(parts[1]) || 60);
            return parts[0] + " @" + hz;
        }
        return s;
    }

    function applyCurrent() {
        if (!selName) return;
        Displays.applyConfig(
            selName,
            selMode,
            selScale,
            selTransform,
            isPrimary ? "primary" : selWorkMode,
            selPosition
        );
        statusMsg = "APPLIED " + selName.toUpperCase();
        topoCanvas.requestPaint();
    }

    function makePrimary() {
        if (!selName || isPrimary) return;
        Displays.setPrimary(selName);
        statusMsg = "PRIMARY -> " + selName.toUpperCase();
    }

    Component.onCompleted: {
        Displays.refresh();
        loadFromTarget(Displays.studioTarget || Displays.primary);
    }

    Connections {
        target: Displays
        function onOutputsChanged() {
            if (!Displays.outputByName(root.selName)) {
                root.loadFromTarget(Displays.primary);
            } else {
                topoCanvas.requestPaint();
            }
        }
        function onStudioTargetChanged() {
            if (Displays.studioTarget) root.loadFromTarget(Displays.studioTarget);
        }
    }

    onSelModeChanged: topoCanvas.requestPaint()
    onSelTransformChanged: topoCanvas.requestPaint()
    onSelWorkModeChanged: topoCanvas.requestPaint()
    onSelPositionChanged: topoCanvas.requestPaint()

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Interactive Topology Map + Connected Outputs Matrix
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 54
            spacing: 10

            // TILE DSP-01: Live Spatial Monitor Topology Canvas
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 188
                Layout.maximumHeight: 188
                Layout.fillHeight: false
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
                                implicitWidth: d1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: d1Tag
                                    anchors.centerIn: parent
                                    text: "DSP-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "配置 // TOPOLOGY MAP"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "CLICK MONITOR TO SELECT"
                                color: Theme.muted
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

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Canvas {
                            id: topoCanvas
                            anchors.fill: parent
                            anchors.margins: 8
                            antialiasing: false

                            Connections {
                                target: Theme
                                function onAccentChanged() { topoCanvas.requestPaint(); }
                                function onTextChanged() { topoCanvas.requestPaint(); }
                            }

                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);

                                // Subtle engineering blueprint dot grid
                                ctx.fillStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.55).toString();
                                for (let gx = 10; gx < width; gx += 18) {
                                    for (let gy = 10; gy < height; gy += 18) {
                                        ctx.fillRect(gx, gy, 1, 1);
                                    }
                                }

                                const outs = Displays.outputs || [];
                                if (outs.length === 0) {
                                    root.canvasBoxes = [];
                                    return;
                                }

                                // Compute virtual layout coordinates for each monitor
                                const rects = [];
                                const prim = outs.find(o => o.isPrimary) || outs[0];
                                const pDims = root.parseDims(
                                    prim.name === root.selName ? root.selMode : prim.currentMode,
                                    prim.name === root.selName ? root.selTransform : prim.transform
                                );
                                const pScale = prim.name === root.selName ? root.selScale : Number(prim.scale || 1.0);
                                const pw = pDims.w / Math.max(0.5, pScale);
                                const ph = pDims.h / Math.max(0.5, pScale);

                                rects.push({
                                    name: prim.name,
                                    isPrimary: true,
                                    workMode: "primary",
                                    mode: prim.name === root.selName ? root.selMode : prim.currentMode,
                                    x: 0, y: 0, w: pw, h: ph
                                });

                                let rightEdge = pw;
                                let leftEdge = 0;
                                let topEdge = 0;
                                let botEdge = ph;

                                for (let i = 0; i < outs.length; i++) {
                                    const o = outs[i];
                                    if (!o || o.name === prim.name) continue;
                                    const isSel = o.name === root.selName;
                                    const wm = isSel ? root.selWorkMode : (o.workMode || "extend");
                                    const pos = isSel ? root.selPosition : (o.position || "right");
                                    const tr = isSel ? root.selTransform : (o.transform || "normal");
                                    const md = isSel ? root.selMode : o.currentMode;
                                    const sc = isSel ? root.selScale : Number(o.scale || 1.0);
                                    const d = root.parseDims(md, tr);
                                    const w = d.w / Math.max(0.5, sc);
                                    const h = d.h / Math.max(0.5, sc);

                                    let rx = 0, ry = 0;
                                    if (wm === "mirror") {
                                        rx = 160;
                                        ry = 140;
                                    } else if (pos === "left") {
                                        rx = leftEdge - w - 120;
                                        ry = (ph - h) / 2;
                                        leftEdge = rx;
                                    } else if (pos === "above" || pos === "top") {
                                        rx = (pw - w) / 2;
                                        ry = topEdge - h - 120;
                                        topEdge = ry;
                                    } else if (pos === "below" || pos === "bottom") {
                                        rx = (pw - w) / 2;
                                        ry = botEdge + 120;
                                        botEdge = ry + h;
                                    } else {
                                        rx = rightEdge + 120;
                                        ry = (ph - h) / 2;
                                        rightEdge = rx + w;
                                    }

                                    rects.push({
                                        name: o.name,
                                        isPrimary: false,
                                        workMode: wm,
                                        mode: md,
                                        x: rx, y: ry, w: w, h: h
                                    });
                                }

                                // Bounding box normalization
                                let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
                                for (let j = 0; j < rects.length; j++) {
                                    minX = Math.min(minX, rects[j].x);
                                    minY = Math.min(minY, rects[j].y);
                                    maxX = Math.max(maxX, rects[j].x + rects[j].w);
                                    maxY = Math.max(maxY, rects[j].y + rects[j].h);
                                }

                                const spanW = Math.max(1, maxX - minX);
                                const spanH = Math.max(1, maxY - minY);
                                const pad = 16;
                                const k = Math.min((width - pad * 2) / spanW, (height - pad * 2) / spanH);
                                const offX = (width - spanW * k) / 2 - minX * k;
                                const offY = (height - spanH * k) / 2 - minY * k;

                                const boxes = [];
                                for (let m = 0; m < rects.length; m++) {
                                    const r = rects[m];
                                    const bx = Math.round(r.x * k + offX);
                                    const by = Math.round(r.y * k + offY);
                                    const bw = Math.max(54, Math.round(r.w * k));
                                    const bh = Math.max(36, Math.round(r.h * k));
                                    const isSel = r.name === root.selName;

                                    boxes.push({ name: r.name, x: bx, y: by, w: bw, h: bh });

                                    // Offset shadow for selected monitor
                                    if (isSel) {
                                        ctx.fillStyle = Theme.accent.toString();
                                        ctx.fillRect(bx + 3, by + 3, bw, bh);
                                    }

                                    // Monitor body
                                    ctx.fillStyle = isSel ? Theme.cardAlt.toString() : Theme.card.toString();
                                    ctx.fillRect(bx, by, bw, bh);

                                    // Top accent strip
                                    ctx.fillStyle = r.isPrimary
                                        ? Theme.accent.toString()
                                        : (r.workMode === "mirror" ? Theme.accentWarn2.toString() : Theme.accentSoft.toString());
                                    ctx.fillRect(bx, by, bw, 4);

                                    // Crisp outer frame
                                    ctx.strokeStyle = isSel ? Theme.text.toString() : Theme.border.toString();
                                    ctx.lineWidth = isSel ? 2 : 1;
                                    ctx.strokeRect(bx + 0.5, by + 0.5, bw - 1, bh - 1);

                                    // Monitor name and mode tag
                                    ctx.fillStyle = isSel ? Theme.accent.toString() : Theme.text.toString();
                                    ctx.font = "bold 10px JetBrainsMono Nerd Font";
                                    ctx.textAlign = "center";
                                    ctx.fillText(r.name, bx + bw / 2, by + bh / 2 - 1);

                                    ctx.fillStyle = Theme.sub.toString();
                                    ctx.font = "bold 7px JetBrainsMono Nerd Font";
                                    const subTag = r.isPrimary ? "PRIMARY" : String(r.workMode || "EXTEND").toUpperCase();
                                    ctx.fillText(subTag, bx + bw / 2, by + bh / 2 + 11);
                                }
                                root.canvasBoxes = boxes;
                            }
                        }

                        // Click-to-select monitor directly inside the topology map
                        MouseArea {
                            anchors.fill: topoCanvas
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                const boxes = root.canvasBoxes || [];
                                for (let i = boxes.length - 1; i >= 0; i--) {
                                    const b = boxes[i];
                                    if (mouse.x >= b.x && mouse.x <= b.x + b.w && mouse.y >= b.y && mouse.y <= b.y + b.h) {
                                        root.loadFromTarget(b.name);
                                        return;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE DSP-02: Connected Outputs Matrix List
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
                                implicitWidth: d2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: d2Tag
                                    anchors.centerIn: parent
                                    text: "DSP-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "画面 // CONNECTED OUTPUTS"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "[ " + String(Displays.count).padStart(2, "0") + " ] ACTIVE"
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
                        id: outList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 6
                        spacing: 5
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: Displays.outputs || []

                        delegate: Rectangle {
                            id: outRow
                            required property var modelData
                            required property int index
                            readonly property bool isSel: modelData && modelData.name === root.selName
                            readonly property bool isPrim: modelData && Boolean(modelData.isPrimary)
                            readonly property string modeTag: isPrim
                                ? "PRIMARY"
                                : String((modelData && modelData.workMode) || "EXTEND").toUpperCase()

                            width: outList.width
                            height: 48
                            radius: Theme.radius
                            color: isSel ? Theme.cardAlt : (outHover.containsMouse ? Theme.card : Theme.bg)
                            border.width: Theme.borderWidth
                            border.color: isSel ? Theme.accent : (isPrim ? Theme.text : Theme.border)

                            Rectangle {
                                visible: outRow.isPrim
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: Theme.borderWidth
                                width: 3
                                color: Theme.accent
                            }

                            MouseArea {
                                id: outHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (outRow.modelData) root.loadFromTarget(outRow.modelData.name);
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: outRow.isPrim ? 12 : 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    text: String(outRow.index + 1).padStart(2, "0")
                                    color: outRow.isSel ? Theme.accent : Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: outRow.modelData ? outRow.modelData.name : "--"
                                            color: outRow.isSel ? Theme.accent : Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.bold: true
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: (outRow.modelData && outRow.modelData.model)
                                                ? ("// " + outRow.modelData.model)
                                                : ""
                                            color: Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: outRow.modelData
                                            ? (root.shortMode(outRow.modelData.currentMode)
                                                + "  ·  " + Number(outRow.modelData.scale || 1.0).toFixed(2) + "X"
                                                + "  ·  " + String(outRow.modelData.transform || "normal").toUpperCase())
                                            : "--"
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    implicitWidth: mBadgeTxt.implicitWidth + 10
                                    implicitHeight: 18
                                    radius: Theme.radius
                                    color: outRow.isPrim ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: outRow.isPrim ? Theme.accent : Theme.border

                                    Text {
                                        id: mBadgeTxt
                                        anchors.centerIn: parent
                                        text: outRow.modeTag
                                        color: outRow.isPrim ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Work Mode & Position (116px) + Split Scale/Rotate (74px) + Resolution & Apply (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 46
            spacing: 8

            // TILE DSP-03: Work Mode & Relative Position
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 116
                Layout.maximumHeight: 116
                Layout.fillHeight: false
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
                                implicitWidth: d3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: d3Tag
                                    anchors.centerIn: parent
                                    text: "DSP-03"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "制御 // MODE & POSITION"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.statusMsg !== "" ? root.statusMsg : root.selName
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.maximumWidth: 120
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

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 6
                            kanji: root.isPrimary
                                ? "主画"
                                : (root.selWorkMode === "mirror" ? "複製" : (root.selWorkMode === "individual" ? "独立" : "拡張"))
                            stampColor: root.isPrimary ? Theme.accent : Theme.accentSoft
                            stampSize: 22
                            vertical: false
                            stampRotation: -4
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            // Work mode row (or primary banner)
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.rightMargin: 30
                                spacing: 4

                                Rectangle {
                                    visible: root.isPrimary
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: 1
                                    border.color: Theme.accent

                                    Text {
                                        anchors.centerIn: parent
                                        text: "★ PRIMARY DISPLAY (ANCHOR 0,0)"
                                        color: Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                Repeater {
                                    model: root.isPrimary ? [] : [
                                        { id: "extend",     label: "EXTEND" },
                                        { id: "mirror",     label: "MIRROR" },
                                        { id: "individual", label: "INDIV"  }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: root.selWorkMode === modelData.id
                                        Layout.fillWidth: true
                                        implicitHeight: 24
                                        radius: Theme.radius
                                        color: sel ? Theme.accent : Theme.card
                                        border.width: 1
                                        border.color: sel ? Theme.accent : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            color: sel ? Theme.contrastOn(parent.color) : Theme.text
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.selWorkMode = modelData.id
                                        }
                                    }
                                }
                            }

                            // Relative position selector (secondary non-mirror)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                opacity: (!root.isPrimary && root.selWorkMode !== "mirror") ? 1.0 : 0.4

                                Repeater {
                                    model: [
                                        { id: "left",  label: "← LEFT"  },
                                        { id: "right", label: "RIGHT →" },
                                        { id: "above", label: "↑ TOP"   },
                                        { id: "below", label: "↓ BOT"   }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool enabledPos: !root.isPrimary && root.selWorkMode !== "mirror"
                                        readonly property bool sel: enabledPos && root.selPosition === modelData.id
                                        Layout.fillWidth: true
                                        implicitHeight: 24
                                        radius: Theme.radius
                                        color: sel ? Theme.text : Theme.card
                                        border.width: 1
                                        border.color: sel ? Theme.text : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            color: sel ? Theme.contrastOn(parent.color) : Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: enabledPos
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.selPosition = modelData.id
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC DSP-04: Scale + Rotation locked to 74px with no header divider
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                Layout.minimumHeight: 74
                Layout.maximumHeight: 74
                Layout.fillHeight: false
                spacing: 8

                // DSP-04A: Scale Presets
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "DSP-04A // 拡大 SCALE"
                                color: Theme.accent
                                font.family: Theme.cjkFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: root.selScale.toFixed(2) + "X"
                                color: Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            columns: 3
                            columnSpacing: 3
                            rowSpacing: 3

                            Repeater {
                                model: [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
                                delegate: Rectangle {
                                    required property real modelData
                                    readonly property bool sel: Math.abs(root.selScale - modelData) < 0.03
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius
                                    color: sel ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: sel ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData + "x"
                                        color: sel ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selScale = modelData
                                    }
                                }
                            }
                        }
                    }
                }

                // DSP-04B: Rotation Presets
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: "DSP-04B // 回転 ROTATE"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 9
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            columns: 2
                            columnSpacing: 3
                            rowSpacing: 3

                            Repeater {
                                model: [
                                    { id: "normal", label: "0°"   },
                                    { id: "90",     label: "90°"  },
                                    { id: "180",    label: "180°" },
                                    { id: "270",    label: "270°" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: root.selTransform === modelData.id
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius
                                    color: sel ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: sel ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: sel ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selTransform = modelData.id
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE DSP-05: Resolution & Refresh Modes + Apply Controls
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
                                implicitWidth: d5Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: d5Tag
                                    anchors.centerIn: parent
                                    text: "DSP-05"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "解像 // RESOLUTION & HZ"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.shortMode(root.selMode)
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

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 7

                        // Scrollable 3-column resolution grid
                        GridView {
                            id: modeGrid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: Math.floor(width / 3)
                            cellHeight: 28
                            model: root.availableModes

                            delegate: Item {
                                required property string modelData
                                readonly property bool sel: root.selMode === modelData
                                width: modeGrid.cellWidth
                                height: modeGrid.cellHeight

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    radius: Theme.radius
                                    color: parent.sel ? Theme.accent : (mHover.containsMouse ? Theme.border : Theme.card)
                                    border.width: 1
                                    border.color: parent.sel ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.shortMode(parent.parent.modelData)
                                        color: parent.parent.sel ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: mHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selMode = parent.parent.modelData
                                    }
                                }
                            }
                        }

                        // Bottom action bar: Set Primary + Refresh + Apply & Save
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                visible: !root.isPrimary
                                implicitWidth: 82
                                implicitHeight: 24
                                radius: Theme.radius
                                color: primMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.accent

                                Text {
                                    anchors.centerIn: parent
                                    text: "★ PRIMARY"
                                    color: primMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.accent
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: primMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.makePrimary()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_1
                                    x: primMouse.pressed ? 2 : (primMouse.containsMouse ? -1 : 0)
                                    y: primMouse.pressed ? 2 : (primMouse.containsMouse ? -1 : 0)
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
                                    color: primMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                implicitWidth: 74
                                implicitHeight: 24
                                radius: Theme.radius
                                color: refMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "REFRESH [R]"
                                    color: refMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: refMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Displays.refresh()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: refMouse.pressed ? 2 : (refMouse.containsMouse ? -1 : 0)
                                    y: refMouse.pressed ? 2 : (refMouse.containsMouse ? -1 : 0)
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
                                    color: refMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Theme.radius
                                color: applyMouse.containsMouse ? Theme.text : Theme.accent

                                Text {
                                    anchors.centerIn: parent
                                    text: "APPLY & SAVE [↵]"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }

                                MouseArea {
                                    id: applyMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.applyCurrent()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_3
                                    x: applyMouse.pressed ? 2 : (applyMouse.containsMouse ? -1 : 0)
                                    y: applyMouse.pressed ? 2 : (applyMouse.containsMouse ? -1 : 0)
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
                                    color: applyMouse.containsMouse ? Theme.accent : Theme.border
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
