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
    property color text: onBg
    property color sub: Qt.rgba(onBg.r, onBg.g, onBg.b, 0.72)
    property color muted: "#6c7086"
    property color border: "#45475a"
    property color accent: "#cba6f7"
    property color accentSoft: "#89b4fa"
    property color highlight: "#f5c2e7"
    property color accentWarn2: dark ? "#f9a825" : "#d97706"
    property color warn: "#f38ba8"
    property color success: "#a6e3a1"
    property color info: "#89b4fa"

    // Convert single sRGB channel to linear light
    function _srgbToLinear(c) {
        return c <= 0.03928 ? (c / 12.92) : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    // Compute WCAG 2.1 relative luminance for any QML color
    function luminanceOf(col) {
        const c = Qt.color(col);
        return 0.2126 * _srgbToLinear(c.r)
             + 0.7152 * _srgbToLinear(c.g)
             + 0.0722 * _srgbToLinear(c.b);
    }

    // Return black or white with higher contrast against the given surface color
    function contrastOn(bgColor) {
        const c = Qt.color(bgColor);
        if (c.a < 0.05) return root.onBg;
        return luminanceOf(c) > 0.179 ? "#000000" : "#ffffff";
    }

    // Per-surface reactive contrast text tokens
    readonly property bool wallpaperDark: luminanceOf(bg) <= 0.179
    readonly property color wallpaperText: onBg
    readonly property color wallpaperInvert: wallpaperDark ? "#000000" : "#ffffff"
    readonly property color onBg: contrastOn(bg)
    readonly property color onCard: contrastOn(card)
    readonly property color onCardAlt: contrastOn(cardAlt)
    readonly property color onAccent: contrastOn(accent)
    readonly property color onAccentSoft: contrastOn(accentSoft)
    readonly property color onHighlight: contrastOn(highlight)
    readonly property color onWarn: contrastOn(warn)
    readonly property color onSuccess: contrastOn(success)
    readonly property color onInfo: contrastOn(info)
    readonly property color textOnAccent: onAccent

    // Compute WCAG 2.1 contrast ratio between two colors
    function contrastRatio(c1, c2) {
        const l1 = luminanceOf(c1);
        const l2 = luminanceOf(c2);
        return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
    }

    // Ensure foreground color stands out against background with a minimum contrast ratio
    function visibleOn(fgColor, bgColor, minRatio) {
        const target = minRatio !== undefined ? minRatio : 3.2;
        if (contrastRatio(fgColor, bgColor) >= target) return fgColor;
        if (contrastRatio(root.accentSoft, bgColor) >= target) return root.accentSoft;
        return contrastOn(bgColor);
    }

    // Semantic workspace tokens
    readonly property color wsActiveFill: accent
    readonly property color wsActiveFrame: accent
    readonly property color wsOccupiedFill: card
    readonly property color wsOccupiedFrame: card
    readonly property color wsOccupiedDot: visibleOn(accent, card, 2.8)
    readonly property color wsEmptyBorder: border

    // Semantic bar module tokens and helpers
    readonly property color barSurfaceIdle: card
    readonly property color barTextIdle: onCard
    readonly property color barDividerIdle: border
    readonly property color barGlyphIdle: visibleOn(accent, card, 3.2)

    function barGlyphFor(col) {
        return visibleOn(col, root.card, 3.2);
    }

    function barDotOn(isActive, activeCol) {
        return isActive ? contrastOn(activeCol) : visibleOn(activeCol, root.card, 2.5);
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
            if (c.muted) root.muted = c.muted;
            if (c.border) root.border = c.border;
            if (c.accent) root.accent = c.accent;
            if (c.accentSoft) root.accentSoft = c.accentSoft;
            if (c.highlight) root.highlight = c.highlight;
            if (c.warn) root.warn = c.warn;
            if (c.success) root.success = c.success;
            if (c.info) root.info = c.info;

            // Derive primary and secondary text contrast from actual bg luminance
            const fg = Qt.color(root.contrastOn(root.bg));
            root.text = fg;
            root.sub = Qt.rgba(fg.r, fg.g, fg.b, 0.72);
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
