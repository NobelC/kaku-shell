pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Centralized launcher state, IPC handler, usage ranking, and app telemetry store
Singleton {
    id: root

    property bool studioOpen: false
    property bool studioAlive: false
    property var usageCounts: ({})
    property var appMeta: ({})
    property var pkgCache: ({})
    property int totalRamMb: 16384

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")) + "/quickshell"
    readonly property string usagePath: stateDir + "/launcher-usage.json"
    readonly property string metaPath: stateDir + "/launcher-meta.json"

    onStudioOpenChanged: {
        Niri.notifyLauncherState(root.studioOpen);
    }

    function openStudio() {
        unloadGuard.stop();
        Niri.closeBarMenu();
        root.studioAlive = true;
        root.studioOpen = true;
    }

    function closeStudio() {
        root.studioOpen = false;
        unloadGuard.restart();
    }

    function finishClose() {
        unloadGuard.stop();
        if (!root.studioOpen) {
            root.studioAlive = false;
        }
    }

    // Fallback timer to unload overlay if close animation is interrupted
    Timer {
        id: unloadGuard
        interval: 420
        repeat: false
        onTriggered: {
            if (!root.studioOpen) root.studioAlive = false;
        }
    }

    function toggleStudio() {
        if (root.studioOpen) {
            root.closeStudio();
        } else {
            root.openStudio();
        }
    }

    // Compute rank, total launches, and usage share percentage from usageCounts
    function getUsageStats(appId) {
        const counts = root.usageCounts || ({});
        const keys = Object.keys(counts);
        let totalRuns = 0;
        const vals = [];
        for (let i = 0; i < keys.length; i++) {
            const v = Number(counts[keys[i]]) || 0;
            if (v > 0) {
                totalRuns += v;
                vals.push({ id: keys[i], count: v });
            }
        }
        const appRuns = appId ? (Number(counts[appId]) || 0) : 0;
        if (appRuns <= 0 || totalRuns <= 0) {
            return { rank: 0, totalApps: vals.length, totalRuns: totalRuns, sharePct: 0 };
        }
        vals.sort((a, b) => b.count - a.count || a.id.localeCompare(b.id));
        let rank = 1;
        for (let i = 0; i < vals.length; i++) {
            if (vals[i].id === appId) {
                rank = i + 1;
                break;
            }
        }
        const sharePct = Math.round((appRuns / totalRuns) * 100);
        return { rank: rank, totalApps: vals.length, totalRuns: totalRuns, sharePct: sharePct };
    }

    function persistMeta(nextMeta) {
        root.appMeta = nextMeta;
        saveMetaProc.command = [
            "bash", "-c",
            "mkdir -p \"$1\" && printf '%s\\n' \"$2\" >| \"$3\"",
            "bash", root.stateDir, JSON.stringify(nextMeta), root.metaPath
        ];
        saveMetaProc.running = true;
    }

    function recordAppUsage(appId) {
        if (!appId) return;
        const updated = Object.assign({}, root.usageCounts);
        updated[appId] = (updated[appId] || 0) + 1;
        root.usageCounts = updated;
        saveUsageProc.command = [
            "bash", "-c",
            "mkdir -p \"$1\" && printf '%s\\n' \"$2\" >| \"$3\"",
            "bash", root.stateDir, JSON.stringify(updated), root.usagePath
        ];
        saveUsageProc.running = true;
    }

    // Update running averages for RAM (MB) and session duration (minutes)
    function recordRuntimeSample(appId, ramMb, uptimeMins) {
        if (!appId || (ramMb <= 0 && uptimeMins <= 0)) return;
        const nextMeta = Object.assign({}, root.appMeta);
        const cur = Object.assign({}, nextMeta[appId] || {});
        const now = Date.now();
        if (cur.lastSampleAt && (now - cur.lastSampleAt) < 300000) return;

        if (ramMb > 0) {
            const n = (cur.ramSamples || 0) + 1;
            const prev = cur.avgRamMb || ramMb;
            cur.avgRamMb = Math.round(((prev * (n - 1)) + ramMb) / n);
            cur.ramSamples = Math.min(n, 50);
        }
        if (uptimeMins > 0) {
            const m = (cur.timeSamples || 0) + 1;
            const prevT = cur.avgMins || uptimeMins;
            cur.avgMins = Math.round(((prevT * (m - 1)) + uptimeMins) / m);
            cur.timeSamples = Math.min(m, 50);
        }
        cur.lastSampleAt = now;
        nextMeta[appId] = cur;
        root.persistMeta(nextMeta);
    }

    FileView {
        id: usageFile
        path: root.usagePath
        blockLoading: true
        watchChanges: true
        onLoaded: {
            try {
                const parsed = JSON.parse(this.text());
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.usageCounts = parsed;
                }
            } catch (e) {}
        }
    }

    FileView {
        id: metaFile
        path: root.metaPath
        blockLoading: true
        watchChanges: true
        onLoaded: {
            try {
                const parsed = JSON.parse(this.text());
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.appMeta = parsed;
                }
            } catch (e) {}
        }
    }

    FileView {
        id: memInfoFile
        path: "/proc/meminfo"
        blockLoading: true
    }

    Process { id: saveUsageProc }
    Process { id: saveMetaProc }

    Component.onCompleted: {
        try {
            const raw = usageFile.text();
            if (raw && raw.trim() !== "") {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.usageCounts = parsed;
                }
            }
        } catch (e) {}
        try {
            const rawM = metaFile.text();
            if (rawM && rawM.trim() !== "") {
                const parsedM = JSON.parse(rawM);
                if (parsedM && typeof parsedM === "object" && !Array.isArray(parsedM)) {
                    root.appMeta = parsedM;
                }
            }
        } catch (e) {}
        try {
            const memTxt = memInfoFile.text();
            const m = /MemTotal:\s+(\d+)/.exec(memTxt || "");
            if (m && m[1]) {
                root.totalRamMb = Math.max(1024, Math.round(parseInt(m[1], 10) / 1024));
            }
        } catch (e) {}
    }

    // Keep launcher IPC active while LauncherStudio is lazy-loaded
    IpcHandler {
        target: "launcher"
        function toggle(): void { root.toggleStudio(); }
        function open(): void { root.openStudio(); }
        function close(): void { root.closeStudio(); }
    }
}
