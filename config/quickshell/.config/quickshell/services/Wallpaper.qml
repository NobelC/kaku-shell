pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Centralized wallpaper overlay state, IPC handler, favorites, and per-wallpaper presets
Singleton {
    id: root

    property bool studioOpen: false
    property bool studioAlive: false
    property var cachedWallpapers: []
    property var paletteCache: ({})
    property var favorites: []
    property var presets: ({})

    // Active options for the currently selected wallpaper
    property string selectedScheme: "scheme-vibrant"
    property int selectedColorIndex: 0
    property string selectedTransition: "wipe"
    property bool themeSync: true
    property string outputTarget: "all"

    readonly property string home: Quickshell.env("HOME")
    readonly property string wallpaperDir: home + "/Pictures/Wallpapers"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")) + "/quickshell"
    readonly property string favoritesPath: stateDir + "/wallpaper-favorites.json"
    readonly property string presetsPath: stateDir + "/wallpaper-presets.json"
    readonly property string setScript: home + "/.local/bin/set-wallpaper"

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

    function isFavorite(path) {
        return !!path && root.favorites.indexOf(path) !== -1;
    }

    function toggleFavorite(path) {
        if (!path) return;
        const next = root.favorites.slice();
        const idx = next.indexOf(path);
        if (idx >= 0) next.splice(idx, 1);
        else next.push(path);
        root.favorites = next;
        saveFavsProc.command = [
            "bash", "-c",
            "mkdir -p \"$1\" && printf '%s\\n' \"$2\" >| \"$3\"",
            "bash", root.stateDir, JSON.stringify(next), root.favoritesPath
        ];
        saveFavsProc.running = true;
    }

    // Load saved scheme, seed index, and transition for a wallpaper (or defaults)
    function loadPresetFor(path) {
        const p = (path && root.presets && root.presets[path]) ? root.presets[path] : null;
        const scheme = (p && typeof p.scheme === "string" && p.scheme !== "") ? p.scheme : "scheme-vibrant";
        const idx = (p && typeof p.index === "number" && p.index >= 0 && p.index <= 3) ? p.index : 0;
        const trans = (p && typeof p.transition === "string" && p.transition !== "") ? p.transition : "wipe";
        if (root.selectedScheme !== scheme) root.selectedScheme = scheme;
        if (root.selectedColorIndex !== idx) root.selectedColorIndex = idx;
        if (root.selectedTransition !== trans) root.selectedTransition = trans;
    }

    // Persist per-wallpaper scheme, seed index, and transition to disk
    function savePresetFor(path, scheme, colorIndex, transition) {
        if (!path) return;
        const next = Object.assign({}, root.presets);
        next[path] = {
            scheme: scheme || "scheme-vibrant",
            index: (typeof colorIndex === "number" && colorIndex >= 0 && colorIndex <= 3) ? colorIndex : 0,
            transition: transition || "wipe"
        };
        root.presets = next;
        savePresetsProc.command = [
            "bash", "-c",
            "mkdir -p \"$1\" && printf '%s\\n' \"$2\" >| \"$3\"",
            "bash", root.stateDir, JSON.stringify(next, null, 2), root.presetsPath
        ];
        savePresetsProc.running = true;
    }

    function applyWallpaper(path) {
        if (!path) return;
        root.savePresetFor(path, root.selectedScheme, root.selectedColorIndex, root.selectedTransition);
        const args = [
            root.setScript,
            path,
            "--scheme", root.selectedScheme,
            "--index", String(root.selectedColorIndex),
            "--transition", root.selectedTransition,
            "--output", root.outputTarget
        ];
        if (!root.themeSync) args.push("--wall-only");
        Quickshell.execDetached(args);
    }

    FileView {
        id: favsFile
        path: root.favoritesPath
        watchChanges: true
        onLoaded: {
            try {
                const parsed = JSON.parse(this.text());
                if (Array.isArray(parsed)) root.favorites = parsed;
            } catch (e) {}
        }
    }

    FileView {
        id: presetsFile
        path: root.presetsPath
        blockLoading: true
        watchChanges: true
        onLoaded: {
            try {
                const parsed = JSON.parse(this.text());
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.presets = parsed;
                }
            } catch (e) {}
        }
    }

    Process { id: saveFavsProc }
    Process { id: savePresetsProc }

    Component.onCompleted: {
        try {
            const raw = presetsFile.text();
            if (raw && raw.trim() !== "") {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.presets = parsed;
                }
            }
        } catch (e) {}
    }

    // Keep wallpaper IPC always active while WallpaperStudio is lazy-loaded
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.toggleStudio(); }
        function open(): void { root.openStudio(); }
        function close(): void { root.closeStudio(); }
    }
}
