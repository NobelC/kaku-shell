pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string colorsPath: home + "/.local/state/quickshell/colors.json"

    // Reactive colors (Catppuccin Mocha fallback)
    property bool dark: true
    property color bg: "#1e1e2e"
    property color card: "#181825"
    property color cardAlt: "#313244"
    property color text: "#ffffff"
    property color sub: "#ffffff"
    property color muted: "#6c7086"
    property color border: "#45475a"
    property color accent: "#cba6f7"
    property color accentSoft: "#89b4fa"
    property color highlight: "#f5c2e7"
    property color accentWarn2: dark ? "#f9a825" : "#d97706"
    property color warn: "#f38ba8"
    property color success: "#a6e3a1"
    property color info: "#89b4fa"

    // Unified pure white text tokens across all wallpapers
    readonly property bool wallpaperDark: true
    readonly property color wallpaperText: "#ffffff"
    readonly property color wallpaperInvert: "#000000"
    readonly property color textOnBg: "#ffffff"
    readonly property color textOnCard: "#ffffff"
    readonly property color textOnCardAlt: "#ffffff"
    readonly property color textOnAccent: "#ffffff"
    readonly property color textOnAccentSoft: "#ffffff"
    readonly property color textOnWarn: "#ffffff"
    readonly property color textOnSuccess: "#ffffff"

    function contrastOn(bgColor) {
        return "#ffffff";
    }

    // Typography tokens
    readonly property string fontFamily: "JetBrainsMono Nerd Font"
    readonly property real trackingTight: 0.6
    readonly property real trackingNormal: 1.0
    readonly property real trackingWide: 1.4
    readonly property string codeTagFont: "JetBrainsMono Nerd Font"
    readonly property int codeTagSize: 10
    readonly property string cjkFont: "Noto Sans CJK JP"
    readonly property string displayFont: "Anton"
    readonly property string industrialFont: cjkFont

    // Neo-brutalist geometry tokens
    readonly property int barHeight: 34
    readonly property int radius: 0
    readonly property int borderWidth: 2
    readonly property int shadowOffset: 4
    readonly property color shadowColor: dark ? "#07070c" : "#181825"
    readonly property color gridColor: Qt.rgba(text.r, text.g, text.b, dark ? 0.08 : 0.10)

    // Spawn-effect tokens (background reveal behind Launcher / Theme Picker)
    readonly property color spawnDimColor: "#121312"
    readonly property real spawnDimOpacity: 0.88
    readonly property real spawnWeaveOpacity: 0.35
    readonly property int spawnTileSize: 64

    // Animation tokens
    readonly property int animFast: 110
    readonly property int animMedium: 170
    readonly property int animSlow: 220
    readonly property int easeOut: Easing.OutExpo
    readonly property int easeIn: Easing.InCubic
    readonly property int easeSmooth: Easing.OutCubic

    // Palette loader and file watcher
    function applyJson(raw) {
        if (!raw || raw.trim() === "") return;
        try {
            const c = JSON.parse(raw);
            if (typeof c.dark === "boolean") root.dark = c.dark;
            if (c.bg) root.bg = c.bg;
            if (c.card) root.card = c.card;
            if (c.cardAlt) root.cardAlt = c.cardAlt;
            root.text = "#ffffff";
            root.sub = "#ffffff";
            if (c.muted) root.muted = c.muted;
            if (c.border) root.border = c.border;
            if (c.accent) root.accent = c.accent;
            if (c.accentSoft) root.accentSoft = c.accentSoft;
            if (c.highlight) root.highlight = c.highlight;
            if (c.warn) root.warn = c.warn;
            if (c.success) root.success = c.success;
            if (c.info) root.info = c.info;
        } catch (e) {
            console.warn("Theme: failed to parse colors.json:", e);
        }
    }

    FileView {
        id: colorsFile
        path: root.colorsPath
        blockLoading: true
        watchChanges: true
        onFileChanged: reloadDebounce.restart()
        onLoaded: root.applyJson(this.text())
    }

    Timer {
        id: reloadDebounce
        interval: 80
        onTriggered: colorsFile.reload()
    }

    Component.onCompleted: {
        try {
            const initial = colorsFile.text();
            if (initial && initial.trim() !== "") {
                root.applyJson(initial);
            }
        } catch (e) {
            console.warn("Theme: failed to load initial colors.json:", e);
        }
    }
}
