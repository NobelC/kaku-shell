import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services"
import "../common"

// Read-only pixel-grid hardware and kernel telemetry HUD (Mod+Shift+P)
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: true
    exclusionMode: ExclusionMode.Ignore
    mask: isOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-performance-studio"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property bool isOpen: Niri.activeBarMenu === "performance"
    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(880, Math.max(640, width - 80)) : 880
    readonly property real panelHeight: height > 0 ? Math.min(540, Math.max(440, height - 96)) : 540

    // Live hardware telemetry summary
    property int threadCount: 0
    property int avgFreqMhz: 0
    property int peakFreqMhz: 0
    property int aggLoadPct: 0
    property real hottestTempC: 0

    readonly property int historyCap: 36

    // Previous sample snapshots for rate delta calculation
    property var _prevCores: ({})
    property real _prevCtxt: -1
    property real _prevIntr: -1
    property real _prevDiskRd: -1
    property real _prevDiskWr: -1
    property double _prevStampMs: 0
    property var _loadHist: []
    property var _csHist: []

    readonly property color headerAccent: hottestTempC >= 80 ? Theme.warn : Theme.accent

    // Persistent models updated in-place to avoid delegate recreation
    ListModel { id: coresModel }
    ListModel { id: thermalModel }
    ListModel { id: countersModel }
    ListModel { id: psiModel }
    ListModel { id: memModel }

    function fmtRate(v) {
        if (v >= 1000000) return (v / 1000000).toFixed(1) + "M";
        if (v >= 1000) return (v / 1000).toFixed(1) + "k";
        return String(Math.round(v));
    }

    function fmtKB(kb) {
        if (kb >= 1048576) return (kb / 1048576).toFixed(2) + " GiB";
        if (kb >= 1024) return (kb / 1024).toFixed(1) + " MiB";
        return Math.round(kb) + " KiB";
    }

    function fmtThroughput(kbs) {
        if (kbs >= 1024) return (kbs / 1024).toFixed(1) + " MB/s";
        return Math.round(kbs) + " KB/s";
    }

    function initStaticModels() {
        if (countersModel.count === 0) {
            countersModel.append({ label: "CS/S",  val: "0" });
            countersModel.append({ label: "IRQ/S", val: "0" });
            countersModel.append({ label: "RD",    val: "0 KB/s" });
            countersModel.append({ label: "WR",    val: "0 KB/s" });
            countersModel.append({ label: "RUN/B", val: "0/0" });
        }
        if (psiModel.count === 0) {
            psiModel.append({ label: "CPU PSI", a10: 0.0, a60: 0.0 });
            psiModel.append({ label: "MEM PSI", a10: 0.0, a60: 0.0 });
            psiModel.append({ label: "I/O PSI", a10: 0.0, a60: 0.0 });
        }
        if (memModel.count === 0) {
            memModel.append({ label: "PAGE CACHE",  val: "0 MiB", ratio: 0.0 });
            memModel.append({ label: "KERNEL SLAB", val: "0 MiB", ratio: 0.0 });
            memModel.append({ label: "DIRTY PAGES", val: "0 KiB", ratio: 0.0 });
            memModel.append({ label: "SWAP USED",   val: "DISABLED", ratio: 0.0 });
        }
    }

    function initHistoryGrid() {
        _loadHist = [];
        _csHist = [];
        if (typeof waveCanvas !== "undefined") waveCanvas.requestPaint();
    }

    function pushHistory(loadPct, csPerSec) {
        const clampedLoad = Math.max(0, Math.min(100, loadPct));
        const csNorm = Math.max(0, Math.min(100, (csPerSec / 60000.0) * 100.0));

        _loadHist.push(clampedLoad);
        _csHist.push(csNorm);
        while (_loadHist.length > historyCap) _loadHist.shift();
        while (_csHist.length > historyCap) _csHist.shift();

        waveCanvas.requestPaint();
    }

    function setCounter(idx, val) {
        if (countersModel.get(idx).val !== val) countersModel.setProperty(idx, "val", val);
    }

    function setPsi(idx, a10, a60) {
        const row = psiModel.get(idx);
        if (Math.abs(row.a10 - a10) >= 0.1) psiModel.setProperty(idx, "a10", a10);
        if (Math.abs(row.a60 - a60) >= 0.1) psiModel.setProperty(idx, "a60", a60);
    }

    function setMem(idx, val, ratio) {
        const clamped = Math.max(0.0, Math.min(1.0, ratio));
        const row = memModel.get(idx);
        if (row.val !== val) memModel.setProperty(idx, "val", val);
        if (Math.abs(row.ratio - clamped) >= 0.02) memModel.setProperty(idx, "ratio", clamped);
    }

    function sampleNow() {
        if (!probeProc.running) probeProc.running = true;
    }

    function resetBuffers() {
        _prevCores = {};
        _prevCtxt = -1;
        _prevIntr = -1;
        _prevDiskRd = -1;
        _prevDiskWr = -1;
        _prevStampMs = 0;
        initHistoryGrid();
    }

    Timer {
        interval: 1000
        repeat: true
        running: studioWindow.isOpen
        onTriggered: studioWindow.sampleNow()
    }

    Component.onCompleted: {
        initStaticModels();
        initHistoryGrid();
        if (studioWindow.isOpen) {
            sampleNow();
            keyScope.forceActiveFocus();
        }
    }

    onIsOpenChanged: {
        if (studioWindow.isOpen) {
            initStaticModels();
            resetBuffers();
            sampleNow();
            keyScope.forceActiveFocus();
        }
    }

    // Single stateless kernel probe reading /proc and /sys in one shot
    Process {
        id: probeProc
        command: [
            "bash", "-c",
            "awk '" +
            "  /^cpu[0-9]+ / { tot=0; for(i=2;i<=NF;i++) tot+=$i; idle=$5+$6; print \"CORE\\t\" substr($1,4) \"\\t\" tot \"\\t\" idle } " +
            "  /^intr / { print \"INTR\\t\" $2 } " +
            "  /^ctxt / { print \"CTXT\\t\" $2 } " +
            "  /^procs_running / { pr=$2 } " +
            "  /^procs_blocked / { pb=$2 } " +
            "  END { print \"PROCS\\t\" (pr+0) \"\\t\" (pb+0) }" +
            "' /proc/stat; " +
            "awk '/^cpu MHz/ { print \"FREQ\\t\" n++ \"\\t\" int($4) }' /proc/cpuinfo; " +
            "awk '" +
            "  /^MemTotal:/ { mt=$2 } /^Cached:/ { ca=$2 } /^Slab:/ { sl=$2 } /^Dirty:/ { di=$2 } /^SwapTotal:/ { st=$2 } /^SwapFree:/ { sf=$2 } " +
            "  END { printf \"MEM\\t%d\\t%d\\t%d\\t%d\\t%d\\t%d\\n\", mt, ca, sl, di, st, sf }" +
            "' /proc/meminfo; " +
            "awk '$3 ~ /^(nvme[0-9]+n[0-9]+|sd[a-z]+|vd[a-z]+|mmcblk[0-9]+)$/ { r+=$6; w+=$10 } END { printf \"DISK\\t%.0f\\t%.0f\\n\", r, w }' /proc/diskstats; " +
            "for p in cpu memory io; do " +
            "  [ -r \"/proc/pressure/$p\" ] && awk -v k=\"$p\" '/^some / { a10=0; a60=0; for(i=1;i<=NF;i++){ if($i~/^avg10=/) a10=substr($i,7); if($i~/^avg60=/) a60=substr($i,7); } print \"PSI\\t\" k \"\\t\" a10 \"\\t\" a60 }' \"/proc/pressure/$p\"; " +
            "done; " +
            "for tz in /sys/class/thermal/thermal_zone*; do " +
            "  [ -r \"$tz/temp\" ] || continue; " +
            "  t=$(cat \"$tz/temp\" 2>/dev/null); [ -n \"$t\" ] || continue; " +
            "  lbl=$(cat \"$tz/type\" 2>/dev/null || basename \"$tz\"); " +
            "  awk -v l=\"$lbl\" -v v=\"$t\" 'BEGIN { printf \"THERM\\t%s\\t%.1f\\n\", l, (v > 200 ? v / 1000.0 : v) }'; " +
            "done | sort -t$'\\t' -k3,3nr | head -n 6"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const nowMs = Date.now();
                const dtSec = studioWindow._prevStampMs > 0 ? Math.max(0.2, (nowMs - studioWindow._prevStampMs) / 1000.0) : 1.0;

                const lines = text.split("\n");
                const rawCores = {};
                const freqs = {};
                const zones = [];
                let newCtxt = -1;
                let newIntr = -1;
                let newRd = -1;
                let newWr = -1;
                let pr = 0;
                let pb = 0;
                let csRate = 0;

                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const p = line.split("\t");
                    const tag = p[0];

                    if (tag === "CORE" && p.length >= 4) {
                        rawCores[p[1]] = { tot: parseFloat(p[2]) || 0, idle: parseFloat(p[3]) || 0 };
                    } else if (tag === "FREQ" && p.length >= 3) {
                        freqs[p[1]] = parseInt(p[2], 10) || 0;
                    } else if (tag === "CTXT" && p.length >= 2) {
                        newCtxt = parseFloat(p[1]) || 0;
                    } else if (tag === "INTR" && p.length >= 2) {
                        newIntr = parseFloat(p[1]) || 0;
                    } else if (tag === "PROCS" && p.length >= 3) {
                        pr = parseInt(p[1], 10) || 0;
                        pb = parseInt(p[2], 10) || 0;
                    } else if (tag === "MEM" && p.length >= 7) {
                        const mt = Math.max(1, parseFloat(p[1]) || 1);
                        const ca = parseFloat(p[2]) || 0;
                        const sl = parseFloat(p[3]) || 0;
                        const di = parseFloat(p[4]) || 0;
                        const st = parseFloat(p[5]) || 0;
                        const sf = parseFloat(p[6]) || 0;
                        const su = Math.max(0, st - sf);

                        studioWindow.setMem(0, studioWindow.fmtKB(ca), ca / mt);
                        studioWindow.setMem(1, studioWindow.fmtKB(sl), (sl * 4) / mt);
                        studioWindow.setMem(2, studioWindow.fmtKB(di), di / 65536.0);
                        studioWindow.setMem(3, st > 0 ? studioWindow.fmtKB(su) : "DISABLED", st > 0 ? (su / st) : 0);
                    } else if (tag === "DISK" && p.length >= 3) {
                        newRd = parseFloat(p[1]) || 0;
                        newWr = parseFloat(p[2]) || 0;
                    } else if (tag === "PSI" && p.length >= 4) {
                        const a10 = parseFloat(p[2]) || 0;
                        const a60 = parseFloat(p[3]) || 0;
                        if (p[1] === "cpu") studioWindow.setPsi(0, a10, a60);
                        else if (p[1] === "memory") studioWindow.setPsi(1, a10, a60);
                        else if (p[1] === "io") studioWindow.setPsi(2, a10, a60);
                    } else if (tag === "THERM" && p.length >= 3) {
                        zones.push({ name: p[1].toUpperCase(), tempC: parseFloat(p[2]) || 0 });
                    }
                }

                // Update coresModel in-place
                const coreKeys = Object.keys(rawCores).sort((a, b) => parseInt(a, 10) - parseInt(b, 10));
                let sumPct = 0;
                let sumMhz = 0;
                let peakMhz = 0;

                if (coresModel.count !== coreKeys.length) {
                    coresModel.clear();
                    for (let i = 0; i < coreKeys.length; i++) {
                        coresModel.append({ coreId: parseInt(coreKeys[i], 10), pct: 0, mhz: 0 });
                    }
                }

                for (let i = 0; i < coreKeys.length; i++) {
                    const k = coreKeys[i];
                    const cur = rawCores[k];
                    const prev = studioWindow._prevCores[k];
                    let pct = 0;
                    if (prev) {
                        const dTot = cur.tot - prev.tot;
                        const dIdle = cur.idle - prev.idle;
                        if (dTot > 0) pct = Math.max(0, Math.min(100, Math.round(((dTot - dIdle) / dTot) * 100)));
                    }
                    const mhz = freqs[k] || 0;
                    sumPct += pct;
                    sumMhz += mhz;
                    if (mhz > peakMhz) peakMhz = mhz;

                    const row = coresModel.get(i);
                    if (row.pct !== pct) coresModel.setProperty(i, "pct", pct);
                    if (Math.abs(row.mhz - mhz) >= 50) coresModel.setProperty(i, "mhz", mhz);
                }

                studioWindow._prevCores = rawCores;
                studioWindow.threadCount = coreKeys.length;
                studioWindow.aggLoadPct = coreKeys.length > 0 ? Math.round(sumPct / coreKeys.length) : 0;
                studioWindow.avgFreqMhz = coreKeys.length > 0 ? Math.round(sumMhz / coreKeys.length) : 0;
                studioWindow.peakFreqMhz = peakMhz;

                // Update raw kernel counters in-place
                if (studioWindow._prevCtxt >= 0 && newCtxt >= studioWindow._prevCtxt) {
                    csRate = (newCtxt - studioWindow._prevCtxt) / dtSec;
                    studioWindow.setCounter(0, studioWindow.fmtRate(csRate));
                }
                if (studioWindow._prevIntr >= 0 && newIntr >= studioWindow._prevIntr) {
                    studioWindow.setCounter(1, studioWindow.fmtRate((newIntr - studioWindow._prevIntr) / dtSec));
                }
                if (studioWindow._prevDiskRd >= 0 && newRd >= studioWindow._prevDiskRd) {
                    studioWindow.setCounter(2, studioWindow.fmtThroughput(((newRd - studioWindow._prevDiskRd) * 0.5) / dtSec));
                }
                if (studioWindow._prevDiskWr >= 0 && newWr >= studioWindow._prevDiskWr) {
                    studioWindow.setCounter(3, studioWindow.fmtThroughput(((newWr - studioWindow._prevDiskWr) * 0.5) / dtSec));
                }
                studioWindow.setCounter(4, pr + "/" + pb);

                studioWindow._prevCtxt = newCtxt;
                studioWindow._prevIntr = newIntr;
                studioWindow._prevDiskRd = newRd;
                studioWindow._prevDiskWr = newWr;
                studioWindow._prevStampMs = nowMs;

                // Update thermalModel in-place
                if (thermalModel.count !== zones.length) {
                    thermalModel.clear();
                    for (let i = 0; i < zones.length; i++) {
                        thermalModel.append({ name: zones[i].name, tempC: zones[i].tempC });
                    }
                } else {
                    for (let i = 0; i < zones.length; i++) {
                        const row = thermalModel.get(i);
                        if (row.name !== zones[i].name) thermalModel.setProperty(i, "name", zones[i].name);
                        if (Math.abs(row.tempC - zones[i].tempC) >= 0.4) thermalModel.setProperty(i, "tempC", zones[i].tempC);
                    }
                }
                studioWindow.hottestTempC = zones.length > 0 ? zones[0].tempC : 0;

                // Push quantized sample to pixel waveform matrix
                studioWindow.pushHistory(studioWindow.aggLoadPct, csRate);
            }
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: studioWindow.isOpen

        Keys.onEscapePressed: Niri.closeBarMenu()

        StudioShutter {
            isOpen: studioWindow.isOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: studioWindow.headerAccent
            onDismissRequested: Niri.closeBarMenu()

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
                                text: "PRF-01"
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
                                text: "性能 // HARDWARE TELEMETRY HUD"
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
                                text: "AVG " + studioWindow.avgFreqMhz + " MHZ  //  PEAK " + studioWindow.peakFreqMhz
                                    + " MHZ  //  " + studioWindow.threadCount + " THREADS  //  READ-ONLY"
                                color: Theme.contrastOn(headerBg.color)
                                opacity: 0.85
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                                elide: Text.ElideRight
                            }
                        }

                        // Pulsing live indicator
                        Rectangle {
                            implicitWidth: liveRow.implicitWidth + 14
                            implicitHeight: 24
                            radius: Theme.radius
                            color: Theme.bg

                            Row {
                                id: liveRow
                                anchors.centerIn: parent
                                spacing: 6

                                Rectangle {
                                    width: 6
                                    height: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: Theme.radius
                                    color: studioWindow.headerAccent

                                    SequentialAnimation on opacity {
                                        running: studioWindow.isOpen
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 1.0; to: 0.25; duration: 500 }
                                        NumberAnimation { from: 0.25; to: 1.0; duration: 500 }
                                    }
                                }

                                Text {
                                    text: "LIVE 1.0S"
                                    color: Theme.contrastOn(Theme.bg)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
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
                                onClicked: Niri.closeBarMenu()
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

                // Main 2x2 pixel-grid telemetry body
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.bg

                    GridLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        columns: 2
                        rowSpacing: 10
                        columnSpacing: 10

                        // PRF-01: Per-core quantized pixel-pill matrix
                        Rectangle {
                            id: coreCard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 420
                            Layout.preferredHeight: 220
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
                                        implicitWidth: c1Tag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text
                                        Text {
                                            id: c1Tag
                                            anchors.centerIn: parent
                                            text: "PRF-01"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "各コア // PER-CORE PIXEL MATRIX"
                                        color: Theme.contrastOn(coreCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: "AGG " + studioWindow.aggLoadPct + "%"
                                        color: Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                // 10-pixel stacked equalizer per thread
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 4

                                    Repeater {
                                        model: coresModel

                                        delegate: ColumnLayout {
                                            id: coreCol
                                            required property int coreId
                                            required property int pct
                                            required property int mhz
                                            readonly property int litBlocks: Math.max(0, Math.min(10, Math.round(pct / 10.0)))
                                            readonly property bool hotCore: pct >= 80

                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 3

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: coreCol.pct + "%"
                                                color: coreCol.hotCore ? Theme.warn : Theme.contrastOn(coreCard.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                                font.bold: true
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: Theme.radius
                                                color: Theme.bg
                                                border.width: 1
                                                border.color: coreCol.hotCore ? Theme.warn : Theme.border

                                                ColumnLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 2
                                                    spacing: 2

                                                    Repeater {
                                                        model: 10

                                                        delegate: Rectangle {
                                                            required property int index
                                                            readonly property int level: 9 - index
                                                            readonly property bool lit: level < coreCol.litBlocks

                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true
                                                            radius: Theme.radius
                                                            color: !lit
                                                                ? Theme.cardAlt
                                                                : (level >= 8 ? Theme.warn : (level >= 5 ? Theme.accentSoft : Theme.accent))
                                                            opacity: lit ? 1.0 : 0.28

                                                            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: "C" + coreCol.coreId
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                                font.bold: true
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: (coreCol.mhz / 1000.0).toFixed(1) + "G"
                                                color: Theme.accent
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // PRF-02: 20x8 GPU pixel-matrix oscilloscope & raw kernel counters
                        Rectangle {
                            id: waveCard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 420
                            Layout.preferredHeight: 220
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
                                        implicitWidth: c2Tag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text
                                        Text {
                                            id: c2Tag
                                            anchors.centerIn: parent
                                            text: "PRF-02"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "波形 // KERNEL OSCILLOSCOPE"
                                        color: Theme.contrastOn(waveCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: "LOAD ─  CS/S ┄"
                                        color: Theme.accentSoft
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                // Dual-trace line oscilloscope (repaints at 1Hz only when open)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius
                                    color: Theme.bg
                                    border.width: 1
                                    border.color: Theme.border
                                    clip: true

                                    Canvas {
                                        id: waveCanvas
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        antialiasing: true

                                        Connections {
                                            target: Theme
                                            function onAccentChanged() { waveCanvas.requestPaint(); }
                                            function onBorderChanged() { waveCanvas.requestPaint(); }
                                        }

                                        onWidthChanged: requestPaint()
                                        onHeightChanged: requestPaint()

                                        onPaint: {
                                            const ctx = getContext("2d");
                                            ctx.clearRect(0, 0, width, height);
                                            if (width <= 4 || height <= 4) return;

                                            // Subtle technical grid
                                            ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.35).toString();
                                            ctx.lineWidth = 1;
                                            for (let gy = 1; gy < 4; gy++) {
                                                const y = Math.round((height / 4) * gy) + 0.5;
                                                ctx.beginPath();
                                                ctx.moveTo(0, y);
                                                ctx.lineTo(width, y);
                                                ctx.stroke();
                                            }
                                            for (let gx = 1; gx < 6; gx++) {
                                                const x = Math.round((width / 6) * gx) + 0.5;
                                                ctx.beginPath();
                                                ctx.moveTo(x, 0);
                                                ctx.lineTo(x, height);
                                                ctx.stroke();
                                            }

                                            const cap = studioWindow.historyCap;
                                            const stepX = width / Math.max(1, cap - 1);

                                            function drawTrace(arr, col, fillAlpha, lineW) {
                                                if (!arr || arr.length < 2) return;
                                                const startIdx = cap - arr.length;

                                                if (fillAlpha > 0) {
                                                    ctx.beginPath();
                                                    for (let i = 0; i < arr.length; i++) {
                                                        const x = (startIdx + i) * stepX;
                                                        const y = height - (arr[i] / 100.0) * (height - 6) - 3;
                                                        if (i === 0) ctx.moveTo(x, y);
                                                        else ctx.lineTo(x, y);
                                                    }
                                                    ctx.lineTo(width, height);
                                                    ctx.lineTo(startIdx * stepX, height);
                                                    ctx.closePath();
                                                    ctx.fillStyle = Qt.rgba(col.r, col.g, col.b, fillAlpha).toString();
                                                    ctx.fill();
                                                }

                                                ctx.beginPath();
                                                for (let i = 0; i < arr.length; i++) {
                                                    const x = (startIdx + i) * stepX;
                                                    const y = height - (arr[i] / 100.0) * (height - 6) - 3;
                                                    if (i === 0) ctx.moveTo(x, y);
                                                    else ctx.lineTo(x, y);
                                                }
                                                ctx.strokeStyle = col.toString();
                                                ctx.lineWidth = lineW;
                                                ctx.stroke();

                                                // Leading pulse marker
                                                const lastY = height - (arr[arr.length - 1] / 100.0) * (height - 6) - 3;
                                                ctx.fillStyle = col.toString();
                                                ctx.fillRect(width - 4, lastY - 2, 4, 4);
                                            }

                                            drawTrace(studioWindow._loadHist, Theme.accent, 0.20, 2.0);
                                            drawTrace(studioWindow._csHist, Theme.accentSoft, 0.0, 1.5);
                                        }
                                    }
                                }

                                // Persistent raw kernel counters strip
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: countersModel

                                        delegate: Rectangle {
                                            required property string label
                                            required property string val

                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34
                                            radius: Theme.radius
                                            color: Theme.bg
                                            border.width: 1
                                            border.color: Theme.border

                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 1

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: val
                                                    color: Theme.contrastOn(Theme.bg)
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                }
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: label
                                                    color: Theme.sub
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

                        // PRF-03: Thermal zones pixel-pill gauges
                        Rectangle {
                            id: thermCard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 420
                            Layout.preferredHeight: 200
                            radius: Theme.radius
                            color: Theme.card
                            border.width: Theme.borderWidth
                            border.color: Theme.border

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 7

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        implicitWidth: c3Tag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text
                                        Text {
                                            id: c3Tag
                                            anchors.centerIn: parent
                                            text: "PRF-03"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "温度 // THERMAL SENSORS"
                                        color: Theme.contrastOn(thermCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        text: "MAX " + studioWindow.hottestTempC.toFixed(1) + "°C"
                                        color: studioWindow.hottestTempC >= 80 ? Theme.warn : Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 5

                                    Repeater {
                                        model: thermalModel

                                        delegate: RowLayout {
                                            id: tzRow
                                            required property string name
                                            required property real tempC
                                            readonly property bool isHot: tempC >= 80
                                            readonly property bool isWarm: tempC >= 62
                                            readonly property color barCol: isHot ? Theme.warn : (isWarm ? Theme.accentWarn2 : Theme.accent)

                                            Layout.fillWidth: true
                                            spacing: 8

                                            Text {
                                                Layout.preferredWidth: 112
                                                text: tzRow.name
                                                color: Theme.contrastOn(thermCard.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 13
                                                radius: Theme.radius
                                                color: Theme.bg
                                                border.width: 1
                                                border.color: tzRow.isHot ? Theme.warn : Theme.border

                                                PixelBarH {
                                                    anchors.fill: parent
                                                    anchors.margins: 2
                                                    segments: 14
                                                    ratio: Math.min(1.0, tzRow.tempC / 100.0)
                                                    activeColor: tzRow.barCol
                                                }
                                            }

                                            Text {
                                                Layout.preferredWidth: 44
                                                horizontalAlignment: Text.AlignRight
                                                text: tzRow.tempC.toFixed(1) + "°C"
                                                color: tzRow.barCol
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                font.bold: true
                                            }
                                        }
                                    }

                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }

                        // PRF-04: PSI stalls & kernel memory internals
                        Rectangle {
                            id: memCard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 420
                            Layout.preferredHeight: 200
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
                                        implicitWidth: c4Tag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text
                                        Text {
                                            id: c4Tag
                                            anchors.centerIn: parent
                                            text: "PRF-04"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "圧力と領域 // PSI STALLS & KERNEL MEM"
                                        color: Theme.contrastOn(memCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                // Persistent PSI tiles
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: psiModel

                                        delegate: Rectangle {
                                            id: pTile
                                            required property string label
                                            required property real a10
                                            required property real a60
                                            readonly property bool highStall: a10 >= 10.0

                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 54
                                            radius: Theme.radius
                                            color: Theme.bg
                                            border.width: 1
                                            border.color: highStall ? Theme.warn : Theme.border

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 4

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Text {
                                                        text: pTile.label
                                                        color: Theme.sub
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 7
                                                        font.bold: true
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    Text {
                                                        text: pTile.a10.toFixed(1) + "%"
                                                        color: pTile.highStall ? Theme.warn : Theme.contrastOn(Theme.bg)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                    }
                                                }

                                                PixelBarH {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 7
                                                    segments: 10
                                                    ratio: Math.min(1.0, pTile.a10 / 50.0)
                                                    activeColor: pTile.highStall ? Theme.warn : Theme.accent
                                                }

                                                Text {
                                                    text: "60S: " + pTile.a60.toFixed(1) + "%"
                                                    color: Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                }
                                            }
                                        }
                                    }
                                }

                                // Persistent kernel memory pixel gauges
                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    rowSpacing: 6
                                    columnSpacing: 8

                                    Repeater {
                                        model: memModel

                                        delegate: ColumnLayout {
                                            id: mRow
                                            required property int index
                                            required property string label
                                            required property string val
                                            required property real ratio
                                            readonly property color barCol: index === 0
                                                ? Theme.accent
                                                : (index === 1 ? Theme.accentSoft : (index === 2 ? Theme.accentWarn2 : Theme.warn))

                                            Layout.fillWidth: true
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    text: mRow.label
                                                    color: Theme.sub
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: mRow.val
                                                    color: Theme.contrastOn(memCard.color)
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 8
                                                    font.bold: true
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 10
                                                radius: Theme.radius
                                                color: Theme.bg
                                                border.width: 1
                                                border.color: Theme.border

                                                PixelBarH {
                                                    anchors.fill: parent
                                                    anchors.margins: 2
                                                    segments: 12
                                                    ratio: mRow.ratio
                                                    activeColor: mRow.barCol
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Minimal read-only footer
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
                            text: "[ESC] CLOSE  //  PASSIVE PIXEL TELEMETRY  ·  ZERO WRITE CONTROLS"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingTight
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "PRF-01 // /PROC + /SYS + PSI"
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
