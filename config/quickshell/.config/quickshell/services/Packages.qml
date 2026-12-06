pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Centralized package manager service (pacman + paru/yay + systemd user timer)
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string scriptPath: home + "/.local/bin/pkg-manager"
    readonly property string statePath: home + "/.local/state/quickshell/packages.json"

    // Studio modal lifecycle
    property bool studioOpen: false
    property bool studioAlive: false

    function openStudio() {
        Niri.closeBarMenu();
        unloadGuard.stop();
        root.studioAlive = true;
        root.studioOpen = true;
        if (root.lastCheck === "NEVER") {
            root.checkUpdates();
        }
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

    function toggleStudio() {
        if (root.studioOpen) root.closeStudio();
        else root.openStudio();
    }

    Timer {
        id: unloadGuard
        interval: 280
        repeat: false
        onTriggered: {
            if (!root.studioOpen) root.studioAlive = false;
        }
    }

    // Telemetry state loaded reactively from packages.json
    property string helper: "paru"
    property string lastCheck: "NEVER"
    property int totalInstalled: 0
    property int explicitCount: 0
    property int aurCount: 0
    property int orphanCount: 0
    property var repoUpdates: []
    property var aurUpdates: []
    readonly property int updateCount: repoUpdates.length + aurUpdates.length
    readonly property bool checking: checkProc.running

    // Schedule state
    property bool schedEnabled: false
    property string schedFreq: "daily"     // "daily" | "weekly" | "startup"
    property int schedHour: 21
    property int schedMinute: 0
    property string schedTarget: "all"     // "all" | "pacman"
    property string schedMode: "notify"    // "notify" | "terminal"

    function parseState(raw) {
        if (!raw || raw.trim() === "") return;
        try {
            const d = JSON.parse(raw);
            if (d.helper) root.helper = String(d.helper);
            if (d.lastCheck) root.lastCheck = String(d.lastCheck);
            root.totalInstalled = Number(d.totalInstalled) || 0;
            root.explicitCount = Number(d.explicitCount) || 0;
            root.aurCount = Number(d.aurCount) || 0;
            root.orphanCount = Number(d.orphanCount) || 0;
            root.repoUpdates = Array.isArray(d.repoUpdates) ? d.repoUpdates : [];
            root.aurUpdates = Array.isArray(d.aurUpdates) ? d.aurUpdates : [];

            if (d.schedule) {
                root.schedEnabled = Boolean(d.schedule.enabled);
                root.schedFreq = String(d.schedule.freq || "daily");
                root.schedHour = Number(d.schedule.hour !== undefined ? d.schedule.hour : 21);
                root.schedMinute = Number(d.schedule.minute !== undefined ? d.schedule.minute : 0);
                root.schedTarget = String(d.schedule.target || "all");
                root.schedMode = String(d.schedule.mode || "notify");
            }
        } catch (e) {
            // Ignore transient partial writes
        }
    }

    FileView {
        id: stateFile
        path: root.statePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseState(this.text())
    }

    Process {
        id: checkProc
        command: [root.scriptPath, "check"]
        onExited: stateFile.reload()
    }

    Process {
        id: schedProc
        onExited: stateFile.reload()
    }

    function checkUpdates() {
        if (!checkProc.running) checkProc.running = true;
    }

    function launchUpgrade(target) {
        const t = target === "pacman" ? "pacman" : "all";
        root.closeStudio();
        Quickshell.execDetached([root.scriptPath, "launch", "upgrade", t]);
    }

    function launchInstall(pkgName) {
        if (!pkgName) return;
        root.closeStudio();
        Quickshell.execDetached([root.scriptPath, "launch", "install", String(pkgName)]);
    }

    function launchRemove(pkgName) {
        if (!pkgName) return;
        root.closeStudio();
        Quickshell.execDetached([root.scriptPath, "launch", "remove", String(pkgName)]);
    }

    function launchClean() {
        root.closeStudio();
        Quickshell.execDetached([root.scriptPath, "launch", "clean"]);
    }

    function saveSchedule(enabled, freq, hour, minute, target, mode) {
        schedProc.command = [
            root.scriptPath,
            "schedule-set",
            enabled ? "1" : "0",
            String(freq),
            String(hour),
            String(minute),
            String(target),
            String(mode)
        ];
        schedProc.running = true;
    }

    IpcHandler {
        target: "packages"
        function toggle(): void { root.toggleStudio(); }
        function check(): void { root.checkUpdates(); }
    }
}
