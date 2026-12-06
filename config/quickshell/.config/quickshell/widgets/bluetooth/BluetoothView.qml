import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth as QsBt
import "../../services"
import "../common"

// Created Japanese kanban mosaic view for centralized Bluetooth control
Item {
    id: root

    property string selectedAddr: ""
    property string statusMsg: ""
    property real sweepAngle: 0.0
    property bool forgetArmed: false

    readonly property var adapter: Bluetooth.adapter
    readonly property bool powered: Bluetooth.powered
    readonly property bool scanning: adapter !== null && adapter !== undefined && adapter.enabled && adapter.discovering

    readonly property var allDevices: {
        if (!adapter || !adapter.devices || !adapter.devices.values) return [];
        const raw = adapter.devices.values;
        const list = [];
        for (let i = 0; i < raw.length; i++) {
            const d = raw[i];
            if (!d) continue;
            list.push(d);
        }
        list.sort((a, b) => {
            if (Boolean(a.connected) !== Boolean(b.connected)) return a.connected ? -1 : 1;
            if (Boolean(a.paired) !== Boolean(b.paired)) return a.paired ? -1 : 1;
            const na = String(a.name || a.address || "").toLowerCase();
            const nb = String(b.name || b.address || "").toLowerCase();
            return na.localeCompare(nb);
        });
        return list;
    }

    readonly property int pairedCount: {
        let c = 0;
        for (let i = 0; i < allDevices.length; i++) {
            if (allDevices[i] && allDevices[i].paired) c++;
        }
        return c;
    }

    readonly property var selectedDevice: {
        const list = allDevices;
        if (list.length === 0) return null;
        if (selectedAddr !== "") {
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].address === selectedAddr) return list[i];
            }
        }
        return list[0];
    }

    function hashAngle(seed) {
        let h = 2166136261;
        const s = String(seed || "bt");
        for (let i = 0; i < s.length; i++) {
            h ^= s.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return ((h >>> 0) % 360) * (Math.PI / 180);
    }

    function deviceGlyph(dev) {
        if (!dev) return "";
        const ic = String(dev.icon || "").toLowerCase();
        const nm = String(dev.name || "").toLowerCase();
        const s = ic + " " + nm;
        if (s.indexOf("headset") !== -1 || s.indexOf("headphone") !== -1 || s.indexOf("buds") !== -1 || s.indexOf("airpod") !== -1) return "󰋋";
        if (s.indexOf("audio") !== -1 || s.indexOf("speaker") !== -1) return "󰓃";
        if (s.indexOf("mouse") !== -1) return "󰍽";
        if (s.indexOf("keyboard") !== -1) return "󰌌";
        if (s.indexOf("gaming") !== -1 || s.indexOf("gamepad") !== -1 || s.indexOf("controller") !== -1) return "󰊗";
        if (s.indexOf("phone") !== -1) return "󰄜";
        return "";
    }

    function deviceLabel(dev) {
        if (!dev) return "NO DEVICE";
        return String(dev.name || dev.address || "UNKNOWN");
    }

    function toggleScan() {
        if (!adapter || !adapter.enabled) {
            statusMsg = "ENABLE BT FIRST";
            return;
        }
        try {
            adapter.discovering = !adapter.discovering;
            statusMsg = adapter.discovering ? "SCANNING..." : "SCAN STOPPED";
        } catch (e) {
            statusMsg = "SCAN BUSY";
        }
    }

    function stopScanSafe() {
        if (adapter && adapter.enabled && adapter.discovering) {
            try { adapter.discovering = false; } catch (e) {}
        }
    }

    function toggleConnect(dev) {
        if (!dev) return;
        try {
            if (dev.connected) {
                dev.disconnect();
                statusMsg = "DISCONNECTING...";
            } else {
                dev.connect();
                statusMsg = "CONNECTING...";
            }
        } catch (e) {
            statusMsg = "LINK ERROR";
        }
    }

    function pairDevice(dev) {
        if (!dev) return;
        try {
            if (typeof dev.pair === "function") {
                dev.pair();
            } else {
                Quickshell.execDetached(["bluetoothctl", "pair", dev.address]);
            }
            statusMsg = "PAIRING...";
        } catch (e) {
            statusMsg = "PAIR ERROR";
        }
    }

    function toggleTrust(dev) {
        if (!dev) return;
        const next = !Boolean(dev.trusted);
        try {
            dev.trusted = next;
        } catch (e) {
            Quickshell.execDetached(["bluetoothctl", next ? "trust" : "untrust", dev.address]);
        }
        statusMsg = next ? "TRUSTED" : "UNTRUSTED";
    }

    function forgetSelected() {
        const dev = selectedDevice;
        if (!dev) return;
        if (!forgetArmed) {
            forgetArmed = true;
            forgetResetTimer.restart();
            return;
        }
        forgetArmed = false;
        try {
            if (typeof dev.forget === "function") {
                dev.forget();
            } else {
                Quickshell.execDetached(["bluetoothctl", "remove", dev.address]);
            }
            statusMsg = "REMOVED DEVICE";
        } catch (e) {
            Quickshell.execDetached(["bluetoothctl", "remove", dev.address]);
            statusMsg = "REMOVED DEVICE";
        }
    }

    function copySelectedMac() {
        const dev = selectedDevice;
        if (!dev || !dev.address) return;
        Quickshell.execDetached(["wl-copy", dev.address]);
        statusMsg = "COPIED MAC";
    }

    Component.onDestruction: stopScanSafe()

    Timer {
        id: forgetResetTimer
        interval: 3000
        repeat: false
        onTriggered: root.forgetArmed = false
    }

    // Rotate radar sweep only while actively scanning
    Timer {
        id: sweepTimer
        interval: 42
        repeat: true
        running: root.visible && root.scanning
        onTriggered: {
            root.sweepAngle = (root.sweepAngle + 0.09) % (Math.PI * 2);
            btRadarCanvas.requestPaint();
        }
    }

    onAllDevicesChanged: btRadarCanvas.requestPaint()
    onSelectedAddrChanged: {
        forgetArmed = false;
        btRadarCanvas.requestPaint();
    }
    onPoweredChanged: btRadarCanvas.requestPaint()

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: BT Proximity Radar + Device Matrix
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 55
            spacing: 10

            // TILE BTH-01: Bluetooth Proximity Radar & Adapter HUD
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 176
                Layout.maximumHeight: 176
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.powered ? Theme.border : Theme.muted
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
                                implicitWidth: b1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: root.powered ? Theme.highlight : Theme.muted

                                Text {
                                    id: b1Tag
                                    anchors.centerIn: parent
                                    text: "BTH-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "探索 // BT RADAR"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.scanning ? "DISCOVERY LIVE" : (root.powered ? "RADIO STANDBY" : "RADIO OFF")
                                color: root.scanning ? Theme.highlight : (root.powered ? Theme.sub : Theme.muted)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            Rectangle {
                                implicitWidth: scanTxt.implicitWidth + 10
                                implicitHeight: 18
                                radius: Theme.radius
                                color: root.scanning
                                    ? Theme.highlight
                                    : (scanMouse.containsMouse ? Theme.accent : Theme.bg)
                                border.width: 1
                                border.color: root.scanning ? Theme.highlight : Theme.border

                                Text {
                                    id: scanTxt
                                    anchors.centerIn: parent
                                    text: root.scanning ? "STOP [S]" : "SCAN [S]"
                                    color: (root.scanning || scanMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: scanMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleScan()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_1
                                    x: scanMouse.pressed ? 2 : (scanMouse.containsMouse ? -1 : 0)
                                    y: scanMouse.pressed ? 2 : (scanMouse.containsMouse ? -1 : 0)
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
                                    color: scanMouse.containsMouse ? Theme.accent : Theme.border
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
                            color: Theme.border
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 10

                        // Circular Bluetooth node radar
                        Item {
                            Layout.preferredWidth: 126
                            Layout.fillHeight: true

                            Canvas {
                                id: btRadarCanvas
                                anchors.fill: parent
                                antialiasing: true

                                Connections {
                                    target: Theme
                                    function onHighlightChanged() { btRadarCanvas.requestPaint(); }
                                    function onAccentChanged() { btRadarCanvas.requestPaint(); }
                                    function onTextChanged() { btRadarCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const cx = width / 2;
                                    const cy = height / 2;
                                    const maxR = Math.max(22, Math.min(cx, cy) - 6);

                                    // Concentric proximity rings (inner=connected, mid=paired, outer=nearby)
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.75).toString();
                                    ctx.lineWidth = 1;
                                    for (let r = 1; r <= 3; r++) {
                                        ctx.beginPath();
                                        ctx.arc(cx, cy, (maxR / 3) * r, 0, Math.PI * 2);
                                        ctx.stroke();
                                    }

                                    // Crosshair axes
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.45).toString();
                                    ctx.beginPath();
                                    ctx.moveTo(cx - maxR, cy);
                                    ctx.lineTo(cx + maxR, cy);
                                    ctx.moveTo(cx, cy - maxR);
                                    ctx.lineTo(cx, cy + maxR);
                                    ctx.stroke();

                                    // Active discovery sweep beam
                                    if (root.scanning) {
                                        const a = root.sweepAngle;
                                        ctx.fillStyle = Qt.rgba(Theme.highlight.r, Theme.highlight.g, Theme.highlight.b, 0.20).toString();
                                        ctx.beginPath();
                                        ctx.moveTo(cx, cy);
                                        ctx.arc(cx, cy, maxR, a - 0.6, a, false);
                                        ctx.closePath();
                                        ctx.fill();

                                        ctx.strokeStyle = Theme.highlight.toString();
                                        ctx.lineWidth = 1.5;
                                        ctx.beginPath();
                                        ctx.moveTo(cx, cy);
                                        ctx.lineTo(cx + Math.cos(a) * maxR, cy + Math.sin(a) * maxR);
                                        ctx.stroke();
                                    }

                                    // Plot Bluetooth devices on rings by link state
                                    const list = root.allDevices || [];
                                    for (let i = 0; i < list.length; i++) {
                                        const d = list[i];
                                        if (!d) continue;
                                        const ang = root.hashAngle(d.address || d.name);
                                        const ringNorm = d.connected ? 0.30 : (d.paired ? 0.62 : 0.88);
                                        const bx = cx + Math.cos(ang) * (maxR * ringNorm);
                                        const by = cy + Math.sin(ang) * (maxR * ringNorm);
                                        const isSel = root.selectedDevice !== null && root.selectedDevice.address === d.address;

                                        // Link ray from center for connected devices
                                        if (d.connected) {
                                            ctx.strokeStyle = Qt.rgba(Theme.highlight.r, Theme.highlight.g, Theme.highlight.b, 0.55).toString();
                                            ctx.lineWidth = 1;
                                            ctx.beginPath();
                                            ctx.moveTo(cx, cy);
                                            ctx.lineTo(bx, by);
                                            ctx.stroke();
                                        }

                                        ctx.fillStyle = d.connected
                                            ? Theme.highlight.toString()
                                            : (d.paired ? Theme.accentSoft.toString() : Theme.sub.toString());
                                        ctx.fillRect(bx - 2.5, by - 2.5, 5, 5);

                                        if (isSel) {
                                            ctx.strokeStyle = Theme.text.toString();
                                            ctx.lineWidth = 1.2;
                                            ctx.strokeRect(bx - 6, by - 6, 12, 12);
                                        }
                                    }

                                    // Center host adapter dot
                                    ctx.fillStyle = root.powered ? Theme.text.toString() : Theme.muted.toString();
                                    ctx.fillRect(cx - 2.5, cy - 2.5, 5, 5);
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: Theme.border
                        }

                        // Adapter telemetry HUD
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 5

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "HOST_ADAPTER"
                                    color: Theme.highlight
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: root.powered ? "[ ONLINE ]" : "[ KILLED ]"
                                    color: root.powered ? Theme.highlight : Theme.warn
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 8
                                rowSpacing: 3

                                Text {
                                    text: "CTRL"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: (root.adapter && root.adapter.name) ? String(root.adapter.name).toUpperCase() : "DEFAULT HCI0"
                                    color: Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "LINKS"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: Bluetooth.connectedCount + " ACTIVE  //  " + root.pairedCount + " PAIRED"
                                    color: Bluetooth.connected ? Theme.highlight : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "RINGS"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "IN:LINK · MID:PAIR · OUT:NEAR"
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                            }

                            Item { Layout.fillHeight: true }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: pwrMouse.containsMouse
                                        ? Theme.text
                                        : (root.powered ? Theme.highlight : Theme.warn)

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.powered ? "RF: ON [P]" : "RF: OFF [P]"
                                        color: Theme.contrastOn(parent.color)
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: pwrMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Bluetooth.togglePower()
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_2
                                        x: pwrMouse.pressed ? 2 : (pwrMouse.containsMouse ? -1 : 0)
                                        y: pwrMouse.pressed ? 2 : (pwrMouse.containsMouse ? -1 : 0)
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
                                        color: pwrMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}
                            }
                        }
                    }
                }
            }

            // TILE BTH-02: Device Matrix List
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
                                implicitWidth: b2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: b2Tag
                                    anchors.centerIn: parent
                                    text: "BTH-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "機器 // DEVICE MATRIX"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "[ " + String(root.allDevices.length).padStart(2, "0") + " ] NODES"
                                color: Theme.highlight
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

                    // Empty / Powered-off hint
                    Item {
                        visible: !root.powered || root.allDevices.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: !root.powered ? "󰂲" : ""
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 22
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: !root.powered
                                    ? "BTH-01 // RADIO POWERED OFF"
                                    : (root.scanning ? "BTH-01 // SCANNING NEARBY..." : "BTH-01 // PRESS [S] TO SCAN")
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                    }

                    ListView {
                        id: devList
                        visible: root.powered && root.allDevices.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 6
                        spacing: 5
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.allDevices

                        delegate: Rectangle {
                            id: devRow
                            required property var modelData
                            readonly property var dev: modelData
                            readonly property bool valid: dev !== null && dev !== undefined
                            readonly property bool isConn: valid && Boolean(dev.connected)
                            readonly property bool isPair: valid && Boolean(dev.paired)
                            readonly property bool isSel: valid && root.selectedDevice !== null && root.selectedDevice.address === dev.address
                            readonly property bool hasBat: valid && Boolean(dev.batteryAvailable)
                            readonly property int batPct: hasBat ? Math.round(Math.max(0, Math.min(1.0, dev.battery)) * 100) : 0
                            readonly property int batBlocks: hasBat ? Math.max(1, Math.min(4, Math.ceil(batPct / 25))) : 0

                            width: devList.width
                            height: 44
                            radius: Theme.radius
                            color: isSel ? Theme.cardAlt : (devMouse.containsMouse ? Theme.card : Theme.bg)
                            border.width: Theme.borderWidth
                            border.color: isConn ? Theme.highlight : (isSel ? Theme.text : Theme.border)

                            Rectangle {
                                visible: devRow.isConn
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: Theme.borderWidth
                                width: 3
                                color: Theme.highlight
                            }

                            MouseArea {
                                id: devMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (devRow.valid) root.selectedAddr = devRow.dev.address;
                                }
                                onDoubleClicked: {
                                    if (devRow.valid) root.toggleConnect(devRow.dev);
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: devRow.isConn ? 12 : 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    text: root.deviceGlyph(devRow.dev)
                                    color: devRow.isConn ? Theme.highlight : (devRow.isPair ? Theme.accentSoft : Theme.muted)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.deviceLabel(devRow.dev)
                                        color: devRow.isConn ? Theme.highlight : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (devRow.isConn ? "CONNECTED" : (devRow.isPair ? "PAIRED" : "NEARBY"))
                                            + " // "
                                            + (devRow.valid ? String(devRow.dev.address || "") : "--")
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                }

                                // 4-block device battery badge when available
                                Row {
                                    visible: devRow.hasBat
                                    spacing: 3

                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Repeater {
                                            model: 4
                                            Rectangle {
                                                required property int index
                                                width: 4
                                                height: 10
                                                radius: Theme.radius
                                                color: index < devRow.batBlocks
                                                    ? (devRow.batPct <= 20 ? Theme.warn : Theme.highlight)
                                                    : Theme.border
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: devRow.batPct + "%"
                                        color: devRow.batPct <= 20 ? Theme.warn : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Target Inspector (118px) + Compact Split (74px) + Link Telemetry (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 45
            spacing: 8

            // TILE BTH-03: Selected Device Inspector & Actions
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 118
                Layout.maximumHeight: 118
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: (root.selectedDevice && root.selectedDevice.connected) ? Theme.highlight : Theme.border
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
                                implicitWidth: b3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.highlight

                                Text {
                                    id: b3Tag
                                    anchors.centerIn: parent
                                    text: "BTH-03"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "接続 // TARGET LINK"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: root.statusMsg !== ""
                                text: root.statusMsg
                                color: Theme.highlight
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
                            kanji: (root.selectedDevice && root.selectedDevice.connected)
                                ? "接続"
                                : ((root.selectedDevice && root.selectedDevice.paired) ? "登録" : "新規")
                            stampColor: (root.selectedDevice && root.selectedDevice.connected) ? Theme.highlight : Theme.muted
                            stampSize: 22
                            vertical: false
                            stampRotation: -4
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 5

                            Text {
                                Layout.fillWidth: true
                                Layout.rightMargin: 32
                                text: root.deviceLabel(root.selectedDevice)
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.selectedDevice
                                    ? (String(root.selectedDevice.address || "--")
                                        + (root.selectedDevice.trusted ? " · TRUSTED" : " · UNTRUSTED")
                                        + (root.selectedDevice.batteryAvailable ? (" · BAT " + Math.round(root.selectedDevice.battery * 100) + "%") : ""))
                                    : "SELECT A DEVICE FROM MATRIX"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            RowLayout {
                                visible: root.selectedDevice !== null
                                Layout.fillWidth: true
                                spacing: 5

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: linkMouse.containsMouse
                                        ? Theme.text
                                        : ((root.selectedDevice && root.selectedDevice.connected) ? Theme.warn : Theme.highlight)

                                    Text {
                                        anchors.centerIn: parent
                                        text: (root.selectedDevice && root.selectedDevice.connected) ? "DISCONNECT" : "CONNECT"
                                        color: Theme.contrastOn(parent.color)
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: linkMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleConnect(root.selectedDevice)
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_3
                                        x: linkMouse.pressed ? 2 : (linkMouse.containsMouse ? -1 : 0)
                                        y: linkMouse.pressed ? 2 : (linkMouse.containsMouse ? -1 : 0)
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
                                        color: linkMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}

                                Rectangle {
                                    visible: root.selectedDevice !== null && !root.selectedDevice.paired
                                    implicitWidth: 46
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: pairMouse.containsMouse ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: "PAIR"
                                        color: pairMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: pairMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.pairDevice(root.selectedDevice)
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_4
                                        x: pairMouse.pressed ? 2 : (pairMouse.containsMouse ? -1 : 0)
                                        y: pairMouse.pressed ? 2 : (pairMouse.containsMouse ? -1 : 0)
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
                                        color: pairMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}

                                Rectangle {
                                    visible: root.selectedDevice !== null && root.selectedDevice.paired
                                    implicitWidth: 50
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: (root.selectedDevice && root.selectedDevice.trusted) ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: (root.selectedDevice && root.selectedDevice.trusted) ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: "TRUST"
                                        color: (root.selectedDevice && root.selectedDevice.trusted) ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: tactileMa_1
                                        hoverEnabled: true
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleTrust(root.selectedDevice)
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_fix_1
                                        x: tactileMa_1.pressed ? 2 : (tactileMa_1.containsMouse ? -1 : 0)
                                        y: tactileMa_1.pressed ? 2 : (tactileMa_1.containsMouse ? -1 : 0)
                                        Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                        Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    }
                                    Rectangle {
                                        z: -1
                                        x: 2 - tactileTx_fix_1.x
                                        y: 2 - tactileTx_fix_1.y
                                        width: parent.width
                                        height: parent.height
                                        radius: parent.radius
                                        color: tactileMa_1.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}

                                Rectangle {
                                    visible: root.selectedDevice !== null && root.selectedDevice.paired
                                    implicitWidth: root.forgetArmed ? 64 : 52
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: root.forgetArmed
                                        ? Theme.warn
                                        : (fgtMouse.containsMouse ? Theme.warn : Theme.card)
                                    border.width: 1
                                    border.color: root.forgetArmed ? Theme.warn : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.forgetArmed ? "CONFIRM?" : "FORGET"
                                        color: (root.forgetArmed || fgtMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: fgtMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.forgetSelected()
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_5
                                        x: fgtMouse.pressed ? 2 : (fgtMouse.containsMouse ? -1 : 0)
                                        y: fgtMouse.pressed ? 2 : (fgtMouse.containsMouse ? -1 : 0)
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
                                        color: fgtMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}
                            }
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC BTH-04: Locked to 74px height with no header divider
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                Layout.minimumHeight: 74
                Layout.maximumHeight: 74
                Layout.fillHeight: false
                spacing: 8

                // BTH-04A: Radio & Discovery Quick Switch
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: "BTH-04A // 電源 RADIO"
                            color: Theme.highlight
                            font.family: Theme.cjkFont
                            font.pixelSize: 9
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: root.powered ? Theme.highlight : Theme.card
                                border.width: 1
                                border.color: root.powered ? Theme.highlight : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.powered ? "PWR:ON" : "PWR:OFF"
                                    color: root.powered ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: tactileMa_2
                                    hoverEnabled: true
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Bluetooth.togglePower()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_2
                                    x: tactileMa_2.pressed ? 2 : (tactileMa_2.containsMouse ? -1 : 0)
                                    y: tactileMa_2.pressed ? 2 : (tactileMa_2.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_fix_2.x
                                    y: 2 - tactileTx_fix_2.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: tactileMa_2.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: root.scanning ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: root.scanning ? Theme.accent : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.scanning ? "SCAN:ON" : "SCAN"
                                    color: root.scanning ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: tactileMa_3
                                    hoverEnabled: true
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleScan()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_3
                                    x: tactileMa_3.pressed ? 2 : (tactileMa_3.containsMouse ? -1 : 0)
                                    y: tactileMa_3.pressed ? 2 : (tactileMa_3.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_fix_3.x
                                    y: 2 - tactileTx_fix_3.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: tactileMa_3.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }

                // BTH-04B: Primary Connected Device Battery
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: (Bluetooth.hasBattery && Bluetooth.batteryPercent <= 20) ? Theme.warn : Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "BTH-04B // 電池 BAT"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: Bluetooth.hasBattery ? (Bluetooth.batteryPercent + "%") : "--"
                                color: (Bluetooth.hasBattery && Bluetooth.batteryPercent <= 20) ? Theme.warn : Theme.highlight
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 11
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Rectangle {
                                visible: Bluetooth.hasBattery
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: 2
                                width: Math.max(4, (parent.width - 4) * (Bluetooth.batteryPercent / 100.0))
                                color: Bluetooth.batteryPercent <= 20 ? Theme.warn : Theme.highlight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Bluetooth.hasBattery
                                ? String(Bluetooth.primaryBatteryDevice.name || "CONNECTED").toUpperCase()
                                : "NO BATTERY TELEMETRY"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 7
                            font.bold: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // TILE BTH-05: Active Links & Adapter Utility Strip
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
                                implicitWidth: b5Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: b5Tag
                                    anchors.centerIn: parent
                                    text: "BTH-05"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "制御 // ACTIVE LINKS"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "[ " + String(Bluetooth.connectedCount).padStart(2, "0") + " ] LIVE"
                                color: Bluetooth.connected ? Theme.highlight : Theme.muted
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
                        spacing: 6

                        // Empty state when no devices are connected
                        Item {
                            visible: Bluetooth.connectedCount === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "󰂲"
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 20
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "NO ACTIVE BLUETOOTH LINKS"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }

                        // Connected devices quick-disconnect list
                        ListView {
                            id: connList
                            visible: Bluetooth.connectedCount > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 5
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: Bluetooth.connectedDevices

                            delegate: Rectangle {
                                id: cRow
                                required property var modelData
                                readonly property var dev: modelData
                                readonly property bool valid: dev !== null && dev !== undefined

                                width: connList.width
                                height: 32
                                radius: Theme.radius
                                color: Theme.card
                                border.width: 1
                                border.color: Theme.highlight

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    Text {
                                        text: root.deviceGlyph(cRow.dev)
                                        color: Theme.highlight
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.deviceLabel(cRow.dev).toUpperCase()
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: cRow.valid && Boolean(cRow.dev.batteryAvailable)
                                        text: (cRow.valid && cRow.dev.batteryAvailable)
                                            ? (Math.round(cRow.dev.battery * 100) + "%")
                                            : ""
                                        color: Theme.highlight
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }

                                    Rectangle {
                                        implicitWidth: 22
                                        implicitHeight: 20
                                        radius: Theme.radius
                                        color: discMouse.containsMouse ? Theme.warn : Theme.bg
                                        border.width: 1
                                        border.color: discMouse.containsMouse ? Theme.warn : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✕"
                                            color: discMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: discMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (cRow.valid) root.toggleConnect(cRow.dev);
                                            }
                                        }
                                    
                                        // Tactile lift on hover and press
                                        transform: Translate {
                                            id: tactileTx_6
                                            x: discMouse.pressed ? 2 : (discMouse.containsMouse ? -1 : 0)
                                            y: discMouse.pressed ? 2 : (discMouse.containsMouse ? -1 : 0)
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
                                            color: discMouse.containsMouse ? Theme.accent : Theme.border
                                            opacity: 0.7
                                            Behavior on color { ColorAnimation { duration: 60 } }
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
                                color: copyMacMouse.containsMouse ? Theme.highlight : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "COPY MAC"
                                    color: copyMacMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: copyMacMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.copySelectedMac()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_7
                                    x: copyMacMouse.pressed ? 2 : (copyMacMouse.containsMouse ? -1 : 0)
                                    y: copyMacMouse.pressed ? 2 : (copyMacMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_7.x
                                    y: 2 - tactileTx_7.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: copyMacMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: tuiBtnMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "TUI MANAGER"
                                    color: tuiBtnMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: tuiBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Bluetooth.closeStudio();
                                        Bluetooth.openManager();
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_8
                                    x: tuiBtnMouse.pressed ? 2 : (tuiBtnMouse.containsMouse ? -1 : 0)
                                    y: tuiBtnMouse.pressed ? 2 : (tuiBtnMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_8.x
                                    y: 2 - tactileTx_8.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: tuiBtnMouse.containsMouse ? Theme.accent : Theme.border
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
