import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../services"
import "../common"

// Updated DashboardView: removed boxed title bars/dividers and unboxed COORDS/ALTITUDE in DSH-03
Item {
    id: root

    property string statusMsg: ""
    property string armedPower: "" // "" | "suspend" | "reboot" | "poweroff"

    // Live system vitals read directly from /proc and df
    property int cpuPct: 0
    property int memPct: 0
    property string memDetail: "--"
    property int diskPct: 0
    property string diskDetail: "--"
    property int cpuTemp: 0
    property string loadAvg: "--"
    property string kernelVer: "--"
    property string uptimeStr: "--"
    property string pkgCount: "--"
    property string cpuModel: "--"
    property string shellName: "--"

    // Format geographic coordinates with N/S and E/W hemisphere tags
    function formatCoords(lat, lon) {
        if (lat === 0 && lon === 0) return "--";
        const ns = lat >= 0 ? "N" : "S";
        const ew = lon >= 0 ? "E" : "W";
        return Math.abs(lat).toFixed(2) + "°" + ns + "  " + Math.abs(lon).toFixed(2) + "°" + ew;
    }

    function refreshVitals() {
        if (!vitalsProc.running) vitalsProc.running = true;
    }

    function runAndClose(cmdList, msg) {
        SystemStats.closeStudio();
        Quickshell.execDetached(cmdList);
        if (msg) statusMsg = msg;
    }

    function triggerPowerAction(act) {
        if (act === "lock") {
            SystemStats.closeStudio();
            LockState.lock();
            return;
        }
        if (armedPower !== act) {
            armedPower = act;
            powerResetTimer.restart();
            return;
        }
        armedPower = "";
        SystemStats.closeStudio();
        if (act === "suspend") Quickshell.execDetached(["systemctl", "suspend"]);
        else if (act === "reboot") Quickshell.execDetached(["systemctl", "reboot"]);
        else if (act === "poweroff") Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    Component.onCompleted: {
        staticProc.running = true;
        refreshVitals();
    }

    Timer {
        id: vitalsTimer
        interval: 2000
        repeat: true
        running: root.visible
        onTriggered: root.refreshVitals()
    }

    Timer {
        id: powerResetTimer
        interval: 3000
        repeat: false
        onTriggered: root.armedPower = ""
    }

    // One-shot static host info (kernel, packages, CPU model, shell)
    Process {
        id: staticProc
        command: [
            "bash", "-c",
            "cpu=$(awk -F: '/model name/{gsub(/^ +| +$|\\(R\\)|\\(TM\\)|CPU |@.*/,\"\",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null); " +
            "shn=$(basename \"${SHELL:-zsh}\"); " +
            "printf 'KERN=%s\nPKGS=%s\nCPU=%s\nSH=%s\n' \"$(uname -r)\" \"$(pacman -Qq 2>/dev/null | wc -l)\" \"${cpu:---}\" \"${shn:---}\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    const eq = line.indexOf("=");
                    if (eq === -1) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1).trim();
                    if (k === "KERN") root.kernelVer = v || "--";
                    else if (k === "PKGS") root.pkgCount = v || "--";
                    else if (k === "CPU") root.cpuModel = v || "--";
                    else if (k === "SH") root.shellName = v || "--";
                }
            }
        }
    }

    // Lightweight 2s dynamic vitals collector (CPU, RAM, Disk, Temp, Load, Uptime)
    Process {
        id: vitalsProc
        command: [
            "bash", "-c",
            "read -r _ u1 n1 s1 i1 w1 q1 sq1 _ < /proc/stat; sleep 0.12; read -r _ u2 n2 s2 i2 w2 q2 sq2 _ < /proc/stat; " +
            "t1=$((u1+n1+s1+i1+w1+q1+sq1)); t2=$((u2+n2+s2+i2+w2+q2+sq2)); dt=$((t2-t1)); di=$(( (i2+w2)-(i1+w1) )); " +
            "cpu=0; [ \"$dt\" -gt 0 ] && cpu=$(( (dt - di) * 100 / dt )); " +
            "mem=$(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{u=t-a; printf \"%d|%.1f/%.1fG\", (t>0?u*100/t:0), u/1048576, t/1048576}' /proc/meminfo); " +
            "dsk=$(df -BG --output=pcent,used,size / 2>/dev/null | awk 'NR==2{gsub(/%|G/,\"\",$0); printf \"%d|%s/%sG\", $1, $2, $3}'); " +
            "ld=$(awk '{print $1 \" \" $2 \" \" $3}' /proc/loadavg); " +
            "up=$(awk '{m=int($1/60); h=int(m/60); m=m%60; d=int(h/24); h=h%24; if(d>0) printf \"%dD %dH\", d, h; else printf \"%dH %02dM\", h, m}' /proc/uptime); " +
            "temp=0; for z in /sys/class/thermal/thermal_zone*; do " +
            "  [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue; " +
            "  case \"$(cat \"$z/type\" 2>/dev/null)\" in *pkg*|*cpu*|*Tctl*|*core*|*acpitz*) " +
            "    raw=$(cat \"$z/temp\" 2>/dev/null || echo 0); [ \"$raw\" -gt 1000 ] 2>/dev/null && temp=$((raw/1000)) && break ;; esac; " +
            "done; " +
            "printf 'CPU=%s\nMEM=%s\nDSK=%s\nLOAD=%s\nUP=%s\nTEMP=%s\n' \"$cpu\" \"$mem\" \"$dsk\" \"$ld\" \"$up\" \"$temp\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    const eq = line.indexOf("=");
                    if (eq === -1) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1);
                    if (k === "CPU") root.cpuPct = Math.max(0, Math.min(100, parseInt(v, 10) || 0));
                    else if (k === "MEM") {
                        const p = v.split("|");
                        root.memPct = Math.max(0, Math.min(100, parseInt(p[0], 10) || 0));
                        root.memDetail = p[1] || "--";
                    } else if (k === "DSK") {
                        const p = v.split("|");
                        root.diskPct = Math.max(0, Math.min(100, parseInt(p[0], 10) || 0));
                        root.diskDetail = p[1] || "--";
                    } else if (k === "LOAD") root.loadAvg = v || "--";
                    else if (k === "UP") root.uptimeStr = v || "--";
                    else if (k === "TEMP") root.cpuTemp = parseInt(v, 10) || 0;
                }
            }
        }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Host Identity + System Vitals + Weather
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 50
            spacing: 8

            // TILE DSH-01: Host Identity (seamless title row, no header bar)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 140
                Layout.maximumHeight: 140
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Privacy.active ? Theme.warn : Theme.border
                clip: true

                HankoStamp {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: 28
                    anchors.rightMargin: 10
                    kanji: Privacy.active ? "秘密" : "稼働"
                    stampColor: Privacy.active ? Theme.warn : Theme.accent
                    stampSize: 24
                    vertical: false
                    stampRotation: -4
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: d1Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Privacy.active ? Theme.warn : Theme.accent

                            Text {
                                id: d1Tag
                                anchors.centerIn: parent
                                text: "DSH-01"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "端末 // HOST IDENTITY"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "UP " + root.uptimeStr
                            color: Theme.accent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.rightMargin: 34
                        text: ((SystemStats.userName || Quickshell.env("USER") || "USER") + "@" + (SystemStats.hostName || "ARCHLINUX")).toUpperCase()
                        color: Theme.text
                        font.family: Theme.industrialFont || Theme.fontFamily
                        font.weight: Font.Black
                        font.pixelSize: 18
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.rightMargin: 34
                        text: (SystemStats.osName || "ARCH LINUX").toUpperCase() + " // NIRI WAYLAND"
                        color: Theme.accent
                        font.family: Theme.codeTagFont
                        font.pixelSize: 8
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true }

                    // Host spec technical grid
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 48
                        radius: Theme.radius
                        color: Theme.card
                        border.width: 1
                        border.color: Theme.border

                        GridLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            anchors.topMargin: 4
                            anchors.bottomMargin: 4
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 2

                            Text {
                                text: "KERNEL"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.kernelVer
                                color: Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "CPU"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.cpuModel
                                color: Theme.accentSoft
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "ENV"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.pkgCount + " PKGS  //  SHELL: " + root.shellName.toUpperCase()
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // TILE DSH-02: Live System Vitals (seamless title row, no header bar)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 146
                Layout.maximumHeight: 146
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.cpuTemp >= 82 ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: d2Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.text

                            Text {
                                id: d2Tag
                                anchors.centerIn: parent
                                text: "DSH-02"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "資源 // SYSTEM VITALS"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: (root.cpuTemp > 0 ? (root.cpuTemp + "°C  ·  ") : "") + "LD " + root.loadAvg
                            color: root.cpuTemp >= 82 ? Theme.warn : Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    Repeater {
                        model: [
                            { lbl: "CPU",  pct: root.cpuPct,  info: root.cpuPct + "% LOAD",  hot: root.cpuPct >= 85  },
                            { lbl: "RAM",  pct: root.memPct,  info: root.memDetail,          hot: root.memPct >= 85  },
                            { lbl: "DISK", pct: root.diskPct, info: root.diskDetail,         hot: root.diskPct >= 90 }
                        ]

                        delegate: ColumnLayout {
                            id: vRow
                            required property var modelData
                            readonly property int lit: Math.max(0, Math.min(16, Math.round((modelData.pct || 0) / 6.25)))
                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: vRow.modelData.lbl
                                    color: vRow.modelData.hot ? Theme.warn : Theme.accent
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: vRow.modelData.info + "  [" + vRow.modelData.pct + "%]"
                                    color: vRow.modelData.hot ? Theme.warn : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Repeater {
                                    model: 16
                                    Rectangle {
                                        required property int index
                                        Layout.fillWidth: true
                                        implicitHeight: 12
                                        radius: Theme.radius
                                        color: index < vRow.lit
                                            ? (vRow.modelData.hot ? Theme.warn : Theme.accent)
                                            : Theme.card
                                        border.width: 1
                                        border.color: index < vRow.lit
                                            ? (vRow.modelData.hot ? Theme.warn : Theme.accent)
                                            : Theme.border
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE DSH-03: Open-Meteo Weather Telemetry (seamless title + unboxed coords/altitude)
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
                    anchors.margins: 9
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: d3Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.accent

                            Text {
                                id: d3Tag
                                anchors.centerIn: parent
                                text: "DSH-03"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "天気 // WEATHER"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: Weather.loaded ? String(Weather.locationLabel || "LOCAL").toUpperCase() : "SYNCING..."
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.maximumWidth: 160
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 12

                        // Added hard offset shadow to weather temperature accent card
                        Item {
                            Layout.preferredWidth: 74
                            Layout.fillHeight: true

                            Rectangle {
                                x: 3
                                y: 3
                                width: parent.width
                                height: parent.height
                                radius: Theme.radius
                                color: Theme.shadowColor
                            }

                            Rectangle {
                                id: surfBg_1
                                anchors.fill: parent
                                radius: Theme.radius
                                color: Theme.accent

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: Weather.glyph || "󰖐"
                                        color: Theme.contrastOn(surfBg_1.color)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 26
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: Weather.loaded ? (Math.round(Weather.temp) + "°C") : "--°"
                                        color: Theme.contrastOn(surfBg_1.color)
                                        font.family: Theme.industrialFont || Theme.fontFamily
                                        font.weight: Font.Black
                                        font.pixelSize: 18
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: Weather.loaded
                                    ? String(Weather.condition || "CLEAR").toUpperCase()
                                    : (Weather.errorMsg !== "" ? Weather.errorMsg.toUpperCase() : "AWAITING OPEN-METEO...")
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: Weather.loaded
                                    ? ("FEELS " + Math.round(Weather.feelsLike) + "°C  //  H " + Math.round(Weather.tempMax) + "° · L " + Math.round(Weather.tempMin) + "°")
                                    : "TELEMETRY STANDBY"
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            // Unboxed geographic coordinates and altitude directly on the tile body
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 10
                                rowSpacing: 2

                                Text {
                                    text: "COORDS"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: Weather.loaded ? root.formatCoords(Weather.geoLat, Weather.geoLon) : "--"
                                    color: Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: "ALTITUDE"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: Weather.loaded && Weather.elevation >= 0
                                        ? (Math.round(Weather.elevation) + " M ASL"
                                            + (Weather.geoHumidity >= 0 ? ("  //  RH " + Weather.geoHumidity + "%") : ""))
                                        : "--"
                                    color: Theme.accentSoft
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

                                Text {
                                    text: "WIND: " + (Weather.loaded ? (Math.round(Weather.windSpeed) + " KM/H") : "--")
                                    color: Theme.accentSoft
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: 64
                                    implicitHeight: 20
                                    radius: Theme.radius
                                    color: wRefMouse.containsMouse ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: "SYNC [R]"
                                        color: wRefMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: wRefMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof Weather.refresh === "function") Weather.refresh();
                                            root.refreshVitals();
                                            root.statusMsg = "TELEMETRY SYNCED";
                                        }
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_1
                                        x: wRefMouse.pressed ? 2 : (wRefMouse.containsMouse ? -1 : 0)
                                        y: wRefMouse.pressed ? 2 : (wRefMouse.containsMouse ? -1 : 0)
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
                                        color: wRefMouse.containsMouse ? Theme.accent : Theme.border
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

        // RIGHT COLUMN: System Command Deck + Session Power Strip
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 50
            spacing: 8

            // TILE DSH-04: 3x3 System Command Deck (seamless title row, no header bar)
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
                    anchors.margins: 9
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: d4Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.accent

                            Text {
                                id: d4Tag
                                anchors.centerIn: parent
                                text: "DSH-04"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "制御 // COMMAND DECK"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.statusMsg !== "" ? root.statusMsg : "9 QUICK ACTIONS"
                            color: Theme.accent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.maximumWidth: 130
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 3
                        columnSpacing: 7
                        rowSpacing: 7

                        Repeater {
                            model: [
                                {
                                    id: "privacy",
                                    code: "01",
                                    glyph: Privacy.active ? "󰈉" : "󰒘",
                                    title: "PRIVACY",
                                    sub: Privacy.active ? "ACTIVE [P]" : "STANDBY [P]",
                                    active: Privacy.active,
                                    warn: Privacy.active
                                },
                                {
                                    id: "wallpaper",
                                    code: "02",
                                    glyph: "󰸉",
                                    title: "WALLPAPER",
                                    sub: "THEME PICKER",
                                    active: false,
                                    warn: false
                                },
                                {
                                    id: "capture",
                                    code: "03",
                                    glyph: Capture.recording ? "󰑊" : "󰹑",
                                    title: Capture.recording ? "STOP REC" : "CAPTURE",
                                    sub: Capture.recording ? "RECORDING" : "REGION SHOT",
                                    active: Capture.recording,
                                    warn: Capture.recording
                                },
                                {
                                    id: "terminal",
                                    code: "04",
                                    glyph: "󰆍",
                                    title: "TERMINAL",
                                    sub: "GHOSTTY",
                                    active: false,
                                    warn: false
                                },
                                {
                                    id: "files",
                                    code: "05",
                                    glyph: "󰉋",
                                    title: "FILES",
                                    sub: "YAZI TUI",
                                    active: false,
                                    warn: false
                                },
                                {
                                    id: "btop",
                                    code: "06",
                                    glyph: "󰄪",
                                    title: "MONITOR",
                                    sub: "BTOP LIVE",
                                    active: false,
                                    warn: false
                                },
                                {
                                    id: "clipboard",
                                    code: "07",
                                    glyph: "󰅌",
                                    title: "CLIPBOARD",
                                    sub: "HISTORY",
                                    active: false,
                                    warn: false
                                },
                                {
                                    id: "perf",
                                    code: "08",
                                    glyph: "󰓅",
                                    title: "PERF HUD",
                                    sub: "LOAD & TOP",
                                    active: false,
                                    warn: false
                                },
                                {
                                    id: "reload",
                                    code: "09",
                                    glyph: "󰑓",
                                    title: "RELOAD",
                                    sub: "NIRI CONFIG",
                                    active: false,
                                    warn: false
                                }
                            ]

                            delegate: Rectangle {
                                id: cmdTile
                                required property var modelData
                                readonly property bool isHot: Boolean(modelData.active)
                                readonly property color hiCol: modelData.warn ? Theme.warn : Theme.accent

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: isHot
                                    ? hiCol
                                    : (cmdMouse.containsMouse ? Theme.accent : Theme.card)
                                border.width: Theme.borderWidth
                                border.color: (isHot || cmdMouse.containsMouse) ? Theme.text : Theme.border

                                Text {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 6
                                    text: cmdTile.modelData.code
                                    color: (cmdTile.isHot || cmdMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cmdTile.modelData.glyph
                                        color: (cmdTile.isHot || cmdMouse.containsMouse) ? Theme.contrastOn(cmdTile.color) : Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 20
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cmdTile.modelData.title
                                        color: (cmdTile.isHot || cmdMouse.containsMouse) ? Theme.contrastOn(cmdTile.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cmdTile.modelData.sub
                                        color: (cmdTile.isHot || cmdMouse.containsMouse) ? Theme.contrastOn(cmdTile.color) : Theme.sub
                                        opacity: (cmdTile.isHot || cmdMouse.containsMouse) ? 0.85 : 1.0
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: cmdMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const id = cmdTile.modelData.id;
                                        if (id === "privacy") {
                                            Privacy.toggle();
                                            root.statusMsg = "PRIVACY TOGGLED";
                                        } else if (id === "wallpaper") {
                                            root.runAndClose(["qs", "ipc", "call", "wallpaper", "toggle"], "");
                                        } else if (id === "capture") {
                                            SystemStats.closeStudio();
                                            if (Capture.recording) Capture.stop();
                                            else Capture.region();
                                        } else if (id === "terminal") {
                                            root.runAndClose(["ghostty"], "");
                                        } else if (id === "files") {
                                            root.runAndClose(["ghostty", "-e", "zsh", "-ic", "y; exec zsh"], "");
                                        } else if (id === "btop") {
                                            root.runAndClose(["ghostty", "-e", "btop"], "");
                                        } else if (id === "clipboard") {
                                            SystemStats.closeStudio();
                                            Niri.toggleBarMenu("clipboard");
                                        } else if (id === "perf") {
                                            SystemStats.closeStudio();
                                            Niri.toggleBarMenu("performance");
                                        } else if (id === "reload") {
                                            Quickshell.execDetached(["niri", "msg", "action", "load-config-file"]);
                                            root.statusMsg = "NIRI RELOADED";
                                        }
                                    }
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_del_1
                                    x: cmdMouse.pressed ? 2 : (cmdMouse.containsMouse ? -1 : 0)
                                    y: cmdMouse.pressed ? 2 : (cmdMouse.containsMouse ? -1 : 0)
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
                                    color: cmdMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }

            // TILE DSH-05: Compact Session Power Controls (84px fixed, aligned title row)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 84
                Layout.minimumHeight: 84
                Layout.maximumHeight: 84
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.armedPower !== "" ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: d5Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: root.armedPower !== "" ? Theme.warn : Theme.text

                            Text {
                                id: d5Tag
                                anchors.centerIn: parent
                                text: "DSH-05"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "電源 // SESSION POWER"
                            color: root.armedPower !== "" ? Theme.warn : Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.armedPower !== "" ? "CLICK AGAIN TO CONFIRM" : "2-STEP SAFETY"
                            color: root.armedPower !== "" ? Theme.warn : Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6

                        Repeater {
                            model: [
                                { id: "lock",     glyph: "󰌾", label: "LOCK [L]", danger: false },
                                { id: "suspend",  glyph: "󰤄", label: "SUSPEND",  danger: false },
                                { id: "reboot",   glyph: "󰜉", label: "REBOOT",   danger: true  },
                                { id: "poweroff", glyph: "󰐥", label: "POWEROFF", danger: true  }
                            ]

                            delegate: Rectangle {
                                id: pBtn
                                required property var modelData
                                readonly property bool armed: root.armedPower === modelData.id
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: armed
                                    ? Theme.warn
                                    : (pMouse.containsMouse ? (modelData.danger ? Theme.warn : Theme.accent) : Theme.card)
                                border.width: 1
                                border.color: (armed || (pMouse.containsMouse && modelData.danger)) ? Theme.warn : Theme.border

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: pBtn.modelData.glyph
                                        color: (pBtn.armed || pMouse.containsMouse) ? Theme.contrastOn(pBtn.color) : (pBtn.modelData.danger ? Theme.warn : Theme.text)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: pBtn.armed ? "CONFIRM?" : pBtn.modelData.label
                                        color: (pBtn.armed || pMouse.containsMouse) ? Theme.contrastOn(pBtn.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: pMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerPowerAction(pBtn.modelData.id)
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_del_2
                                    x: pMouse.pressed ? 2 : (pMouse.containsMouse ? -1 : 0)
                                    y: pMouse.pressed ? 2 : (pMouse.containsMouse ? -1 : 0)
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
                                    color: pMouse.containsMouse ? Theme.accent : Theme.border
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
