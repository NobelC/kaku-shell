pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root


    // Added CaptureStudio overlay state and delayed capture launcher
    property bool studioOpen: false
    property bool studioAlive: false
    property string _pendingStudioAction: ""

    Timer {
        id: studioDelayTimer
        interval: 210
        repeat: false
        onTriggered: {
            const act = root._pendingStudioAction;
            root._pendingStudioAction = "";
            if (!act) return;
            const bin = Quickshell.env("HOME") + "/.local/bin/screen-capture";
            Quickshell.execDetached([bin, act]);
        }
    }

    function openStudio() {
        Niri.closeBarMenu();
        unloadGuard.stop();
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

    // Fallback timer to unload studio if close animation is interrupted
    Timer {
        id: unloadGuard
        interval: 280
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

    function runStudioAction(action) {
        root.closeStudio();
        if (action === "stop" || action === "open-shots" || action === "open-recs") {
            const bin = Quickshell.env("HOME") + "/.local/bin/screen-capture";
            Quickshell.execDetached([bin, action]);
            return;
        }
        root._pendingStudioAction = action;
        studioDelayTimer.restart();
    }
    // Paths and capture state
    readonly property string home: Quickshell.env("HOME")
    readonly property string scriptPath: home + "/.local/bin/screen-capture"
    readonly property string statePath: home + "/.local/state/quickshell/capture.json"

    property bool recording: false
    property string mode: ""
    property string lastFile: ""
    property double startedAt: 0
    property int elapsedSeconds: 0
    property string pendingAction: ""

    signal shutterFlash()

    // Derived labels
    readonly property string lastFileName: {
        if (!lastFile) return "";
        const idx = lastFile.lastIndexOf("/");
        return idx >= 0 ? lastFile.slice(idx + 1) : lastFile;
    }

    readonly property string elapsedText: {
        const m = Math.floor(elapsedSeconds / 60);
        const s = elapsedSeconds % 60;
        return String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0");
    }

    // State parsing
    function parseState(raw) {
        try {
            const d = JSON.parse(raw);
            const prevFile = root.lastFile;
            const prevRecording = root.recording;
            root.recording = !!d.recording;
            root.mode = d.mode || "";
            root.lastFile = d.file || "";
            root.startedAt = Number(d.startedAt) || 0;
            if (root.recording && root.startedAt > 0) {
                root.elapsedSeconds = Math.max(0, Math.floor(Date.now() / 1000) - root.startedAt);
            } else if (!root.recording) {
                root.elapsedSeconds = 0;
            }
            // Trigger flash only when a new screenshot file appears
            if (!root.recording && !prevRecording && root.lastFile !== "" && root.lastFile !== prevFile) {
                root.shutterFlash();
            }
        } catch (e) {
            console.warn("Capture: failed to parse capture.json:", e);
        }
    }

    // Watchers and timers
    FileView {
        id: stateFile
        path: root.statePath
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseState(this.text())
    }

    Timer {
        interval: 1000
        running: root.recording
        repeat: true
        onTriggered: {
            if (root.startedAt > 0) {
                root.elapsedSeconds = Math.max(0, Math.floor(Date.now() / 1000) - root.startedAt);
            } else {
                root.elapsedSeconds += 1;
            }
        }
    }

    Timer {
        id: launchDelay
        interval: 190
        repeat: false
        onTriggered: {
            if (root.pendingAction !== "") {
                const act = root.pendingAction;
                root.pendingAction = "";
                Quickshell.execDetached([root.scriptPath, act]);
            }
        }
    }

    // Actions
    function runDelayed(action) {
        Niri.closeBarMenu();
        root.pendingAction = action;
        launchDelay.restart();
    }

    function captureRegion() {
        if (Niri.activeBarMenu !== "" || Niri.launcherOpen) {
            runDelayed("region");
        } else {
            Quickshell.execDetached([root.scriptPath, "region"]);
        }
    }

    function captureFull() {
        Quickshell.execDetached([root.scriptPath, "full"]);
    }

    function captureWindow() {
        Quickshell.execDetached([root.scriptPath, "window"]);
    }

    function toggleRecordRegion() {
        if (root.recording) stopRecording();
        else runDelayed("record-region");
    }

    function toggleRecordFull() {
        if (root.recording) stopRecording();
        else runDelayed("record-full");
    }

    function toggleRecordGif() {
        if (root.recording) stopRecording();
        else runDelayed("gif");
    }

    function stopRecording() {
        Quickshell.execDetached([root.scriptPath, "stop"]);
    }

    function openScreenshots() {
        Niri.closeBarMenu();
        Quickshell.execDetached([root.scriptPath, "open-shots"]);
    }

    function openRecordings() {
        Niri.closeBarMenu();
        Quickshell.execDetached([root.scriptPath, "open-recs"]);
    }

    Component.onCompleted: {
        try {
            const initial = stateFile.text();
            if (initial && initial.trim() !== "") root.parseState(initial);
        } catch (e) {}
    }

    // IPC interface
    IpcHandler {
        target: "capture"
        function region(): void { root.captureRegion(); }
        function full(): void { root.captureFull(); }
        function window(): void { root.captureWindow(); }
        function recordRegion(): void { root.toggleRecordRegion(); }
        function recordFull(): void { root.toggleRecordFull(); }
        function gif(): void { root.toggleRecordGif(); }
        function stop(): void { root.stopRecording(); }
        function flash(): void { root.shutterFlash(); }
    }
}
