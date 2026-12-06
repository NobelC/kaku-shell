pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Paths and state
    readonly property string home: Quickshell.env("HOME")
    readonly property string scriptPath: home + "/.local/bin/night-light"
    readonly property string statePath: home + "/.local/state/quickshell/night-light"
    property string mode: "auto" // "on" | "off" | "auto"
    property int temp: 4000
    readonly property bool active: mode !== "off"

    // Studio modal lifecycle
    property bool studioOpen: false
    property bool studioAlive: false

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

    function toggleStudio() {
        if (root.studioOpen) root.closeStudio();
        else root.openStudio();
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

    // State watcher
    FileView {
        id: stateFile
        path: root.statePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const parts = this.text().trim().split(":");
            if (parts.length >= 2) {
                root.mode = parts[0];
                const t = parseInt(parts[1]);
                if (!isNaN(t)) root.temp = t;
            }
        }
    }

    // Actions
    function toggle() {
        Quickshell.execDetached([root.scriptPath, "toggle"]);
    }

    function setAuto() {
        Quickshell.execDetached([root.scriptPath, "auto"]);
    }

    function setMode(targetMode) {
        if (targetMode !== "on" && targetMode !== "off" && targetMode !== "auto") return;
        Quickshell.execDetached([root.scriptPath, targetMode]);
    }

    function cycleMode() {
        if (root.mode === "off") root.setMode("auto");
        else if (root.mode === "auto") root.setMode("on");
        else root.setMode("off");
    }

    function setTemp(kelvin) {
        const clamped = Math.max(3000, Math.min(6000, Math.round(kelvin)));
        Quickshell.execDetached([root.scriptPath, "temp", String(clamped)]);
    }

    function stepTemp(delta) {
        Quickshell.execDetached([root.scriptPath, "step", String(delta)]);
    }

    // IPC interface
    IpcHandler {
        target: "nightlight"
        function toggle(): void { root.toggle(); }
        function setAuto(): void { root.setAuto(); }
        function studio(): void { root.toggleStudio(); }
    }
}
