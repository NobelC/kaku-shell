pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick

Singleton {
    id: root

    // PAM and paths
    property string pamService: "login"
    readonly property string home: Quickshell.env("HOME")
    readonly property string stateWallpaperFile: home + "/.local/state/quickshell/current-wallpaper"

    // Lock session state
    property bool locked: false
    property string buffer: ""
    property string status: "idle" // "idle" | "checking" | "unlocking" | "error"
    property string message: ""
    readonly property bool busy: status === "checking" || status === "unlocking"
    readonly property bool unlocking: status === "unlocking"
    signal failed

    // User identity
    readonly property string user: Quickshell.env("USER") || "user"
    property string realName: ""
    readonly property string displayName: {
        const n = realName.trim();
        const base = n !== "" ? n.split(/\s+/)[0] : user;
        return base.charAt(0).toUpperCase() + base.slice(1);
    }

    Process {
        id: nameProc
        running: true
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        stdout: StdioCollector {
            onStreamFinished: root.realName = text.trim()
        }
    }

    // Wallpaper state
    property string currentWallpaper: ""

    Process {
        id: wallQueryProc
        command: ["readlink", "-f", root.stateWallpaperFile]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim();
                if (p !== "") root.currentWallpaper = p;
            }
        }
    }

    FileView {
        id: wallStateWatcher
        path: root.stateWallpaperFile
        watchChanges: true
        onFileChanged: root.refreshWallpaper()
    }

    function refreshWallpaper() {
        if (!wallQueryProc.running) wallQueryProc.running = true;
    }

    // Sync lock wallpaper when theme palette reloads
    Connections {
        target: Theme
        function onBgChanged() { root.refreshWallpaper(); }
        function onAccentChanged() { root.refreshWallpaper(); }
    }

    Component.onCompleted: refreshWallpaper()

    // Unlock transition timer
    Timer {
        id: unlockTimer
        interval: 750
        repeat: false
        onTriggered: {
            root.buffer = "";
            root.status = "idle";
            root.message = "";
            root.locked = false;
        }
    }

    // Session actions
    function lock() {
        if (locked) return;
        unlockTimer.stop();
        buffer = "";
        status = "idle";
        message = "";
        locked = true;
    }

    function type(ch) {
        if (busy) return;
        if (status === "error") status = "idle";
        buffer += ch;
    }

    function backspace() {
        if (busy) return;
        buffer = buffer.slice(0, -1);
    }

    function clear() {
        if (busy) return;
        buffer = "";
        if (status === "error") status = "idle";
    }

    function submit() {
        if (busy || buffer.length === 0) return;
        status = "checking";
        message = "";
        pam.config = root.pamService;
        pam.start();
    }

    // PAM authentication
    PamContext {
        id: pam
        config: root.pamService

        onPamMessage: {
            if (responseRequired) respond(root.buffer);
        }

        onCompleted: result => {
            if (result === PamResult.Success) {
                root.buffer = "";
                root.status = "unlocking";
                root.message = "";
                unlockTimer.restart();
            } else {
                root.status = "error";
                root.buffer = "";
                root.message = result === PamResult.MaxTries ? "Too many attempts" : "Incorrect password";
                root.failed();
            }
        }

        onError: err => {
            root.status = "error";
            root.buffer = "";
            root.message = "Authentication error";
            root.failed();
        }
    }

    // IPC interface
    IpcHandler {
        target: "lock"
        function refreshWallpaper(): void { root.refreshWallpaper(); }
        function lock(): void { root.lock(); }
        function isLocked(): bool { return root.locked; }
    }
}
