pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Display state
    readonly property string home: Quickshell.env("HOME")
    readonly property string scriptPath: home + "/.local/bin/display-manager"

    property string primary: "eDP-1"
    property int count: 1
    property var outputs: []
    property string lastRawJson: ""

    property bool studioOpen: false
    property bool studioAlive: false
    property string studioTarget: ""

    readonly property int _screenCount: Quickshell.screens ? Quickshell.screens.length : 0
    on_ScreenCountChanged: delayedRefresh.restart()

    // Output discovery
    Process {
        id: listProc
        command: [root.scriptPath, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text.trim();
                if (!raw || raw === root.lastRawJson) return;
                try {
                    const data = JSON.parse(raw);
                    root.lastRawJson = raw;
                    root.primary = data.primary || "eDP-1";
                    root.count = data.count || 0;
                    root.outputs = data.outputs || [];
                } catch (e) {}
            }
        }
    }

    function refresh() {
        if (!listProc.running) listProc.running = true;
    }

    // Query helpers
    function outputByName(name) {
        for (let i = 0; i < outputs.length; i++) {
            if (outputs[i].name === name) return outputs[i];
        }
        return null;
    }

    function shouldShowBar(screenName) {
        if (!screenName || root.count <= 1 || screenName === root.primary) return true;
        const o = outputByName(screenName);
        if (!o) return true;
        return o.workMode === "individual";
    }

    // Actions
    // Added toggleStudio helper for direct bar icon activation
    function toggleStudio(name) {
        if (root.studioOpen) {
            root.closeStudio();
        } else {
            Niri.closeBarMenu();
            root.openStudio(name || root.primary);
        }
    }

    function openStudio(name) {
        Niri.closeBarMenu();
        root.studioTarget = name || root.primary;
        root.refresh();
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

    function applyConfig(name, mode, scale, transform, workMode, position) {
        Quickshell.execDetached([
            root.scriptPath, "apply",
            String(name),
            String(mode || ""),
            String(scale || 1.0),
            String(transform || "normal"),
            String(workMode || "extend"),
            String(position || "right")
        ]);
        delayedRefresh.restart();
    }

    function setPrimary(name) {
        Quickshell.execDetached([root.scriptPath, "primary", String(name)]);
        delayedRefresh.restart();
    }

    // Refresh timers
    Timer {
        id: delayedRefresh
        interval: 450
        onTriggered: {
            root.lastRawJson = "";
            root.refresh();
        }
    }

    // Poll periodically only while the menu or Display Studio is open
    Timer {
        interval: 2500
        running: root.studioOpen
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: root.refresh()

    // IPC interface
    IpcHandler {
        target: "displays"
        function studio(name: string): void { root.openStudio(name); }
        function refresh(): void {
            root.lastRawJson = "";
            root.refresh();
        }
    }
}
