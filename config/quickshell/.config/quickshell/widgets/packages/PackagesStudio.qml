import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services"
import "../common"

// Centralized package manager and scheduled updater studio (PKG-01)
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Packages.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: Packages.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-packages-studio"
    WlrLayershell.keyboardFocus: Packages.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(896, Math.max(660, width - 80)) : 896
    readonly property real panelHeight: height > 0 ? Math.min(552, Math.max(460, height - 96)) : 552
    readonly property color headerAccent: Packages.updateCount > 0 ? Theme.highlight : Theme.accent

    // Active tab: 0=UPDATES, 1=INSTALL, 2=INSTALLED, 3=SCHEDULE
    property int activeTab: 0
    property string statusMsg: "READY"

    // Search and installed lists
    property string searchQuery: ""
    property var searchResults: []
    property bool searching: searchProc.running

    property string installedQuery: ""
    property string installedFilter: "ALL" // "ALL" | "PACMAN" | "AUR"
    property var installedAll: []
    readonly property var installedFiltered: {
        const q = installedQuery.trim().toLowerCase();
        return installedAll.filter(item => {
            if (installedFilter !== "ALL" && item.source !== installedFilter) return false;
            if (q === "") return true;
            return item.name.toLowerCase().indexOf(q) !== -1;
        });
    }

    readonly property var allUpdates: Packages.repoUpdates.concat(Packages.aurUpdates)
    readonly property int pacmanInstalledCount: Math.max(0, Packages.totalInstalled - Packages.aurCount)
    readonly property real pacmanRatio: Packages.totalInstalled > 0 ? (pacmanInstalledCount / Packages.totalInstalled) : 1.0
    readonly property real explicitRatio: Packages.totalInstalled > 0 ? (Packages.explicitCount / Packages.totalInstalled) : 0.0
    readonly property int searchAurCount: {
        let c = 0;
        for (let i = 0; i < searchResults.length; i++) {
            if (searchResults[i].source === "AUR") c++;
        }
        return c;
    }

    // Local draft state for schedule editor
    property bool draftEnabled: Packages.schedEnabled
    property string draftFreq: Packages.schedFreq
    property int draftHour: Packages.schedHour
    property int draftMinute: Packages.schedMinute
    property string draftTarget: Packages.schedTarget
    property string draftMode: Packages.schedMode

    readonly property string nextTriggerText: {
        if (!draftEnabled) return "TIMER PAUSED";
        if (draftFreq === "startup") return "ON BOOT (+3M)";
        const now = new Date();
        const target = new Date(now.getTime());
        target.setHours(draftHour, draftMinute, 0, 0);
        if (draftFreq === "weekly") {
            const daysUntilSun = (7 - now.getDay()) % 7;
            target.setDate(now.getDate() + daysUntilSun);
            if (target <= now) target.setDate(target.getDate() + 7);
        } else if (target <= now) {
            target.setDate(target.getDate() + 1);
        }
        const diffMin = Math.max(1, Math.round((target.getTime() - now.getTime()) / 60000));
        const d = Math.floor(diffMin / 1440);
        const h = Math.floor((diffMin % 1440) / 60);
        const m = diffMin % 60;
        if (d > 0) return "NEXT IN " + d + "D " + h + "H";
        return "NEXT IN " + h + "H " + pad2(m) + "M";
    }

    function syncScheduleDraft() {
        draftEnabled = Packages.schedEnabled;
        draftFreq = Packages.schedFreq;
        draftHour = Packages.schedHour;
        draftMinute = Packages.schedMinute;
        draftTarget = Packages.schedTarget;
        draftMode = Packages.schedMode;
        if (typeof radarCanvas !== "undefined") radarCanvas.requestPaint();
    }

    function pad2(n) {
        return String(n).padStart(2, "0");
    }

    function runSearch() {
        const q = searchQuery.trim();
        if (q.length < 2) {
            searchResults = [];
            return;
        }
        statusMsg = "SEARCHING " + q.toUpperCase() + "...";
        searchProc.command = [Packages.scriptPath, "search", q];
        searchProc.running = true;
    }

    function quickSearch(term) {
        searchQuery = term;
        runSearch();
    }

    function loadInstalled() {
        if (!installedProc.running) {
            installedProc.running = true;
        }
    }

    function selectTab(idx) {
        activeTab = idx;
        if (idx === 0) {
            keyScope.forceActiveFocus();
            Qt.callLater(function() { reactorCanvas.requestPaint(); });
        } else if (idx === 1) {
            Qt.callLater(function() { searchInput.forceActiveFocus(); });
        } else if (idx === 2) {
            if (installedAll.length === 0) loadInstalled();
            Qt.callLater(function() { instFilterInput.forceActiveFocus(); });
        } else if (idx === 3) {
            syncScheduleDraft();
            keyScope.forceActiveFocus();
            Qt.callLater(function() { radarCanvas.requestPaint(); });
        }
    }

    onDraftEnabledChanged: if (typeof radarCanvas !== "undefined") radarCanvas.requestPaint()
    onDraftFreqChanged: if (typeof radarCanvas !== "undefined") radarCanvas.requestPaint()
    onDraftHourChanged: if (typeof radarCanvas !== "undefined") radarCanvas.requestPaint()
    onDraftMinuteChanged: if (typeof radarCanvas !== "undefined") radarCanvas.requestPaint()

    Component.onCompleted: {
        syncScheduleDraft();
        if (Packages.studioOpen) keyScope.forceActiveFocus();
    }

    Connections {
        target: Packages
        function onStudioOpenChanged() {
            if (Packages.studioOpen) {
                studioWindow.syncScheduleDraft();
                studioWindow.statusMsg = "READY";
                keyScope.forceActiveFocus();
                Qt.callLater(function() {
                    reactorCanvas.requestPaint();
                    radarCanvas.requestPaint();
                });
            }
        }
        function onTotalInstalledChanged() { reactorCanvas.requestPaint(); }
        function onAurCountChanged() { reactorCanvas.requestPaint(); }
        function onExplicitCountChanged() { reactorCanvas.requestPaint(); }
        function onUpdateCountChanged() { reactorCanvas.requestPaint(); }
        function onSchedEnabledChanged() { studioWindow.syncScheduleDraft(); }
        function onSchedFreqChanged() { studioWindow.syncScheduleDraft(); }
        function onSchedHourChanged() { studioWindow.syncScheduleDraft(); }
        function onSchedMinuteChanged() { studioWindow.syncScheduleDraft(); }
    }

    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const parsed = [];
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i];
                    if (!l) continue;
                    const p = l.split("\t");
                    if (p.length >= 5) {
                        parsed.push({
                            source: p[0],
                            name: p[1],
                            version: p[2],
                            installed: p[3] === "1",
                            desc: p[4]
                        });
                    }
                }
                studioWindow.searchResults = parsed;
                studioWindow.statusMsg = parsed.length + " RESULTS";
            }
        }
    }

    Process {
        id: installedProc
        command: [Packages.scriptPath, "installed"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const parsed = [];
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i];
                    if (!l) continue;
                    const p = l.split("\t");
                    if (p.length >= 3) {
                        parsed.push({ source: p[0], name: p[1], version: p[2] });
                    }
                }
                studioWindow.installedAll = parsed;
            }
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: Packages.studioOpen

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Packages.closeStudio();
                event.accepted = true;
            } else if (!searchInput.activeFocus && !instFilterInput.activeFocus) {
                if (event.key === Qt.Key_1) { studioWindow.selectTab(0); event.accepted = true; }
                else if (event.key === Qt.Key_2) { studioWindow.selectTab(1); event.accepted = true; }
                else if (event.key === Qt.Key_3) { studioWindow.selectTab(2); event.accepted = true; }
                else if (event.key === Qt.Key_4) { studioWindow.selectTab(3); event.accepted = true; }
                else if (event.key === Qt.Key_R) { Packages.checkUpdates(); event.accepted = true; }
            }
        }

        StudioShutter {
            isOpen: Packages.studioOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: studioWindow.headerAccent
            onDismissRequested: Packages.closeStudio()
            onCloseFinished: Packages.finishClose()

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
                                text: "PKG-01"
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
                                text: "包 // PACKAGE CONSOLE"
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
                                text: "HELPER: " + Packages.helper.toUpperCase()
                                    + "  //  PENDING: " + Packages.updateCount
                                    + "  //  LAST SYNC: " + Packages.lastCheck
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
                                text: Packages.checking ? "同期" : "管理"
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
                                onClicked: Packages.closeStudio()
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

                // Main workspace body
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.bg

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        // Double-frame tactile navigation tabs & global tools
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7

                            TactileFrameButton {
                                glyph: "󰚰"
                                text: "[1] UPDATES (" + Packages.updateCount + ")"
                                selected: studioWindow.activeTab === 0
                                accentColor: studioWindow.headerAccent
                                Layout.preferredHeight: 32
                                onClicked: studioWindow.selectTab(0)
                            }

                            TactileFrameButton {
                                glyph: "󰇚"
                                text: "[2] INSTALL"
                                selected: studioWindow.activeTab === 1
                                accentColor: Theme.accent
                                Layout.preferredHeight: 32
                                onClicked: studioWindow.selectTab(1)
                            }

                            TactileFrameButton {
                                glyph: "󰏗"
                                text: "[3] INSTALLED (" + Packages.explicitCount + ")"
                                selected: studioWindow.activeTab === 2
                                accentColor: Theme.accent
                                Layout.preferredHeight: 32
                                onClicked: studioWindow.selectTab(2)
                            }

                            TactileFrameButton {
                                glyph: "󰥔"
                                text: "[4] SCHEDULE" + (Packages.schedEnabled ? " ●" : "")
                                selected: studioWindow.activeTab === 3
                                accentColor: Packages.schedEnabled ? Theme.accent : Theme.accentSoft
                                Layout.preferredHeight: 32
                                onClicked: studioWindow.selectTab(3)
                            }

                            Item { Layout.fillWidth: true }

                            TactileFrameButton {
                                glyph: "󰑐"
                                text: Packages.checking ? "SYNCING" : "CHECK [R]"
                                accentColor: Theme.accent
                                Layout.preferredHeight: 32
                                onClicked: Packages.checkUpdates()
                            }

                            TactileFrameButton {
                                glyph: "󰃢"
                                text: "CLEAN (" + Packages.orphanCount + ")"
                                accentColor: Packages.orphanCount > 0 ? Theme.warn : Theme.accentSoft
                                Layout.preferredHeight: 32
                                onClicked: Packages.launchClean()
                            }
                        }

                        // ====================================================
                        // TAB 0: UPDATES + PACKAGE REACTOR DONUT GRAPHIC
                        // ====================================================
                        RowLayout {
                            visible: studioWindow.activeTab === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10

                            // Left column: PKG-01 Package Reactor graphic & pixel gauges
                            Rectangle {
                                id: reactorCard
                                Layout.preferredWidth: 272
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
                                            implicitWidth: rTag.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text
                                            Text {
                                                id: rTag
                                                anchors.centerIn: parent
                                                text: "PKG-01"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "統計 // REPO REACTOR"
                                            color: Theme.contrastOn(reactorCard.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        HankoStamp {
                                            kanji: Packages.updateCount > 0 ? "更新" : "最新"
                                            stampColor: Packages.updateCount > 0 ? Theme.highlight : Theme.accent
                                            stampSize: 22
                                            vertical: false
                                            stampRotation: -4
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                    // Double concentric donut chart (Outer: Pacman vs AUR, Inner: Explicit vs Deps)
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 164
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        Canvas {
                                            id: reactorCanvas
                                            anchors.centerIn: parent
                                            width: 148
                                            height: 148
                                            antialiasing: true

                                            Connections {
                                                target: Theme
                                                function onAccentChanged() { reactorCanvas.requestPaint(); }
                                                function onHighlightChanged() { reactorCanvas.requestPaint(); }
                                                function onBorderChanged() { reactorCanvas.requestPaint(); }
                                            }

                                            onWidthChanged: requestPaint()
                                            onHeightChanged: requestPaint()

                                            onPaint: {
                                                const ctx = getContext("2d");
                                                ctx.clearRect(0, 0, width, height);
                                                const cx = width / 2;
                                                const cy = height / 2;
                                                const rOuter = 58;
                                                const rInner = 43;
                                                const start = -Math.PI / 2;

                                                // Subtle technical crosshairs
                                                ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.35).toString();
                                                ctx.lineWidth = 1;
                                                ctx.beginPath();
                                                ctx.arc(cx, cy, rOuter + 8, 0, Math.PI * 2);
                                                ctx.stroke();

                                                // Outer track (AUR remainder)
                                                ctx.strokeStyle = Theme.highlight.toString();
                                                ctx.lineWidth = 9;
                                                ctx.beginPath();
                                                ctx.arc(cx, cy, rOuter, 0, Math.PI * 2);
                                                ctx.stroke();

                                                // Outer arc (PACMAN official ratio)
                                                const pacEnd = start + (Math.PI * 2 * Math.max(0.02, studioWindow.pacmanRatio));
                                                ctx.strokeStyle = Theme.accent.toString();
                                                ctx.lineWidth = 9;
                                                ctx.beginPath();
                                                ctx.arc(cx, cy, rOuter, start, pacEnd);
                                                ctx.stroke();

                                                // Inner track (dependencies)
                                                ctx.strokeStyle = Qt.rgba(Theme.cardAlt.r, Theme.cardAlt.g, Theme.cardAlt.b, 0.75).toString();
                                                ctx.lineWidth = 6;
                                                ctx.beginPath();
                                                ctx.arc(cx, cy, rInner, 0, Math.PI * 2);
                                                ctx.stroke();

                                                // Inner arc (explicit packages)
                                                const expEnd = start + (Math.PI * 2 * Math.max(0.02, studioWindow.explicitRatio));
                                                ctx.strokeStyle = Theme.accentSoft.toString();
                                                ctx.lineWidth = 6;
                                                ctx.beginPath();
                                                ctx.arc(cx, cy, rInner, start, expEnd);
                                                ctx.stroke();
                                            }
                                        }

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 0

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: String(Packages.totalInstalled)
                                                color: Theme.contrastOn(Theme.bg)
                                                font.family: Theme.displayFont
                                                font.pixelSize: 24
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: "TOTAL PKGS"
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                                font.bold: true
                                            }
                                        }
                                    }

                                    // 4 PixelBarH inventory telemetry strips
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 6

                                        Repeater {
                                            model: [
                                                { k: "PACMAN", v: studioWindow.pacmanInstalledCount + " (" + Packages.repoUpdates.length + " UPD)", r: studioWindow.pacmanRatio, col: Theme.accent },
                                                { k: Packages.helper.toUpperCase() + " AUR", v: Packages.aurCount + " (" + Packages.aurUpdates.length + " UPD)", r: Packages.totalInstalled > 0 ? (Packages.aurCount / Packages.totalInstalled) : 0, col: Theme.highlight },
                                                { k: "EXPLICIT", v: Packages.explicitCount + " PKGS", r: studioWindow.explicitRatio, col: Theme.accentSoft },
                                                { k: "ORPHANS", v: Packages.orphanCount + " UNUSED", r: Math.min(1.0, Packages.orphanCount / 20.0), col: Packages.orphanCount > 0 ? Theme.warn : Theme.muted }
                                            ]

                                            delegate: ColumnLayout {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                spacing: 2

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Text {
                                                        text: modelData.k
                                                        color: Theme.sub
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 7
                                                        font.bold: true
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    Text {
                                                        text: modelData.v
                                                        color: Theme.contrastOn(reactorCard.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 8
                                                        font.bold: true
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 9
                                                    radius: Theme.radius
                                                    color: Theme.bg
                                                    border.width: 1
                                                    border.color: Theme.border

                                                    PixelBarH {
                                                        anchors.fill: parent
                                                        anchors.margins: 2
                                                        segments: 14
                                                        ratio: modelData.r
                                                        activeColor: modelData.col
                                                    }
                                                }
                                            }
                                        }

                                        Item { Layout.fillHeight: true }
                                    }
                                }
                            }

                            // Right column: PKG-02 Pending Update Queue
                            Rectangle {
                                id: updCard
                                Layout.fillWidth: true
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
                                        spacing: 8

                                        Rectangle {
                                            implicitWidth: uTag.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text
                                            Text {
                                                id: uTag
                                                anchors.centerIn: parent
                                                text: "PKG-02"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            text: "更新 // UPDATE QUEUE"
                                            color: Theme.contrastOn(updCard.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Item { Layout.fillWidth: true }

                                        TactileFrameButton {
                                            visible: Packages.repoUpdates.length > 0
                                            text: "PACMAN ONLY"
                                            accentColor: Theme.accent
                                            fontSize: 8
                                            Layout.preferredHeight: 28
                                            onClicked: Packages.launchUpgrade("pacman")
                                        }

                                        TactileFrameButton {
                                            glyph: "󰚰"
                                            text: "UPGRADE ALL (" + Packages.helper.toUpperCase() + ")"
                                            selected: Packages.updateCount > 0
                                            accentColor: studioWindow.headerAccent
                                            fontSize: 8
                                            Layout.preferredHeight: 28
                                            onClicked: Packages.launchUpgrade("all")
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                    // Rich up-to-date state
                                    Rectangle {
                                        visible: studioWindow.allUpdates.length === 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            width: 280
                                            spacing: 10

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: Packages.checking ? "󰑐" : "󰄬"
                                                color: Theme.accent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 34
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: Packages.checking ? "SYNCING REPOSITORIES..." : "ALL PACKAGES UP TO DATE"
                                                color: Theme.contrastOn(Theme.bg)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 11
                                                font.bold: true
                                                font.letterSpacing: Theme.trackingWide
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 10
                                                radius: Theme.radius
                                                color: Theme.card
                                                border.width: 1
                                                border.color: Theme.border

                                                PixelBarH {
                                                    anchors.fill: parent
                                                    anchors.margins: 2
                                                    segments: 16
                                                    ratio: Packages.checking ? 0.5 : 1.0
                                                    activeColor: Theme.accent
                                                }
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: "LAST CHECK // " + Packages.lastCheck
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }
                                    }

                                    ListView {
                                        id: updList
                                        visible: studioWindow.allUpdates.length > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        spacing: 5
                                        boundsBehavior: Flickable.StopAtBounds
                                        model: studioWindow.allUpdates

                                        delegate: Rectangle {
                                            id: updRow
                                            required property var modelData
                                            width: updList.width
                                            height: 34
                                            radius: Theme.radius
                                            color: uRowHover.containsMouse ? Theme.cardAlt : Theme.bg
                                            border.width: 1
                                            border.color: uRowHover.containsMouse ? studioWindow.headerAccent : Theme.border

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                                            MouseArea {
                                                id: uRowHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                Rectangle {
                                                    implicitWidth: 56
                                                    implicitHeight: 18
                                                    radius: Theme.radius
                                                    color: modelData.source === "PACMAN" ? Theme.accent : Theme.highlight

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: modelData.source
                                                        color: Theme.contrastOn(parent.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 7
                                                        font.bold: true
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: Theme.contrastOn(updRow.color)
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 10
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    implicitWidth: verTxt.implicitWidth + 12
                                                    implicitHeight: 18
                                                    radius: Theme.radius
                                                    color: Theme.card
                                                    border.width: 1
                                                    border.color: Theme.border

                                                    Text {
                                                        id: verTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.oldVer + "  →  " + modelData.newVer
                                                        color: Theme.accent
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

                        // ====================================================
                        // TAB 1: SEARCH & INSTALL WITH QUICK DISCOVERY CHIPS
                        // ====================================================
                        ColumnLayout {
                            visible: studioWindow.activeTab === 1
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                // Double-frame search bar
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 36
                                    radius: Theme.radius
                                    color: Theme.bg
                                    border.width: 1
                                    border.color: searchInput.activeFocus ? Theme.accent : Theme.border

                                    Rectangle {
                                        id: searchBox
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        radius: Theme.radius
                                        color: Theme.card

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: "❯"
                                                color: Theme.accent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.bold: true
                                            }

                                            TextInput {
                                                id: searchInput
                                                Layout.fillWidth: true
                                                color: Theme.contrastOn(searchBox.color)
                                                selectionColor: Theme.accent
                                                selectedTextColor: Theme.contrastOn(Theme.accent)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                clip: true
                                                text: studioWindow.searchQuery
                                                onTextChanged: studioWindow.searchQuery = text
                                                Keys.onReturnPressed: studioWindow.runSearch()
                                                Keys.onEnterPressed: studioWindow.runSearch()
                                                Keys.onEscapePressed: Packages.closeStudio()

                                                Text {
                                                    anchors.fill: parent
                                                    verticalAlignment: Text.AlignVCenter
                                                    text: "SEARCH PACMAN & " + Packages.helper.toUpperCase() + " (PRESS ENTER)..."
                                                    color: Theme.contrastOn(searchBox.color)
                                                    opacity: 0.45
                                                    font: searchInput.font
                                                    visible: searchInput.text.length === 0
                                                }
                                            }
                                        }
                                    }
                                }

                                TactileFrameButton {
                                    glyph: "󰍉"
                                    text: studioWindow.searching ? "WAIT..." : "SEARCH"
                                    selected: true
                                    accentColor: Theme.accent
                                    Layout.preferredWidth: 108
                                    Layout.preferredHeight: 36
                                    onClicked: studioWindow.runSearch()
                                }
                            }

                            // Quick discovery chips row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "QUICK:"
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                Repeater {
                                    model: ["btop", "fastfetch", "neovim", "ripgrep", "fzf", "bat", "eza", "zoxide"]

                                    delegate: TactileFrameButton {
                                        required property string modelData
                                        text: modelData.toUpperCase()
                                        fontSize: 8
                                        accentColor: Theme.accentSoft
                                        Layout.preferredHeight: 24
                                        onClicked: studioWindow.quickSearch(modelData)
                                    }
                                }

                                Item { Layout.fillWidth: true }
                            }

                            // PKG-03 Repository index card
                            Rectangle {
                                id: searchCard
                                Layout.fillWidth: true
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
                                        spacing: 8

                                        Rectangle {
                                            implicitWidth: sTag.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text
                                            Text {
                                                id: sTag
                                                anchors.centerIn: parent
                                                text: "PKG-03"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            text: "検索 // REPOSITORY INDEX"
                                            color: Theme.contrastOn(searchCard.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            visible: studioWindow.searchResults.length > 0
                                            text: "REPO " + (studioWindow.searchResults.length - studioWindow.searchAurCount) + " · AUR " + studioWindow.searchAurCount
                                            color: Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        Rectangle {
                                            visible: studioWindow.searchResults.length > 0
                                            Layout.preferredWidth: 110
                                            Layout.preferredHeight: 10
                                            radius: Theme.radius
                                            color: Theme.bg
                                            border.width: 1
                                            border.color: Theme.border

                                            PixelBarH {
                                                anchors.fill: parent
                                                anchors.margins: 2
                                                segments: 10
                                                ratio: studioWindow.searchResults.length > 0
                                                    ? ((studioWindow.searchResults.length - studioWindow.searchAurCount) / studioWindow.searchResults.length)
                                                    : 0
                                                activeColor: Theme.accent
                                            }
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                    Item {
                                        visible: studioWindow.searchResults.length === 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 6

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: studioWindow.searching ? "󰑐" : "󰇚"
                                                color: Theme.accent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 28
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: studioWindow.searching
                                                    ? "QUERYING OFFICIAL REPOSITORIES & AUR..."
                                                    : "TYPE A PACKAGE NAME OR PICK A QUICK CHIP ABOVE"
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 9
                                                font.bold: true
                                            }
                                        }
                                    }

                                    ListView {
                                        id: searchList
                                        visible: studioWindow.searchResults.length > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        spacing: 5
                                        boundsBehavior: Flickable.StopAtBounds
                                        model: studioWindow.searchResults

                                        delegate: Rectangle {
                                            id: sRow
                                            required property var modelData
                                            width: searchList.width
                                            height: 48
                                            radius: Theme.radius
                                            color: sRowHover.containsMouse ? Theme.cardAlt : Theme.bg
                                            border.width: 1
                                            border.color: sRowHover.containsMouse ? Theme.accent : Theme.border

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                                            MouseArea {
                                                id: sRowHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                Rectangle {
                                                    implicitWidth: 56
                                                    implicitHeight: 18
                                                    radius: Theme.radius
                                                    color: modelData.source === "AUR" ? Theme.highlight : Theme.accent

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: modelData.source
                                                        color: Theme.contrastOn(parent.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 7
                                                        font.bold: true
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name + "  " + modelData.version
                                                        color: Theme.contrastOn(sRow.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.desc
                                                        color: Theme.sub
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 8
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                TactileFrameButton {
                                                    text: modelData.installed ? "REMOVE" : "INSTALL"
                                                    accentColor: modelData.installed ? Theme.warn : Theme.accent
                                                    fontSize: 8
                                                    Layout.preferredWidth: 82
                                                    Layout.preferredHeight: 28
                                                    onClicked: {
                                                        if (modelData.installed) Packages.launchRemove(modelData.name);
                                                        else Packages.launchInstall(modelData.name);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // TAB 2: INSTALLED + EXPLICIT COMPOSITION BAR
                        // ====================================================
                        ColumnLayout {
                            visible: studioWindow.activeTab === 2
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            // PKG-04 Explicit Composition Visual Strip
                            Rectangle {
                                id: compCard
                                Layout.fillWidth: true
                                Layout.preferredHeight: 46
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: Theme.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Rectangle {
                                        implicitWidth: c4Tag.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: Theme.text
                                        Text {
                                            id: c4Tag
                                            anchors.centerIn: parent
                                            text: "PKG-04"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        text: "構成 // EXPLICIT RATIO"
                                        color: Theme.contrastOn(compCard.color)
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 12
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        PixelBarH {
                                            anchors.fill: parent
                                            anchors.margins: 2
                                            segments: 20
                                            ratio: Packages.explicitCount > 0
                                                ? (Math.max(0, Packages.explicitCount - Packages.aurCount) / Packages.explicitCount)
                                                : 1.0
                                            activeColor: Theme.accent
                                        }
                                    }

                                    Text {
                                        text: "PACMAN " + Math.max(0, Packages.explicitCount - Packages.aurCount) + "  ·  AUR " + Packages.aurCount
                                        color: Theme.accent
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                // Double-frame filter input
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: Theme.radius
                                    color: Theme.bg
                                    border.width: 1
                                    border.color: instFilterInput.activeFocus ? Theme.accent : Theme.border

                                    Rectangle {
                                        id: instBox
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        radius: Theme.radius
                                        color: Theme.card

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: "❯"
                                                color: Theme.accent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.bold: true
                                            }

                                            TextInput {
                                                id: instFilterInput
                                                Layout.fillWidth: true
                                                color: Theme.contrastOn(instBox.color)
                                                selectionColor: Theme.accent
                                                selectedTextColor: Theme.contrastOn(Theme.accent)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                clip: true
                                                text: studioWindow.installedQuery
                                                onTextChanged: studioWindow.installedQuery = text
                                                Keys.onEscapePressed: Packages.closeStudio()

                                                Text {
                                                    anchors.fill: parent
                                                    verticalAlignment: Text.AlignVCenter
                                                    text: "FILTER EXPLICITLY INSTALLED PACKAGES..."
                                                    color: Theme.contrastOn(instBox.color)
                                                    opacity: 0.45
                                                    font: instFilterInput.font
                                                    visible: instFilterInput.text.length === 0
                                                }
                                            }
                                        }
                                    }
                                }

                                Row {
                                    spacing: 6
                                    Repeater {
                                        model: ["ALL", "PACMAN", "AUR"]
                                        delegate: TactileFrameButton {
                                            required property string modelData
                                            text: modelData
                                            selected: studioWindow.installedFilter === modelData
                                            accentColor: modelData === "AUR" ? Theme.highlight : Theme.accent
                                            fontSize: 8
                                            height: 34
                                            onClicked: studioWindow.installedFilter = modelData
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: Theme.border

                                ListView {
                                    id: instList
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    clip: true
                                    spacing: 4
                                    boundsBehavior: Flickable.StopAtBounds
                                    model: studioWindow.installedFiltered

                                    delegate: Rectangle {
                                        id: iRow
                                        required property var modelData
                                        width: instList.width
                                        height: 36
                                        radius: Theme.radius
                                        color: iRowHover.containsMouse ? Theme.cardAlt : Theme.bg
                                        border.width: 1
                                        border.color: iRowHover.containsMouse ? Theme.accent : Theme.border

                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                                        MouseArea {
                                            id: iRowHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 8

                                            Rectangle {
                                                implicitWidth: 56
                                                implicitHeight: 18
                                                radius: Theme.radius
                                                color: modelData.source === "AUR" ? Theme.highlight : Theme.accent

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.source
                                                    color: Theme.contrastOn(parent.color)
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name
                                                color: Theme.contrastOn(iRow.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                text: modelData.version
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                            }

                                            TactileFrameButton {
                                                text: "REMOVE"
                                                accentColor: Theme.warn
                                                fontSize: 8
                                                Layout.preferredWidth: 74
                                                Layout.preferredHeight: 26
                                                onClicked: Packages.launchRemove(modelData.name)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // TAB 3: SCHEDULE WITH 24H ORBITAL RADAR & DAY MATRIX
                        // ====================================================
                        RowLayout {
                            visible: studioWindow.activeTab === 3
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10

                            // Left column: PKG-05 24H Cron Radar + 7-Day Matrix + Master Toggle
                            Rectangle {
                                id: schedLeft
                                Layout.preferredWidth: 326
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
                                            implicitWidth: p5Tag.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text
                                            Text {
                                                id: p5Tag
                                                anchors.centerIn: parent
                                                text: "PKG-05"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "軌道 // 24H CRON RADAR"
                                            color: Theme.contrastOn(schedLeft.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        HankoStamp {
                                            kanji: studioWindow.draftEnabled ? "自動" : "停止"
                                            stampColor: studioWindow.draftEnabled ? Theme.accent : Theme.warn
                                            stampSize: 22
                                            vertical: false
                                            stampRotation: -4
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                    // 24-Hour Orbital Clock Dial Canvas
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: studioWindow.draftEnabled ? Theme.accent : Theme.border

                                        Canvas {
                                            id: radarCanvas
                                            anchors.centerIn: parent
                                            width: Math.max(150, Math.min(parent.width - 16, parent.height - 16))
                                            height: width
                                            antialiasing: true

                                            Connections {
                                                target: Theme
                                                function onAccentChanged() { radarCanvas.requestPaint(); }
                                                function onHighlightChanged() { radarCanvas.requestPaint(); }
                                                function onBorderChanged() { radarCanvas.requestPaint(); }
                                            }

                                            onWidthChanged: requestPaint()
                                            onHeightChanged: requestPaint()

                                            onPaint: {
                                                const ctx = getContext("2d");
                                                ctx.clearRect(0, 0, width, height);
                                                const cx = width / 2;
                                                const cy = height / 2;
                                                const rMax = (Math.min(width, height) / 2) - 10;

                                                // Concentric radar rings
                                                ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.45).toString();
                                                ctx.lineWidth = 1;
                                                for (let k = 1; k <= 3; k++) {
                                                    ctx.beginPath();
                                                    ctx.arc(cx, cy, rMax * (k / 3.0), 0, Math.PI * 2);
                                                    ctx.stroke();
                                                }

                                                // 24-hour perimeter ticks
                                                for (let h = 0; h < 24; h++) {
                                                    const ang = ((h / 24.0) * Math.PI * 2) - Math.PI / 2;
                                                    const major = (h % 6 === 0);
                                                    const r1 = rMax - (major ? 9 : 4);
                                                    ctx.strokeStyle = major ? Theme.text.toString() : Qt.rgba(Theme.sub.r, Theme.sub.g, Theme.sub.b, 0.55).toString();
                                                    ctx.lineWidth = major ? 2 : 1;
                                                    ctx.beginPath();
                                                    ctx.moveTo(cx + Math.cos(ang) * r1, cy + Math.sin(ang) * r1);
                                                    ctx.lineTo(cx + Math.cos(ang) * rMax, cy + Math.sin(ang) * rMax);
                                                    ctx.stroke();
                                                }

                                                // Current time subtle needle
                                                const now = new Date();
                                                const nowFrac = (now.getHours() * 60 + now.getMinutes()) / 1440.0;
                                                const nowAng = (nowFrac * Math.PI * 2) - Math.PI / 2;
                                                ctx.strokeStyle = Qt.rgba(Theme.sub.r, Theme.sub.g, Theme.sub.b, 0.7).toString();
                                                ctx.lineWidth = 1.5;
                                                ctx.beginPath();
                                                ctx.moveTo(cx, cy);
                                                ctx.lineTo(cx + Math.cos(nowAng) * (rMax - 16), cy + Math.sin(nowAng) * (rMax - 16));
                                                ctx.stroke();

                                                // Scheduled trigger beam & wedge
                                                const activeCol = studioWindow.draftEnabled ? Theme.accent : Theme.muted;
                                                if (studioWindow.draftFreq !== "startup") {
                                                    const trigFrac = (studioWindow.draftHour * 60 + studioWindow.draftMinute) / 1440.0;
                                                    const trigAng = (trigFrac * Math.PI * 2) - Math.PI / 2;

                                                    // Radar sweep wedge
                                                    ctx.fillStyle = Qt.rgba(activeCol.r, activeCol.g, activeCol.b, studioWindow.draftEnabled ? 0.22 : 0.10).toString();
                                                    ctx.beginPath();
                                                    ctx.moveTo(cx, cy);
                                                    ctx.arc(cx, cy, rMax - 2, trigAng - 0.26, trigAng + 0.26);
                                                    ctx.closePath();
                                                    ctx.fill();

                                                    // Trigger ray
                                                    ctx.strokeStyle = activeCol.toString();
                                                    ctx.lineWidth = 2.2;
                                                    ctx.beginPath();
                                                    ctx.moveTo(cx, cy);
                                                    ctx.lineTo(cx + Math.cos(trigAng) * (rMax - 4), cy + Math.sin(trigAng) * (rMax - 4));
                                                    ctx.stroke();

                                                    // Glowing node on orbit
                                                    const tx = cx + Math.cos(trigAng) * (rMax - 4);
                                                    const ty = cy + Math.sin(trigAng) * (rMax - 4);
                                                    ctx.fillStyle = activeCol.toString();
                                                    ctx.beginPath();
                                                    ctx.arc(tx, ty, 5, 0, Math.PI * 2);
                                                    ctx.fill();
                                                    ctx.strokeStyle = Theme.text.toString();
                                                    ctx.lineWidth = 1.2;
                                                    ctx.stroke();
                                                } else {
                                                    // Startup pulse ring
                                                    ctx.strokeStyle = activeCol.toString();
                                                    ctx.lineWidth = 3;
                                                    ctx.beginPath();
                                                    ctx.arc(cx, cy, rMax - 6, 0, Math.PI * 2);
                                                    ctx.stroke();
                                                }

                                                // Center hub
                                                ctx.fillStyle = Theme.card.toString();
                                                ctx.beginPath();
                                                ctx.arc(cx, cy, 24, 0, Math.PI * 2);
                                                ctx.fill();
                                                ctx.strokeStyle = activeCol.toString();
                                                ctx.lineWidth = 1.5;
                                                ctx.stroke();
                                            }
                                        }

                                        // Cardinal 24h labels
                                        Text { anchors.top: parent.top; anchors.topMargin: 3; anchors.horizontalCenter: parent.horizontalCenter; text: "00"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                        Text { anchors.bottom: parent.bottom; anchors.bottomMargin: 3; anchors.horizontalCenter: parent.horizontalCenter; text: "12"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                        Text { anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; text: "06"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                        Text { anchors.left: parent.left; anchors.leftMargin: 5; anchors.verticalCenter: parent.verticalCenter; text: "18"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }

                                        // Center digital readout inside hub
                                        Text {
                                            anchors.centerIn: parent
                                            text: studioWindow.draftFreq === "startup"
                                                ? "BOOT"
                                                : (studioWindow.pad2(studioWindow.draftHour) + ":" + studioWindow.pad2(studioWindow.draftMinute))
                                            color: studioWindow.draftEnabled ? Theme.accent : Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        // Bottom countdown badge
                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            implicitWidth: nextLbl.implicitWidth + 10
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.card
                                            border.width: 1
                                            border.color: studioWindow.draftEnabled ? Theme.accent : Theme.border

                                            Text {
                                                id: nextLbl
                                                anchors.centerIn: parent
                                                text: studioWindow.nextTriggerText
                                                color: studioWindow.draftEnabled ? Theme.accent : Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                                font.bold: true
                                            }
                                        }
                                    }

                                    // 7-Day Schedule Activation Matrix
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: [
                                                { l: "MON", sun: false },
                                                { l: "TUE", sun: false },
                                                { l: "WED", sun: false },
                                                { l: "THU", sun: false },
                                                { l: "FRI", sun: false },
                                                { l: "SAT", sun: false },
                                                { l: "SUN", sun: true  }
                                            ]

                                            delegate: Rectangle {
                                                required property var modelData
                                                readonly property bool lit: studioWindow.draftEnabled && (
                                                    studioWindow.draftFreq === "daily"
                                                    || (studioWindow.draftFreq === "weekly" && modelData.sun)
                                                )

                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 24
                                                radius: Theme.radius
                                                color: lit ? Theme.accent : Theme.bg
                                                border.width: 1
                                                border.color: lit ? Theme.text : Theme.border

                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.l
                                                    color: lit ? Theme.contrastOn(Theme.accent) : Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }
                                            }
                                        }
                                    }

                                    // Master enable/disable double-frame button
                                    TactileFrameButton {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34
                                        glyph: studioWindow.draftEnabled ? "󰄬" : "󰏤"
                                        text: studioWindow.draftEnabled ? "AUTO-TIMER: ENABLED" : "AUTO-TIMER: DISABLED"
                                        selected: studioWindow.draftEnabled
                                        accentColor: studioWindow.draftEnabled ? Theme.accent : Theme.warn
                                        onClicked: studioWindow.draftEnabled = !studioWindow.draftEnabled
                                    }
                                }
                            }

                            // Right column: PKG-06 Timer Configuration & Presets
                            Rectangle {
                                id: schedRight
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: Theme.border

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 9

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            implicitWidth: p6Tag.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text
                                            Text {
                                                id: p6Tag
                                                anchors.centerIn: parent
                                                text: "PKG-06"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "制御 // SYSTEMD TIMER CONFIG"
                                            color: Theme.contrastOn(schedRight.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Text {
                                            text: "PERSISTENT"
                                            color: Theme.accent
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                                    // Frequency selector
                                    Text {
                                        text: "FREQUENCY CADENCE"
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        TactileFrameButton {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            text: "DAILY"
                                            selected: studioWindow.draftFreq === "daily"
                                            fontSize: 8
                                            onClicked: studioWindow.draftFreq = "daily"
                                        }
                                        TactileFrameButton {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            text: "WEEKLY (SUN)"
                                            selected: studioWindow.draftFreq === "weekly"
                                            fontSize: 8
                                            onClicked: studioWindow.draftFreq = "weekly"
                                        }
                                        TactileFrameButton {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            text: "ON BOOT (+3M)"
                                            selected: studioWindow.draftFreq === "startup"
                                            fontSize: 8
                                            onClicked: studioWindow.draftFreq = "startup"
                                        }
                                    }

                                    // Mechanical HH:MM picker + Quick Time Presets
                                    Rectangle {
                                        visible: studioWindow.draftFreq !== "startup"
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 92
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 6

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8

                                                TactileFrameButton {
                                                    text: "-1H"
                                                    fontSize: 8
                                                    Layout.preferredWidth: 46
                                                    Layout.preferredHeight: 30
                                                    onClicked: studioWindow.draftHour = (studioWindow.draftHour + 23) % 24
                                                }
                                                TactileFrameButton {
                                                    text: "+1H"
                                                    fontSize: 8
                                                    Layout.preferredWidth: 46
                                                    Layout.preferredHeight: 30
                                                    onClicked: studioWindow.draftHour = (studioWindow.draftHour + 1) % 24
                                                }

                                                Item { Layout.fillWidth: true }

                                                Text {
                                                    text: studioWindow.pad2(studioWindow.draftHour) + ":" + studioWindow.pad2(studioWindow.draftMinute)
                                                    color: Theme.accent
                                                    font.family: Theme.displayFont
                                                    font.pixelSize: 30
                                                }

                                                Item { Layout.fillWidth: true }

                                                TactileFrameButton {
                                                    text: "-15M"
                                                    fontSize: 8
                                                    Layout.preferredWidth: 50
                                                    Layout.preferredHeight: 30
                                                    onClicked: studioWindow.draftMinute = (studioWindow.draftMinute + 45) % 60
                                                }
                                                TactileFrameButton {
                                                    text: "+15M"
                                                    fontSize: 8
                                                    Layout.preferredWidth: 50
                                                    Layout.preferredHeight: 30
                                                    onClicked: studioWindow.draftMinute = (studioWindow.draftMinute + 15) % 60
                                                }
                                            }

                                            // 4 Quick time preset chips
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Repeater {
                                                    model: [
                                                        { h: 9,  m: 0, label: "09:00 MORNING" },
                                                        { h: 14, m: 0, label: "14:00 MIDDAY" },
                                                        { h: 21, m: 0, label: "21:00 EVENING" },
                                                        { h: 2,  m: 0, label: "02:00 NIGHT" }
                                                    ]

                                                    delegate: TactileFrameButton {
                                                        required property var modelData
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 24
                                                        text: modelData.label
                                                        fontSize: 7
                                                        selected: studioWindow.draftHour === modelData.h && studioWindow.draftMinute === modelData.m
                                                        accentColor: Theme.accentSoft
                                                        onClicked: {
                                                            studioWindow.draftHour = modelData.h;
                                                            studioWindow.draftMinute = modelData.m;
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Target & Action double-frame selectors
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 5
                                            Text { text: "SOURCES"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                TactileFrameButton {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 32
                                                    text: "ALL (" + Packages.helper.toUpperCase() + ")"
                                                    selected: studioWindow.draftTarget === "all"
                                                    fontSize: 8
                                                    onClicked: studioWindow.draftTarget = "all"
                                                }
                                                TactileFrameButton {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 32
                                                    text: "PACMAN"
                                                    selected: studioWindow.draftTarget === "pacman"
                                                    fontSize: 8
                                                    onClicked: studioWindow.draftTarget = "pacman"
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 5
                                            Text { text: "ON UPDATES FOUND"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                TactileFrameButton {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 32
                                                    text: "POPUP"
                                                    selected: studioWindow.draftMode === "terminal"
                                                    fontSize: 8
                                                    onClicked: studioWindow.draftMode = "terminal"
                                                }
                                                TactileFrameButton {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 32
                                                    text: "NOTIFY"
                                                    selected: studioWindow.draftMode === "notify"
                                                    fontSize: 8
                                                    onClicked: studioWindow.draftMode = "notify"
                                                }
                                            }
                                        }
                                    }

                                    // Systemd unit spec strip
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10

                                            Text {
                                                text: "UNIT // neo-pkg-update.timer"
                                                color: Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }

                                            Item { Layout.fillWidth: true }

                                            Text {
                                                text: studioWindow.draftEnabled
                                                    ? (studioWindow.draftFreq === "startup"
                                                        ? "OnStartupSec=3min"
                                                        : ((studioWindow.draftFreq === "weekly" ? "Sun *-*-* " : "*-*-* ")
                                                            + studioWindow.pad2(studioWindow.draftHour) + ":" + studioWindow.pad2(studioWindow.draftMinute) + ":00"))
                                                    : "INACTIVE"
                                                color: studioWindow.draftEnabled ? Theme.accent : Theme.muted
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }
                                    }

                                    Item { Layout.fillHeight: true }

                                    TactileFrameButton {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 38
                                        glyph: "󰆓"
                                        text: "SAVE SYSTEMD SCHEDULE"
                                        selected: true
                                        accentColor: studioWindow.headerAccent
                                        fontSize: 9
                                        onClicked: {
                                            Packages.saveSchedule(
                                                studioWindow.draftEnabled,
                                                studioWindow.draftFreq,
                                                studioWindow.draftHour,
                                                studioWindow.draftMinute,
                                                studioWindow.draftTarget,
                                                studioWindow.draftMode
                                            );
                                            studioWindow.statusMsg = "SCHEDULE SAVED";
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
                            text: "[1-4] TABS   [R] CHECK UPDATES   [ESC] CLOSE   ·   " + studioWindow.statusMsg
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingTight
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "PKG-01 // PACMAN + " + Packages.helper.toUpperCase()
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
