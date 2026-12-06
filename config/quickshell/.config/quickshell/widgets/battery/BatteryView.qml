import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../services"
import "../common"

// Updated BatteryView: fixed EPP/profile mismatch, compacted PWR-04 to 72px, added PWR-05 Drain & Thermals
Item {
    id: root

    property var wattHistory: Battery.studioWattHistory
    property var spec: Battery.studioCache
    property var topDrain: []
    property string statusMsg: ""
    property bool suspendArmed: false

    readonly property int pct: Battery.capacity
    readonly property bool isCharging: Battery.charging
    readonly property bool isFull: Battery.full
    readonly property bool isCrit: !isCharging && !isFull && pct <= 15
    readonly property bool isLow: !isCharging && !isFull && pct <= 30

    readonly property color accentState: {
        if (isCharging || isFull) return Theme.accent;
        if (isCrit) return Theme.warn;
        if (isLow) return Theme.accentWarn2;
        return Theme.accent;
    }

    readonly property real liveWatts: {
        const s = Number(spec.watts || 0);
        if (s > 0) return s;
        return Number(Battery.powerWatts || 0);
    }

    readonly property real peakWatts: {
        let p = liveWatts;
        for (let i = 0; i < wattHistory.length; i++) {
            p = Math.max(p, Number(wattHistory[i] || 0));
        }
        return p;
    }

    readonly property real avgWatts: {
        if (!wattHistory || wattHistory.length === 0) return liveWatts;
        let sum = 0;
        for (let i = 0; i < wattHistory.length; i++) sum += Number(wattHistory[i] || 0);
        return sum / wattHistory.length;
    }

    readonly property int healthPct: {
        const h = Number(spec.health || 0);
        if (h > 0) return Math.min(100, Math.round(h));
        return 100;
    }

    readonly property string lidMode: spec.lidMode || "auto"
    readonly property string perfBadge: spec.epp && spec.epp !== "--"
        ? ("EPP: " + String(spec.epp).toUpperCase().replace(/_/g, " "))
        : ("GOV: " + String(spec.gov || "--").toUpperCase())
    readonly property int cpuTemp: Number(spec.tempC || 0)

    function formatEta(hours) {
        if (!hours || !isFinite(hours) || hours <= 0 || hours > 99) return "--";
        const totalMin = Math.round(hours * 60);
        const h = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        return h > 0 ? (h + "H " + String(m).padStart(2, "0") + "M") : (m + "M");
    }

    // Use smoothed average power once 3+ samples exist to prevent erratic ETA jumps
    readonly property string etaText: {
        if (isFull) return "FULL";
        const w = (wattHistory && wattHistory.length >= 3 && avgWatts > 0.2) ? avgWatts : liveWatts;
        const eNow = Number(spec.energyNowWh || 0);
        const eFull = Number(spec.energyFullWh || 0);
        if (w <= 0.1 || eFull <= 0) return "--";
        if (isCharging) return formatEta(Math.max(0, eFull - eNow) / w);
        return formatEta(eNow / w);
    }

    function refreshAll() {
        Battery.refresh();
        if (!sysfsProc.running) sysfsProc.running = true;
    }

    function setLidMode(mode) {
        lidProc.command = [
            "bash", "-c",
            "mkdir -p \"$HOME/.local/state/quickshell\" && printf '%s\n' \"$1\" > \"$HOME/.local/state/quickshell/lid-mode\"",
            "bash", mode
        ];
        lidProc.running = true;
        const next = Object.assign({}, spec, { lidMode: mode });
        spec = next;
        Battery.studioCache = next;
        statusMsg = "LID -> " + mode.toUpperCase();
    }

    function triggerSuspend() {
        if (!suspendArmed) {
            suspendArmed = true;
            suspendResetTimer.restart();
            return;
        }
        suspendArmed = false;
        Battery.closeStudio();
        Quickshell.execDetached(["systemctl", "suspend"]);
    }

    Component.onCompleted: refreshAll()

    // Live 2s telemetry sampler active only while BatteryStudio is mounted
    Timer {
        id: sampleTimer
        interval: 2000
        repeat: true
        running: root.visible
        onTriggered: root.refreshAll()
    }

    // Short delay refresh after changing power profile so EPP updates immediately
    Timer {
        id: profileRefreshTimer
        interval: 260
        repeat: false
        onTriggered: root.refreshAll()
    }

    Timer {
        id: suspendResetTimer
        interval: 3000
        repeat: false
        onTriggered: root.suspendArmed = false
    }

    // Single-call sysfs battery, AC, EPP/governor, CPU temp, lid-mode, and top CPU drain reader
    Process {
        id: sysfsProc
        command: [
            "bash", "-c",
            "bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1); " +
            "ac=$(cat /sys/class/power_supply/AC*/online /sys/class/power_supply/ADP*/online 2>/dev/null | head -n1); " +
            "gov=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null); " +
            "epp=$(cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference 2>/dev/null); " +
            "lid=$(tr -d '[:space:]' < \"$HOME/.local/state/quickshell/lid-mode\" 2>/dev/null); " +
            "temp=0; " +
            "for z in /sys/class/thermal/thermal_zone*; do " +
            "  [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue; " +
            "  t=$(cat \"$z/type\" 2>/dev/null); " +
            "  case \"$t\" in *pkg*|*cpu*|*Tctl*|*core*|*acpitz*) " +
            "    raw=$(cat \"$z/temp\" 2>/dev/null || echo 0); " +
            "    if [ \"$raw\" -gt 1000 ] 2>/dev/null; then temp=$((raw / 1000)); break; fi ;; " +
            "  esac; " +
            "done; " +
            "if [ \"$temp\" = \"0\" ]; then " +
            "  raw=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo 0); " +
            "  [ \"$raw\" -gt 1000 ] 2>/dev/null && temp=$((raw / 1000)); " +
            "fi; " +
            "v=0; p=0; en=0; ef=0; ed=0; cyc='--'; tech='Li-ion'; st='Unknown'; " +
            "if [ -n \"$bat\" ]; then " +
            "  v=$(cat \"$bat/voltage_now\" 2>/dev/null || echo 0); " +
            "  p=$(cat \"$bat/power_now\" 2>/dev/null || echo 0); " +
            "  c=$(cat \"$bat/current_now\" 2>/dev/null || echo 0); " +
            "  en=$(cat \"$bat/energy_now\" 2>/dev/null || echo 0); " +
            "  ef=$(cat \"$bat/energy_full\" 2>/dev/null || echo 0); " +
            "  ed=$(cat \"$bat/energy_full_design\" 2>/dev/null || echo 0); " +
            "  if [ \"$ef\" = \"0\" ]; then " +
            "    cn=$(cat \"$bat/charge_now\" 2>/dev/null || echo 0); " +
            "    cf=$(cat \"$bat/charge_full\" 2>/dev/null || echo 0); " +
            "    cd=$(cat \"$bat/charge_full_design\" 2>/dev/null || echo 0); " +
            "    en=$((cn * v / 1000000)); ef=$((cf * v / 1000000)); ed=$((cd * v / 1000000)); " +
            "  fi; " +
            "  if [ \"$p\" = \"0\" ] && [ \"$c\" != \"0\" ] && [ \"$v\" != \"0\" ]; then p=$((c * v / 1000000)); fi; " +
            "  cyc=$(cat \"$bat/cycle_count\" 2>/dev/null || echo '--'); " +
            "  tech=$(cat \"$bat/technology\" 2>/dev/null || echo 'Li-ion'); " +
            "  st=$(cat \"$bat/status\" 2>/dev/null || echo 'Unknown'); " +
            "fi; " +
            "printf 'V=%s\nP=%s\nEN=%s\nEF=%s\nED=%s\nCYC=%s\nTECH=%s\nST=%s\nAC=%s\nGOV=%s\nEPP=%s\nTEMP=%s\nLID=%s\n' " +
            "\"$v\" \"$p\" \"$en\" \"$ef\" \"$ed\" \"$cyc\" \"$tech\" \"$st\" \"${ac:-0}\" \"${gov:---}\" \"${epp:---}\" \"$temp\" \"${lid:-auto}\"; " +
            "ps -eo comm=,%cpu= --sort=-%cpu 2>/dev/null | awk 'NR<=4{printf \"PROC=%s|%s\\n\", $1, $2}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const kv = {};
                const procs = [];
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    if (line.indexOf("PROC=") === 0) {
                        const parts = line.slice(5).split("|");
                        if (parts.length >= 2) {
                            procs.push({
                                name: parts[0],
                                cpu: parseFloat(parts[1]) || 0.0
                            });
                        }
                        continue;
                    }
                    const eq = line.indexOf("=");
                    if (eq !== -1) kv[line.slice(0, eq)] = line.slice(eq + 1);
                }

                const vUv = parseFloat(kv.V || "0") || 0;
                const pUw = parseFloat(kv.P || "0") || 0;
                const enUwh = parseFloat(kv.EN || "0") || 0;
                const efUwh = parseFloat(kv.EF || "0") || 0;
                const edUwh = parseFloat(kv.ED || "0") || 0;

                const volts = vUv > 0 ? (vUv / 1000000.0) : 0;
                const watts = pUw > 0 ? (pUw / 1000000.0) : Number(Battery.powerWatts || 0);
                const amps = (volts > 0 && watts > 0) ? (watts / volts) : 0;
                const energyNowWh = enUwh / 1000000.0;
                const energyFullWh = efUwh / 1000000.0;
                const energyDesignWh = edUwh / 1000000.0;
                const health = energyDesignWh > 0 ? Math.min(100, (energyFullWh / energyDesignWh) * 100.0) : 100;

                const nextSpec = {
                    volts: volts,
                    watts: watts,
                    amps: amps,
                    energyNowWh: energyNowWh,
                    energyFullWh: energyFullWh,
                    energyDesignWh: energyDesignWh,
                    health: health,
                    cycles: kv.CYC && kv.CYC !== "0" ? kv.CYC : "N/A",
                    tech: kv.TECH || "Li-ion",
                    status: kv.ST || "Unknown",
                    acOnline: kv.AC === "1",
                    gov: kv.GOV || "--",
                    epp: kv.EPP || "--",
                    tempC: parseInt(kv.TEMP || "0", 10) || 0,
                    lidMode: kv.LID || "auto"
                };

                root.spec = nextSpec;
                root.topDrain = procs;
                Battery.studioCache = nextSpec;

                const hist = root.wattHistory ? root.wattHistory.slice() : [];
                hist.push(Number(watts.toFixed(2)));
                if (hist.length > 30) hist.shift();
                root.wattHistory = hist;
                Battery.studioWattHistory = hist;

                waveCanvas.requestPaint();
                gaugeCanvas.requestPaint();
            }
        }
    }

    Process { id: lidProc }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Live Wattage Oscilloscope + Cell Reactor Visual Gauge
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 56
            spacing: 10

            // TILE PWR-01: Real-time Stepped Wattage Oscilloscope
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 192
                Layout.maximumHeight: 192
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
                                implicitWidth: p1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: p1Tag
                                    anchors.centerIn: parent
                                    text: "PWR-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "電力 // POWER WAVEFORM"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: (root.isCharging ? "+" : "-") + root.liveWatts.toFixed(1) + "W  ·  AVG " + root.avgWatts.toFixed(1) + "W  ·  PK " + root.peakWatts.toFixed(1) + "W"
                                color: root.accentState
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
                            id: waveCanvas
                            anchors.fill: parent
                            anchors.margins: 8
                            antialiasing: false

                            Connections {
                                target: Theme
                                function onAccentChanged() { waveCanvas.requestPaint(); }
                                function onTextChanged() { waveCanvas.requestPaint(); }
                            }

                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);

                                const padL = 30;
                                const padR = 8;
                                const padT = 8;
                                const padB = 18;
                                const plotW = Math.max(20, width - padL - padR);
                                const plotH = Math.max(20, height - padT - padB);

                                const data = root.wattHistory || [];
                                const maxW = Math.max(15.0, Math.ceil((root.peakWatts * 1.25) / 5.0) * 5.0);

                                ctx.font = "bold 8px JetBrainsMono Nerd Font";
                                ctx.textAlign = "right";
                                for (let g = 0; g <= 3; g++) {
                                    const frac = g / 3;
                                    const gy = padT + Math.round(plotH * frac) + 0.5;
                                    const val = Math.round(maxW * (1.0 - frac));

                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.55).toString();
                                    ctx.lineWidth = 1;
                                    ctx.beginPath();
                                    ctx.moveTo(padL, gy);
                                    ctx.lineTo(padL + plotW, gy);
                                    ctx.stroke();

                                    ctx.fillStyle = Theme.muted.toString();
                                    ctx.fillText(val + "W", padL - 4, gy + 3);
                                }

                                for (let v = 0; v <= 5; v++) {
                                    const vx = padL + Math.round((plotW / 5) * v) + 0.5;
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.35).toString();
                                    ctx.beginPath();
                                    ctx.moveTo(vx, padT);
                                    ctx.lineTo(vx, padT + plotH);
                                    ctx.stroke();
                                }

                                if (data.length === 0) return;

                                const slots = 30;
                                const stepX = plotW / (slots - 1);
                                const startSlot = Math.max(0, slots - data.length);
                                const strokeCol = (!root.isCharging && root.liveWatts >= 25) ? Theme.warn : root.accentState;

                                const pts = [];
                                for (let i = 0; i < data.length; i++) {
                                    const x = padL + (startSlot + i) * stepX;
                                    const norm = Math.max(0, Math.min(1, Number(data[i] || 0) / maxW));
                                    const y = padT + plotH - (norm * plotH);
                                    pts.push({ x: x, y: y });
                                }

                                ctx.fillStyle = Qt.rgba(strokeCol.r, strokeCol.g, strokeCol.b, 0.20).toString();
                                ctx.beginPath();
                                ctx.moveTo(pts[0].x, padT + plotH);
                                ctx.lineTo(pts[0].x, pts[0].y);
                                for (let i = 1; i < pts.length; i++) {
                                    ctx.lineTo(pts[i].x, pts[i - 1].y);
                                    ctx.lineTo(pts[i].x, pts[i].y);
                                }
                                ctx.lineTo(pts[pts.length - 1].x, padT + plotH);
                                ctx.closePath();
                                ctx.fill();

                                ctx.strokeStyle = strokeCol.toString();
                                ctx.lineWidth = 2;
                                ctx.beginPath();
                                ctx.moveTo(pts[0].x, pts[0].y);
                                for (let i = 1; i < pts.length; i++) {
                                    ctx.lineTo(pts[i].x, pts[i - 1].y);
                                    ctx.lineTo(pts[i].x, pts[i].y);
                                }
                                ctx.stroke();

                                const last = pts[pts.length - 1];
                                ctx.fillStyle = Theme.text.toString();
                                ctx.fillRect(last.x - 3, last.y - 3, 6, 6);
                                ctx.fillStyle = strokeCol.toString();
                                ctx.fillRect(last.x - 1.5, last.y - 1.5, 3, 3);

                                ctx.fillStyle = Theme.sub.toString();
                                ctx.textAlign = "left";
                                ctx.fillText("-60S", padL, height - 3);
                                ctx.textAlign = "right";
                                ctx.fillText("LIVE (2S)", padL + plotW, height - 3);
                            }
                        }
                    }
                }
            }

            // TILE PWR-02: Cell Reactor Dual-Ring Gauge & 20-Block Industrial Charge Matrix
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.isCrit ? Theme.warn : Theme.border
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
                                implicitWidth: p2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: p2Tag
                                    anchors.centerIn: parent
                                    text: "PWR-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "電池 // CELL REACTOR"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "ETA // " + root.etaText
                                color: root.accentState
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

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 10
                        spacing: 12

                        Item {
                            Layout.preferredWidth: 146
                            Layout.fillHeight: true

                            Canvas {
                                id: gaugeCanvas
                                anchors.fill: parent
                                antialiasing: true

                                Connections {
                                    target: Battery
                                    function onCapacityChanged() { gaugeCanvas.requestPaint(); }
                                    function onChargingChanged() { gaugeCanvas.requestPaint(); }
                                }

                                Connections {
                                    target: Theme
                                    function onAccentChanged() { gaugeCanvas.requestPaint(); }
                                    function onTextChanged() { gaugeCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const cx = width / 2;
                                    const cy = height / 2;
                                    const outerR = Math.max(30, Math.min(cx, cy) - 10);
                                    const innerR = outerR - 14;
                                    const startA = -Math.PI / 2;

                                    ctx.lineWidth = 9;
                                    ctx.lineCap = "butt";
                                    ctx.strokeStyle = Theme.card.toString();
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, outerR, 0, Math.PI * 2);
                                    ctx.stroke();

                                    const pctFrac = Math.max(0, Math.min(1, root.pct / 100.0));
                                    ctx.strokeStyle = root.accentState.toString();
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, outerR, startA, startA + (Math.PI * 2 * pctFrac));
                                    ctx.stroke();

                                    ctx.lineWidth = 5;
                                    ctx.strokeStyle = Theme.border.toString();
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, innerR, 0, Math.PI * 2);
                                    ctx.stroke();

                                    const hlthFrac = Math.max(0, Math.min(1, root.healthPct / 100.0));
                                    ctx.strokeStyle = Theme.accentSoft.toString();
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, innerR, startA, startA + (Math.PI * 2 * hlthFrac));
                                    ctx.stroke();

                                    ctx.strokeStyle = Theme.text.toString();
                                    ctx.lineWidth = 1;
                                    for (let t = 0; t < 4; t++) {
                                        const ang = t * (Math.PI / 2);
                                        ctx.beginPath();
                                        ctx.moveTo(cx + Math.cos(ang) * (outerR + 6), cy + Math.sin(ang) * (outerR + 6));
                                        ctx.lineTo(cx + Math.cos(ang) * (outerR + 9), cy + Math.sin(ang) * (outerR + 9));
                                        ctx.stroke();
                                    }
                                }
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 0

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.pct + "%"
                                    color: Theme.text
                                    font.family: Theme.industrialFont || Theme.fontFamily
                                    font.weight: Font.Black
                                    font.pixelSize: 26
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.isCharging ? "CHARGING" : (root.isFull ? "FULL" : "DISCHARGE")
                                    color: root.accentState
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: root.isCharging ? "AC INPUT // CHARGING" : (root.isFull ? "CELLS // BALANCED" : "BATTERY // ON LOAD")
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    Text {
                                        text: root.spec.energyNowWh > 0
                                            ? (root.spec.energyNowWh.toFixed(1) + " / " + root.spec.energyFullWh.toFixed(1) + " Wh")
                                            : (root.pct + "% CAPACITY")
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 13
                                        font.bold: true
                                    }

                                    Text {
                                        text: "OUTER: CHARGE   ·   INNER: HEALTH " + root.healthPct + "%"
                                        color: Theme.muted
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                HankoStamp {
                                    kanji: root.isCharging ? "充電" : (root.isFull ? "満電" : (root.isCrit ? "警告" : "放電"))
                                    stampColor: root.accentState
                                    stampSize: 28
                                    vertical: false
                                    stampRotation: -4
                                }
                            }

                            Item { Layout.fillHeight: true }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "CELL MATRIX [20]"
                                        color: Theme.muted
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: Math.round(root.pct / 5) + " / 20 CELLS"
                                        color: root.accentState
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: Theme.borderWidth
                                    border.color: Theme.border

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        spacing: 3

                                        Repeater {
                                            model: 20
                                            Rectangle {
                                                required property int index
                                                readonly property bool lit: index < Math.round(root.pct / 5)
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: Theme.radius
                                                color: lit ? root.accentState : Theme.bg
                                                border.width: 1
                                                border.color: lit ? root.accentState : Theme.border
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Power Profile (96px) + Compact Health/Lid (72px) + Drain & Thermals (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 44
            spacing: 8

            // TILE PWR-03: Power Profile Selector (ECO / BAL / MAX)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 96
                Layout.maximumHeight: 96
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
                                implicitWidth: p3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: p3Tag
                                    anchors.centerIn: parent
                                    text: "PWR-03"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "制御 // POWER PROFILE"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.perfBadge
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.maximumWidth: 135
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
                        Layout.margins: 7
                        spacing: 6

                        Repeater {
                            model: [
                                { id: "power-saver", num: "01", label: "ECO", jp: "省電", warn: false },
                                { id: "balanced",    num: "02", label: "BAL", jp: "均衡", warn: false },
                                { id: "performance", num: "03", label: "MAX", jp: "性能", warn: true  }
                            ]

                            delegate: Rectangle {
                                id: profTile
                                required property var modelData
                                readonly property bool sel: Battery.activeProfile === modelData.id
                                readonly property color hiCol: modelData.warn ? Theme.warn : Theme.accent

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: sel ? hiCol : (pHover.containsMouse ? Theme.border : Theme.card)
                                border.width: Theme.borderWidth
                                border.color: sel ? Theme.text : Theme.border

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: profTile.modelData.num + " // " + profTile.modelData.jp
                                        color: profTile.sel ? Theme.contrastOn(profTile.color) : Theme.sub
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: profTile.modelData.label
                                        color: profTile.sel ? Theme.contrastOn(profTile.color) : Theme.text
                                        font.family: Theme.industrialFont || Theme.fontFamily
                                        font.weight: Font.Black
                                        font.pixelSize: 13
                                        font.letterSpacing: Theme.trackingWide
                                    }
                                }

                                MouseArea {
                                    id: pHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Battery.setPowerProfile(profTile.modelData.id);
                                        root.statusMsg = "MODE -> " + profTile.modelData.label;
                                        profileRefreshTimer.restart();
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_del_1
                                    x: pHover.pressed ? 2 : (pHover.containsMouse ? -1 : 0)
                                    y: pHover.pressed ? 2 : (pHover.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_del_1.x
                                    y: 2 - tactileTx_del_1.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: pHover.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC PWR-04: Locked to 72px height so it stays tight
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                Layout.minimumHeight: 72
                Layout.maximumHeight: 72
                Layout.fillHeight: false
                spacing: 8

                // PWR-04A: Ultra-compact Health & Wear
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

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "PWR-04A // 寿命 HEALTH"
                                color: Theme.accent
                                font.family: Theme.cjkFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: root.healthPct + "%"
                                color: Theme.text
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
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: 2
                                width: Math.max(4, (parent.width - 4) * (root.healthPct / 100.0))
                                radius: Theme.radius
                                color: root.healthPct >= 80 ? Theme.accent : (root.healthPct >= 60 ? Theme.accentWarn2 : Theme.warn)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "WEAR: " + Math.max(0, 100 - root.healthPct) + "%"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "CYC: " + (root.spec.cycles || "N/A")
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                    }
                }

                // PWR-04B: Ultra-compact Smart-Lid Switcher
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

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "PWR-04B // 保護 LID"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: root.lidMode.toUpperCase()
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "auto",    label: "AUTO"  },
                                    { id: "awake",   label: "AWAKE" },
                                    { id: "suspend", label: "SLEEP" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: root.lidMode === modelData.id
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
                                        font.pixelSize: 7
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: tactileMa_del_2
                                        hoverEnabled: true
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.setLidMode(modelData.id)
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_del_2
                                        x: tactileMa_del_2.pressed ? 2 : (tactileMa_del_2.containsMouse ? -1 : 0)
                                        y: tactileMa_del_2.pressed ? 2 : (tactileMa_del_2.containsMouse ? -1 : 0)
                                        Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                        Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    }
                                    Rectangle {
                                        z: -1
                                        x: 2 - tactileTx_del_2.x
                                        y: 2 - tactileTx_del_2.y
                                        width: parent.width
                                        height: parent.height
                                        radius: parent.radius
                                        color: tactileMa_del_2.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}
                            }
                        }
                    }
                }
            }

            // TILE PWR-05: New Drain & Thermals Panel (Live Electrical Strip + Top 4 Consumers + Quick Actions)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.cpuTemp >= 80 ? Theme.warn : Theme.border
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
                                implicitWidth: p5Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: root.cpuTemp >= 80 ? Theme.warn : Theme.text

                                Text {
                                    id: p5Tag
                                    anchors.centerIn: parent
                                    text: "PWR-05"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "負荷 // DRAIN & THERMALS"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.statusMsg !== ""
                                    ? root.statusMsg
                                    : (root.spec.acOnline ? "AC: ONLINE" : "AC: OFF")
                                color: root.spec.acOnline ? Theme.accent : Theme.sub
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

                        // Electrical & Thermal 3-cell KPI strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: [
                                    {
                                        k: "CPU TEMP",
                                        v: root.cpuTemp > 0 ? (root.cpuTemp + "°C") : "--",
                                        c: root.cpuTemp >= 80 ? Theme.warn : (root.cpuTemp >= 65 ? Theme.accentWarn2 : Theme.accent)
                                    },
                                    {
                                        k: "VOLTAGE",
                                        v: root.spec.volts > 0 ? (root.spec.volts.toFixed(2) + "V") : "--",
                                        c: Theme.text
                                    },
                                    {
                                        k: "CURRENT",
                                        v: root.spec.amps > 0 ? (root.spec.amps.toFixed(2) + "A") : "--",
                                        c: Theme.accentSoft
                                    }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 1

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.k
                                            color: Theme.muted
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 7
                                            font.bold: true
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.v
                                            color: modelData.c
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 11
                                            font.bold: true
                                        }
                                    }
                                }
                            }
                        }

                        // Top 4 power/CPU drainers list with load bars
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "TOP DRAIN PROCESSES"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: "CPU LOAD %"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Repeater {
                                model: root.topDrain

                                delegate: Rectangle {
                                    id: procRow
                                    required property var modelData
                                    required property int index
                                    readonly property real barFrac: Math.max(0.03, Math.min(1.0, (modelData.cpu || 0) / 100.0))
                                    readonly property bool hot: (modelData.cpu || 0) >= 35.0

                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: 1
                                    border.color: hot ? Theme.warn : Theme.border
                                    clip: true

                                    // Proportional background load bar
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 1
                                        width: Math.round((parent.width - 2) * procRow.barFrac)
                                        color: procRow.hot
                                            ? Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.28)
                                            : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        Text {
                                            text: String(procRow.index + 1).padStart(2, "0")
                                            color: Theme.muted
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: String(procRow.modelData.name || "--").toUpperCase()
                                            color: Theme.text
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 9
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: Number(procRow.modelData.cpu || 0).toFixed(1) + "%"
                                            color: procRow.hot ? Theme.warn : Theme.accent
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }
                        }

                        // Bottom quick actions strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: refBtnMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "REFRESH [R]"
                                    color: refBtnMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: refBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.refreshAll()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_1
                                    x: refBtnMouse.pressed ? 2 : (refBtnMouse.containsMouse ? -1 : 0)
                                    y: refBtnMouse.pressed ? 2 : (refBtnMouse.containsMouse ? -1 : 0)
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
                                    color: refBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: lockBtnMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "LOCK"
                                    color: lockBtnMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: lockBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Battery.closeStudio();
                                        LockState.lock();
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: lockBtnMouse.pressed ? 2 : (lockBtnMouse.containsMouse ? -1 : 0)
                                    y: lockBtnMouse.pressed ? 2 : (lockBtnMouse.containsMouse ? -1 : 0)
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
                                    color: lockBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                color: root.suspendArmed
                                    ? Theme.warn
                                    : (suspBtnMouse.containsMouse ? Theme.warn : Theme.card)
                                border.width: 1
                                border.color: root.suspendArmed ? Theme.warn : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.suspendArmed ? "CONFIRM?" : "SUSPEND"
                                    color: (root.suspendArmed || suspBtnMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: suspBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerSuspend()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_3
                                    x: suspBtnMouse.pressed ? 2 : (suspBtnMouse.containsMouse ? -1 : 0)
                                    y: suspBtnMouse.pressed ? 2 : (suspBtnMouse.containsMouse ? -1 : 0)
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
                                    color: suspBtnMouse.containsMouse ? Theme.accent : Theme.border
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
