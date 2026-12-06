import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../services"
import "../common"

// Updated 01 RADAR tab with tactical polar RF radar and compacted right tiles
Item {
    id: root

    // Hydrate from cached snapshot for instant render on open
    property var networks: Network.radarCacheNetworks
    property var savedProfiles: Network.radarCacheSaved
    property int count24: Network.radarCacheCount24
    property int count5: Network.radarCacheCount5
    property int count6: Network.radarCacheCount6
    property int openCount: Network.radarCacheOpenCount

    property var selectedNet: null
    property bool scanning: false
    property string statusMsg: ""
    property real sweepAngle: 0.0

    property bool showPassword: false
    property string sharedKey: ""
    property string qrPath: ""
    property bool qrModalOpen: false

    property string connectPass: ""
    property string hiddenSsid: ""
    property string hiddenPass: ""

    // Added Radio Spec hardware and link state
    property string radioIface: Network.radarCacheIface
    property string radioDriver: Network.radarCacheDriver
    property string radioMac: Network.radarCacheMac
    property string radioIp: Network.radarCacheIp
    property string radioGw: Network.radarCacheGw
    property string radioTxPwr: Network.radarCacheTxPwr
    property bool autoScan: false

    readonly property bool needsPassInput: root.selectedNet !== null
        && !root.selectedNet.inUse
        && root.selectedNet.security !== "OPEN"
        && !root.isKnownSsid(root.selectedNet.ssid)

    // Split nmcli terse output while keeping escaped colons intact
    function splitNmcliLine(line) {
        const out = [];
        let cur = "";
        let esc = false;
        for (let i = 0; i < line.length; i++) {
            const ch = line[i];
            if (esc) {
                cur += ch;
                esc = false;
            } else if (ch === "\\") {
                esc = true;
            } else if (ch === ":") {
                out.push(cur);
                cur = "";
            } else {
                cur += ch;
            }
        }
        out.push(cur);
        return out;
    }

    function freqToBand(freqStr) {
        const mhz = parseInt(String(freqStr || "0").replace(/[^0-9]/g, ""), 10) || 0;
        if (mhz >= 5925) return "6G";
        if (mhz >= 4900) return "5G";
        if (mhz > 0) return "2.4G";
        return "--";
    }

    function shortSecurity(sec) {
        const s = String(sec || "").toUpperCase();
        if (s === "" || s === "--") return "OPEN";
        if (s.indexOf("WPA3") !== -1 || s.indexOf("SAE") !== -1) return "WPA3";
        if (s.indexOf("WPA2") !== -1) return "WPA2";
        if (s.indexOf("WPA1") !== -1 || s.indexOf("WPA") !== -1) return "WPA";
        return s.split(" ")[0];
    }

    function signalToDbm(sig) {
        const n = Math.max(0, Math.min(100, Number(sig) || 0));
        return Math.round((n / 2) - 100);
    }

    // Deterministic radar bearing derived from BSSID or SSID
    function hashAngle(seed) {
        let h = 2166136261;
        const s = String(seed || "ap");
        for (let i = 0; i < s.length; i++) {
            h ^= s.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return ((h >>> 0) % 360) * (Math.PI / 180);
    }

    function isKnownSsid(ssid) {
        for (let i = 0; i < savedProfiles.length; i++) {
            if (savedProfiles[i].name === ssid) return true;
        }
        return false;
    }

    function activeNetwork() {
        for (let i = 0; i < networks.length; i++) {
            if (networks[i].inUse) return networks[i];
        }
        return null;
    }

    function refreshAll(doRescan) {
        scanning = true;
        if (doRescan) {
            statusMsg = "SWEEPING...";
            scanProc.command = ["nmcli", "-t", "-f", "IN-USE,SSID,BSSID,FREQ,CHAN,SIGNAL,SECURITY,RATE", "dev", "wifi", "list", "--rescan", "yes"];
        } else {
            // Read cached AP list immediately without triggering a blocking RF scan
            scanProc.command = ["nmcli", "-t", "-f", "IN-USE,SSID,BSSID,FREQ,CHAN,SIGNAL,SECURITY,RATE", "dev", "wifi", "list", "--rescan", "no"];
        }
        scanProc.running = true;
        savedProc.running = true;
        // Refresh Wi-Fi adapter hardware and link specs
        radioProc.running = true;
    }

    function connectToNetwork(ssid, password, hidden) {
        if (!ssid || ssid.trim() === "") return;
        statusMsg = "LINKING: " + ssid;
        const cmd = ["nmcli", "dev", "wifi", "connect", ssid];
        if (password && password.length > 0) {
            cmd.push("password", password);
        }
        if (hidden) {
            cmd.push("hidden", "yes");
        }
        actionProc.command = cmd;
        actionProc.running = true;
    }

    function disconnectActive() {
        const act = activeNetwork();
        if (!act) return;
        statusMsg = "DROPPING: " + act.ssid;
        actionProc.command = ["nmcli", "con", "down", act.ssid];
        actionProc.running = true;
    }

    function fetchShareCredentials(openQr) {
        const act = activeNetwork();
        if (!act) {
            statusMsg = "NO ACTIVE WIFI";
            return;
        }
        qrModalOpen = Boolean(openQr);
        keyProc.targetSsid = act.ssid;
        keyProc.command = ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", act.ssid];
        keyProc.running = true;
    }

    function copyText(val) {
        if (!val) return;
        copyProc.command = ["wl-copy", val];
        copyProc.running = true;
        statusMsg = "COPIED KEY";
    }

    Component.onCompleted: {
        if (root.networks.length > 0 && !root.selectedNet) {
            root.selectedNet = root.activeNetwork() || root.networks[0];
        }
        refreshAll(false);
    }

    // Sweep timer active only while RadarTab is mounted
    Timer {
        id: sweepTimer
        interval: 42
        repeat: true
        running: root.visible
        onTriggered: {
            root.sweepAngle = (root.sweepAngle + 0.085) % (Math.PI * 2);
            radarCanvas.requestPaint();
        }
    }

    // Wifi scan collector
    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.scanning = false;
                const lines = this.text.split("\n");
                const byKey = {};
                const list = [];
                let c24 = 0, c5 = 0, c6 = 0, cOpen = 0;

                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const parts = root.splitNmcliLine(line);
                    if (parts.length < 7) continue;

                    const inUse = parts[0] === "*";
                    const ssid = parts[1] || "<HIDDEN>";
                    const bssid = parts[2] || "00:00:00:00:00:00";
                    const freq = parts[3] || "--";
                    const chan = parseInt(parts[4], 10) || 0;
                    const signal = parseInt(parts[5], 10) || 0;
                    const security = root.shortSecurity(parts[6]);
                    const rate = parts[7] || "--";
                    const band = root.freqToBand(freq);

                    if (band === "2.4G") c24++;
                    else if (band === "5G") c5++;
                    else if (band === "6G") c6++;
                    if (security === "OPEN") cOpen++;

                    const key = ssid + "::" + band;
                    if (!byKey[key] || inUse || signal > byKey[key].signal) {
                        byKey[key] = {
                            inUse: inUse,
                            ssid: ssid,
                            bssid: bssid,
                            freq: freq,
                            chan: chan,
                            signal: signal,
                            dbm: root.signalToDbm(signal),
                            security: security,
                            rate: rate,
                            band: band,
                            angle: root.hashAngle(bssid + ssid)
                        };
                    }
                }

                const keys = Object.keys(byKey);
                for (let j = 0; j < keys.length; j++) list.push(byKey[keys[j]]);
                list.sort((a, b) => {
                    if (a.inUse !== b.inUse) return a.inUse ? -1 : 1;
                    return b.signal - a.signal;
                });

                root.networks = list;
                root.count24 = c24;
                root.count5 = c5;
                root.count6 = c6;
                root.openCount = cOpen;
                // Persist snapshot in Network singleton for instant reopen
                Network.radarCacheNetworks = list;
                Network.radarCacheCount24 = c24;
                Network.radarCacheCount5 = c5;
                Network.radarCacheCount6 = c6;
                Network.radarCacheOpenCount = cOpen;

                if (root.selectedNet) {
                    const match = list.find(n => n.ssid === root.selectedNet.ssid && n.band === root.selectedNet.band);
                    root.selectedNet = match || (list.length > 0 ? list[0] : null);
                } else if (list.length > 0) {
                    root.selectedNet = list[0];
                }

                radarCanvas.requestPaint();
                if (root.statusMsg === "SWEEPING...") root.statusMsg = "";
            }
        }
    }

    // Saved wireless profiles collector (used to check known SSIDs)
    Process {
        id: savedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "con", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                const profs = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const p = root.splitNmcliLine(line);
                    if (p.length >= 2 && p[1] === "802-11-wireless") {
                        profs.push({ name: p[0] });
                    }
                }
                root.savedProfiles = profs;
                Network.radarCacheSaved = profs;
            }
        }
    }

    // Generic nmcli action runner
    Process {
        id: actionProc
        onExited: code => {
            if (code !== 0) {
                root.statusMsg = "ERR CODE " + code;
            } else {
                root.connectPass = "";
                root.hiddenSsid = "";
                root.hiddenPass = "";
            }
            root.refreshAll(false);
        }
    }

    // On-demand Wi-Fi PSK reader and optional QR generator
    Process {
        id: keyProc
        property string targetSsid: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const psk = this.text.trim();
                root.sharedKey = psk;
                if (root.qrModalOpen && keyProc.targetSsid !== "") {
                    const payload = "WIFI:T:WPA;S:" + keyProc.targetSsid + ";P:" + psk + ";;";
                    const outFile = "/tmp/quickshell-wifi-qr.png";
                    qrProc.outPath = outFile;
                    qrProc.command = ["qrencode", "-s", "6", "-m", "1", "-o", outFile, payload];
                    qrProc.running = true;
                }
            }
        }
    }

    Process {
        id: qrProc
        property string outPath: ""
        onExited: code => {
            if (code === 0) {
                root.qrPath = "file://" + outPath + "?t=" + Date.now();
            } else {
                root.qrPath = "";
                root.statusMsg = "INSTALL QRENCODE";
            }
        }
    }

    Process { id: copyProc }

    // Optional 15s auto-rescan timer (disabled by default for zero idle cost)
    Timer {
        id: autoScanTimer
        interval: 15000
        repeat: true
        running: root.visible && root.autoScan && Network.wifiEnabled
        onTriggered: root.refreshAll(true)
    }

    // Delayed spec refresh after toggling Wi-Fi radio power
    Timer {
        id: radioDelayTimer
        interval: 700
        repeat: false
        onTriggered: root.refreshAll(false)
    }

    Connections {
        target: Network
        function onWifiEnabledChanged() {
            radioDelayTimer.restart();
        }
    }

    // Fast sysfs + ip + iw collector avoiding sequential nmcli D-Bus calls
    Process {
        id: radioProc
        command: [
            "bash", "-c",
            "iface=$(for d in /sys/class/net/*/wireless; do [ -d \"$d\" ] && basename \"${d%/wireless}\" && break; done); " +
            "if [ -z \"$iface\" ]; then echo 'IFACE=--'; exit 0; fi; " +
            "drv=$(basename \"$(readlink -f \"/sys/class/net/$iface/device/driver\" 2>/dev/null)\" 2>/dev/null); " +
            "mac=$(tr '[:lower:]' '[:upper:]' < \"/sys/class/net/$iface/address\" 2>/dev/null); " +
            "ip4=$(ip -o -4 addr show dev \"$iface\" 2>/dev/null | awk '{print $4; exit}'); " +
            "gw=$(ip -4 route show default dev \"$iface\" 2>/dev/null | awk '{print $3; exit}'); " +
            "tx=$(iw dev \"$iface\" info 2>/dev/null | awk '/txpower/{print $2 \" \" $3; exit}'); " +
            "printf 'IFACE=%s\nDRIVER=%s\nMAC=%s\nIP4=%s\nGW=%s\nTXPWR=%s\n' " +
            "\"$iface\" \"${drv:---}\" \"${mac:---}\" \"${ip4:---}\" \"${gw:---}\" \"${tx:---}\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    const eq = line.indexOf("=");
                    if (eq === -1) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1) || "--";
                    if (k === "IFACE") { root.radioIface = v; Network.radarCacheIface = v; }
                    else if (k === "DRIVER") { root.radioDriver = v; Network.radarCacheDriver = v; }
                    else if (k === "MAC") { root.radioMac = v; Network.radarCacheMac = v; }
                    else if (k === "IP4") { root.radioIp = v; Network.radarCacheIp = v; }
                    else if (k === "GW") { root.radioGw = v; Network.radarCacheGw = v; }
                    else if (k === "TXPWR") { root.radioTxPwr = v; Network.radarCacheTxPwr = v; }
                }
            }
        }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Tactical RF Radar + Detected Networks
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 58
            spacing: 10

            // TILE RAD-01: Tactical polar RF radar and signal intercept HUD
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 162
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
                                implicitWidth: r1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: r1Tag
                                    anchors.centerIn: parent
                                    text: "RAD-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "走査 // RF RADAR"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: Theme.trackingNormal
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.scanning ? "PASSIVE SWEEP" : ("NODES:" + String(root.networks.length).padStart(2, "0"))
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            Rectangle {
                                implicitWidth: scanBtnTxt.implicitWidth + 10
                                implicitHeight: 18
                                radius: Theme.radius
                                color: scanBtnMouse.containsMouse ? Theme.accent : Theme.bg
                                border.width: 1
                                border.color: root.scanning ? Theme.accent : Theme.border

                                Text {
                                    id: scanBtnTxt
                                    anchors.centerIn: parent
                                    text: root.scanning ? "SCAN..." : "RESCAN [R]"
                                    color: scanBtnMouse.containsMouse ? Theme.contrastOn(parent.color) : (root.scanning ? Theme.accent : Theme.text)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: scanBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.refreshAll(true)
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_1
                                    x: scanBtnMouse.pressed ? 2 : (scanBtnMouse.containsMouse ? -1 : 0)
                                    y: scanBtnMouse.pressed ? 2 : (scanBtnMouse.containsMouse ? -1 : 0)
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
                                    color: scanBtnMouse.containsMouse ? Theme.accent : Theme.border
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

                    // Radar scope (left) + Intercept telemetry (right)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 6
                        spacing: 10

                        // Circular polar radar canvas
                        Item {
                            Layout.preferredWidth: 120
                            Layout.fillHeight: true

                            Canvas {
                                id: radarCanvas
                                anchors.fill: parent
                                antialiasing: true

                                Connections {
                                    target: Theme
                                    function onAccentChanged() { radarCanvas.requestPaint(); }
                                    function onTextChanged() { radarCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const cx = width / 2;
                                    const cy = height / 2;
                                    const maxR = Math.max(20, Math.min(cx, cy) - 6);

                                    // Concentric dBm range rings
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.75).toString();
                                    ctx.lineWidth = 1;
                                    for (let r = 1; r <= 3; r++) {
                                        ctx.beginPath();
                                        ctx.arc(cx, cy, (maxR / 3) * r, 0, Math.PI * 2);
                                        ctx.stroke();
                                    }

                                    // Crosshair axes
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.5).toString();
                                    ctx.beginPath();
                                    ctx.moveTo(cx - maxR, cy);
                                    ctx.lineTo(cx + maxR, cy);
                                    ctx.moveTo(cx, cy - maxR);
                                    ctx.lineTo(cx, cy + maxR);
                                    ctx.stroke();

                                    // Rotating sweep wedge
                                    const a = root.sweepAngle;
                                    ctx.fillStyle = Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18).toString();
                                    ctx.beginPath();
                                    ctx.moveTo(cx, cy);
                                    ctx.arc(cx, cy, maxR, a - 0.55, a, false);
                                    ctx.closePath();
                                    ctx.fill();

                                    // Sweep leading beam
                                    ctx.strokeStyle = Theme.accent.toString();
                                    ctx.lineWidth = 1.5;
                                    ctx.beginPath();
                                    ctx.moveTo(cx, cy);
                                    ctx.lineTo(cx + Math.cos(a) * maxR, cy + Math.sin(a) * maxR);
                                    ctx.stroke();

                                    // Plot AP blips by signal proximity and BSSID bearing
                                    const list = root.networks || [];
                                    for (let i = 0; i < list.length; i++) {
                                        const n = list[i];
                                        const norm = Math.max(0.15, Math.min(0.92, 1.0 - (n.signal / 110.0)));
                                        const bx = cx + Math.cos(n.angle) * (maxR * norm);
                                        const by = cy + Math.sin(n.angle) * (maxR * norm);
                                        const isSel = root.selectedNet !== null
                                            && root.selectedNet.ssid === n.ssid
                                            && root.selectedNet.band === n.band;

                                        ctx.fillStyle = n.inUse
                                            ? Theme.accent.toString()
                                            : (n.security === "OPEN" ? Theme.warn.toString() : Theme.accentSoft.toString());
                                        ctx.fillRect(bx - 2.5, by - 2.5, 5, 5);

                                        if (isSel) {
                                            ctx.strokeStyle = Theme.text.toString();
                                            ctx.lineWidth = 1.2;
                                            ctx.strokeRect(bx - 6, by - 6, 12, 12);
                                        }
                                    }

                                    // Center node dot
                                    ctx.fillStyle = Theme.text.toString();
                                    ctx.fillRect(cx - 2, cy - 2, 4, 4);
                                }
                            }
                        }

                        // Vertical divider
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: Theme.border
                        }

                        // Signal intercept telemetry HUD
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "SIG_INTERCEPT"
                                    color: Theme.accent
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: root.selectedNet ? (root.selectedNet.inUse ? "[ LOCKED ]" : "[ TRACKING ]") : "[ IDLE ]"
                                    color: (root.selectedNet && root.selectedNet.inUse) ? Theme.accent : Theme.sub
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
                                    text: "BSSID"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.selectedNet ? root.selectedNet.bssid : "--:--:--:--:--:--"
                                    color: Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "RF / TX"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.selectedNet ? (root.selectedNet.freq + " // " + root.selectedNet.rate) : "--"
                                    color: Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "CIPHER"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.selectedNet
                                        ? (root.selectedNet.security + " // " + root.selectedNet.dbm + " dBm [" + root.selectedNet.signal + "%]")
                                        : "--"
                                    color: (root.selectedNet && root.selectedNet.security === "OPEN") ? Theme.warn : Theme.accentSoft
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                            }

                            Item { Layout.fillHeight: true }

                            // Bottom band & exposure strip
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 20
                                radius: Theme.radius
                                color: Theme.card
                                border.width: 1
                                border.color: Theme.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    spacing: 8

                                    Text {
                                        text: "2.4G:" + String(root.count24).padStart(2, "0")
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                    Text {
                                        text: "5G:" + String(root.count5).padStart(2, "0")
                                        color: Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                    Text {
                                        visible: root.count6 > 0
                                        text: "6G:" + String(root.count6).padStart(2, "0")
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: "OPEN:" + String(root.openCount).padStart(2, "0")
                                        color: root.openCount > 0 ? Theme.warn : Theme.muted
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

            // TILE RAD-02: Detected Wi-Fi networks list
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
                                implicitWidth: r2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: r2Tag
                                    anchors.centerIn: parent
                                    text: "RAD-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "周辺 // DETECTED NETWORKS"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: Theme.trackingNormal
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "[ " + String(root.networks.length).padStart(2, "0") + " ] AP"
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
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
                        id: netList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 6
                        spacing: 5
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.networks

                        delegate: Rectangle {
                            id: netRow
                            required property var modelData
                            readonly property bool isSel: root.selectedNet !== null
                                && root.selectedNet.ssid === modelData.ssid
                                && root.selectedNet.band === modelData.band
                            readonly property int litBars: Math.max(1, Math.min(5, Math.ceil(modelData.signal / 20)))

                            width: netList.width
                            height: 44
                            radius: Theme.radius
                            color: isSel ? Theme.cardAlt : (rowMouse.containsMouse ? Theme.card : Theme.bg)
                            border.width: Theme.borderWidth
                            border.color: modelData.inUse ? Theme.accent : (isSel ? Theme.text : Theme.border)

                            Rectangle {
                                visible: netRow.modelData.inUse
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: Theme.borderWidth
                                width: 3
                                color: Theme.accent
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: netRow.modelData.inUse ? 12 : 8
                                anchors.rightMargin: 8
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            Layout.fillWidth: true
                                            text: netRow.modelData.ssid
                                            color: netRow.modelData.inUse ? Theme.accent : Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            implicitWidth: bandLbl.implicitWidth + 6
                                            implicitHeight: 14
                                            radius: Theme.radius
                                            color: netRow.modelData.band === "5G" ? Theme.accent : Theme.card
                                            border.width: 1
                                            border.color: Theme.border

                                            Text {
                                                id: bandLbl
                                                anchors.centerIn: parent
                                                text: netRow.modelData.band
                                                color: netRow.modelData.band === "5G" ? Theme.contrastOn(parent.color) : Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "CH " + String(netRow.modelData.chan).padStart(2, "0")
                                            + " // " + netRow.modelData.security
                                            + " // " + netRow.modelData.dbm + " dBm"
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                }

                                // 5-segment brutalist signal gauge
                                Row {
                                    spacing: 2
                                    Repeater {
                                        model: 5
                                        Rectangle {
                                            required property int index
                                            width: 4
                                            height: 6 + (index * 3)
                                            anchors.bottom: parent.bottom
                                            radius: Theme.radius
                                            color: index < netRow.litBars
                                                ? (netRow.modelData.inUse ? Theme.accent : Theme.accentSoft)
                                                : Theme.border
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedNet = netRow.modelData;
                                    root.connectPass = "";
                                    radarCanvas.requestPaint();
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Compacted Target Link + Compacted Share/Hidden + Reserved space
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 42
            spacing: 8

            // TILE RAD-03: Compacted selected / active network card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.needsPassInput ? 128 : 102
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: (root.selectedNet && root.selectedNet.inUse) ? Theme.accent : Theme.border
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
                                implicitWidth: r3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: r3Tag
                                    anchors.centerIn: parent
                                    text: "RAD-03"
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
                            kanji: (root.selectedNet && root.selectedNet.inUse) ? "接続" : "待機"
                            stampColor: (root.selectedNet && root.selectedNet.inUse) ? Theme.accent : Theme.muted
                            stampSize: 22
                            vertical: false
                            stampRotation: -4
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                Layout.rightMargin: 32
                                text: root.selectedNet ? root.selectedNet.ssid : "NO NETWORK SELECTED"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: root.selectedNet !== null
                                Layout.fillWidth: true
                                text: root.selectedNet
                                    ? (root.selectedNet.band + " · CH " + root.selectedNet.chan
                                        + " · " + root.selectedNet.signal + "% (" + root.selectedNet.dbm + " dBm)"
                                        + " · " + root.selectedNet.security)
                                    : ""
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: root.needsPassInput
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: Theme.card
                                border.width: 1
                                border.color: passInput.activeFocus ? Theme.accent : Theme.border

                                TextInput {
                                    id: passInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    verticalAlignment: Text.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    clip: true
                                    text: root.connectPass
                                    onTextChanged: root.connectPass = text
                                    onAccepted: root.connectToNetwork(root.selectedNet.ssid, root.connectPass, false)

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "PASSWORD..."
                                        color: Theme.muted
                                        font: passInput.font
                                        visible: passInput.text.length === 0
                                    }
                                }
                            }

                            Rectangle {
                                visible: root.selectedNet !== null
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: connBtnMouse.containsMouse
                                    ? Theme.text
                                    : ((root.selectedNet && root.selectedNet.inUse) ? Theme.warn : Theme.accent)

                                Text {
                                    anchors.centerIn: parent
                                    text: (root.selectedNet && root.selectedNet.inUse) ? "DISCONNECT" : "CONNECT"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingNormal
                                }

                                MouseArea {
                                    id: connBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!root.selectedNet) return;
                                        if (root.selectedNet.inUse) {
                                            root.disconnectActive();
                                        } else {
                                            root.connectToNetwork(root.selectedNet.ssid, root.connectPass, false);
                                        }
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_2
                                    x: connBtnMouse.pressed ? 2 : (connBtnMouse.containsMouse ? -1 : 0)
                                    y: connBtnMouse.pressed ? 2 : (connBtnMouse.containsMouse ? -1 : 0)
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
                                    color: connBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC: Share Wi-Fi (RAD-05) + Hidden SSID (RAD-06) with no header divider
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 102
                Layout.fillHeight: false
                spacing: 8

                // TILE RAD-05: Compact Share Wi-Fi key & QR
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
                        anchors.margins: 7
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: "RAD-05 // 共有 SHARE"
                            color: Theme.accent
                            font.family: Theme.cjkFont
                            font.pixelSize: 9
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.sharedKey !== ""
                                ? (root.showPassword ? root.sharedKey : "••••••••••••")
                                : "KEY: ON DEMAND"
                            color: root.sharedKey !== "" ? Theme.text : Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 20
                                radius: Theme.radius
                                color: revealMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.showPassword ? "HIDE" : "KEY"
                                    color: revealMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: revealMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.showPassword = !root.showPassword;
                                        if (root.showPassword && root.sharedKey === "") {
                                            root.fetchShareCredentials(false);
                                        }
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_3
                                    x: revealMouse.pressed ? 2 : (revealMouse.containsMouse ? -1 : 0)
                                    y: revealMouse.pressed ? 2 : (revealMouse.containsMouse ? -1 : 0)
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
                                    color: revealMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 20
                                radius: Theme.radius
                                color: copyKeyMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "COPY"
                                    color: copyKeyMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: copyKeyMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.sharedKey === "") root.fetchShareCredentials(false);
                                        else root.copyText(root.sharedKey);
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_4
                                    x: copyKeyMouse.pressed ? 2 : (copyKeyMouse.containsMouse ? -1 : 0)
                                    y: copyKeyMouse.pressed ? 2 : (copyKeyMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_fix_4.x
                                    y: 2 - tactileTx_fix_4.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: copyKeyMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 20
                            radius: Theme.radius
                            color: qrBtnMouse.containsMouse ? Theme.text : Theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: "SHOW QR"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: qrBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.fetchShareCredentials(true)
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_fix_5
                                x: qrBtnMouse.pressed ? 2 : (qrBtnMouse.containsMouse ? -1 : 0)
                                y: qrBtnMouse.pressed ? 2 : (qrBtnMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_fix_5.x
                                y: 2 - tactileTx_fix_5.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: qrBtnMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}
                    }
                }

                // TILE RAD-06: Compact Connect to hidden SSID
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
                        anchors.margins: 7
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: "RAD-06 // 隠 HIDDEN"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 9
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 20
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: hidSsidInput.activeFocus ? Theme.accent : Theme.border

                            TextInput {
                                id: hidSsidInput
                                anchors.fill: parent
                                anchors.leftMargin: 5
                                anchors.rightMargin: 5
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                clip: true
                                text: root.hiddenSsid
                                onTextChanged: root.hiddenSsid = text

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "SSID..."
                                    color: Theme.muted
                                    font: hidSsidInput.font
                                    visible: hidSsidInput.text.length === 0
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 20
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: hidPassInput.activeFocus ? Theme.accent : Theme.border

                            TextInput {
                                id: hidPassInput
                                anchors.fill: parent
                                anchors.leftMargin: 5
                                anchors.rightMargin: 5
                                verticalAlignment: Text.AlignVCenter
                                echoMode: TextInput.Password
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                clip: true
                                text: root.hiddenPass
                                onTextChanged: root.hiddenPass = text
                                onAccepted: root.connectToNetwork(root.hiddenSsid, root.hiddenPass, true)

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "PASS..."
                                    color: Theme.muted
                                    font: hidPassInput.font
                                    visible: hidPassInput.text.length === 0
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 20
                            radius: Theme.radius
                            color: joinHidMouse.containsMouse ? Theme.accent : Theme.card
                            border.width: 1
                            border.color: Theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: "JOIN HIDDEN"
                                color: joinHidMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: joinHidMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.connectToNetwork(root.hiddenSsid, root.hiddenPass, true)
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_fix_6
                                x: joinHidMouse.pressed ? 2 : (joinHidMouse.containsMouse ? -1 : 0)
                                y: joinHidMouse.pressed ? 2 : (joinHidMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_fix_6.x
                                y: 2 - tactileTx_fix_6.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: joinHidMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}
                    }
                }
            }

            // TILE RAD-04: Wi-Fi adapter hardware spec and RF quick-switch
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Network.wifiEnabled ? Theme.border : Theme.warn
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
                                implicitWidth: r4Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Network.wifiEnabled ? Theme.text : Theme.warn

                                Text {
                                    id: r4Tag
                                    anchors.centerIn: parent
                                    text: "RAD-04"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "機器 // RADIO SPEC"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: Network.wifiEnabled ? "RF:ACTIVE" : "RF:KILLED"
                                color: Network.wifiEnabled ? Theme.accent : Theme.warn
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

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 4

                            Text {
                                text: "IFACE // DRV"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.radioIface + " // " + root.radioDriver
                                color: Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "ACTIVE MAC"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.radioMac
                                color: Theme.accentSoft
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "LOCAL IPv4"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.radioIp
                                color: Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "GATEWAY"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.radioGw
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "TX POWER"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.radioTxPwr
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Bottom RF quick-controls strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: rfBtnMouse.containsMouse
                                    ? Theme.text
                                    : (Network.wifiEnabled ? Theme.accent : Theme.warn)

                                Text {
                                    anchors.centerIn: parent
                                    text: Network.wifiEnabled ? "RF: ON" : "RF: OFF"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: rfBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Network.toggleWifi();
                                        radioDelayTimer.restart();
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_7
                                    x: rfBtnMouse.pressed ? 2 : (rfBtnMouse.containsMouse ? -1 : 0)
                                    y: rfBtnMouse.pressed ? 2 : (rfBtnMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_fix_7.x
                                    y: 2 - tactileTx_fix_7.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: rfBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: root.autoScan
                                    ? Theme.accent
                                    : (autoBtnMouse.containsMouse ? Theme.border : Theme.card)
                                border.width: 1
                                border.color: root.autoScan ? Theme.accent : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.autoScan ? "AUTO: 15S" : "AUTO: OFF"
                                    color: root.autoScan ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: autoBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.autoScan = !root.autoScan
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_8
                                    x: autoBtnMouse.pressed ? 2 : (autoBtnMouse.containsMouse ? -1 : 0)
                                    y: autoBtnMouse.pressed ? 2 : (autoBtnMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_fix_8.x
                                    y: 2 - tactileTx_fix_8.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: autoBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: copyIpMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "COPY IP"
                                    color: copyIpMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: copyIpMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const cleanIp = String(root.radioIp || "").split("/")[0];
                                        if (cleanIp && cleanIp !== "--") {
                                            root.copyText(cleanIp);
                                            root.statusMsg = "COPIED IP";
                                        }
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_fix_9
                                    x: copyIpMouse.pressed ? 2 : (copyIpMouse.containsMouse ? -1 : 0)
                                    y: copyIpMouse.pressed ? 2 : (copyIpMouse.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_fix_9.x
                                    y: 2 - tactileTx_fix_9.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: copyIpMouse.containsMouse ? Theme.accent : Theme.border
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

    // Inline brutalist QR modal overlay
    Rectangle {
        visible: root.qrModalOpen
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.72)
        z: 20

        MouseArea {
            anchors.fill: parent
            onClicked: root.qrModalOpen = false
        }

        Rectangle {
            width: 240
            height: 274
            anchors.centerIn: parent
            radius: Theme.radius
            color: Theme.bg
            border.width: Theme.borderWidth
            border.color: Theme.accent

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: "QR // " + (root.activeNetwork() ? root.activeNetwork().ssid : "WIFI")
                        color: Theme.accent
                        font.family: Theme.codeTagFont
                        font.pixelSize: 10
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        text: "✕"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.qrModalOpen = false
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: "#ffffff"
                    border.width: Theme.borderWidth
                    border.color: Theme.text

                    Image {
                        anchors.fill: parent
                        anchors.margins: 8
                        source: root.qrPath
                        fillMode: Image.PreserveAspectFit
                        smooth: false
                        cache: false
                        visible: root.qrPath !== ""
                    }

                    Text {
                        visible: root.qrPath === ""
                        anchors.centerIn: parent
                        text: "QRENCODE NOT FOUND"
                        color: "#000000"
                        font.family: Theme.codeTagFont
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }
    }
}
