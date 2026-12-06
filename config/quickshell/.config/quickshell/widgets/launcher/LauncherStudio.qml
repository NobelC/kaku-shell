import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services"
import "../common"

// Fixed row icon layout and replaced inspector logo with live/package app telemetry
PanelWindow {
    id: launcherWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Launcher.studioAlive
    exclusionMode: ExclusionMode.Ignore
    mask: Launcher.studioOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: Launcher.studioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Two-phase spawn animation state
    property real riseProgress: 0.0
    property real expandProgress: 0.0
    property real contentOpacity: 0.0
    property real trailStrength: 0.0
    property bool isClosing: false

    property string searchText: ""
    property int selectedIndex: 0
    property bool rootArmed: false

    // Inspected metadata for the currently selected app
    property var inspectData: ({
        pkg: "--",
        source: "--",
        version: "",
        diskSize: "--",
        installDate: "--",
        category: "--",
        ramMb: 0,
        cpuPct: "0.0",
        procs: 0,
        uptimeMins: 0
    })

    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real squareSize: 28
    readonly property real panelWidth: width > 0 ? Math.min(730, Math.max(580, width - 80)) : 730
    readonly property real panelHeight: height > 0 ? Math.min(454, Math.max(400, height - 96)) : 454
    readonly property real startCenterY: (height > 0 ? height : 768) + squareSize
    readonly property real targetCenterY: (height > 0 ? height : 768) / 2
    readonly property real animatedWidth: squareSize + ((panelWidth - squareSize) * expandProgress)
    readonly property real animatedHeight: squareSize + ((panelHeight - squareSize) * expandProgress)
    readonly property real currentCenterY: startCenterY + ((targetCenterY - startCenterY) * riseProgress)

    // Root mode ("sudo " / "root " prefix or Shift+Enter)
    readonly property bool hasRootPrefix: /^(sudo|root)\s+/i.test(searchText.trim())
    readonly property bool effectiveRootMode: rootArmed || hasRootPrefix
    readonly property string cleanQuery: searchText.trim().replace(/^(sudo|root)\s+/i, "").trim()
    readonly property color activeAccent: effectiveRootMode ? Theme.warn : Theme.accent

    // Calculator logic with strict allowlist
    readonly property string calcResult: {
        let raw = searchText.trim();
        if (raw.length === 0 || hasRootPrefix) return "";

        const explicit = raw.startsWith("=");
        if (explicit) raw = raw.slice(1).trim();
        if (raw.length === 0) return "";

        const hasDigit = /\d/.test(raw);
        const hasOp = /[+\-*/^%()]|\b(sqrt|sin|cos|tan|log|abs|round|floor|ceil|pi)\b/i.test(raw);
        if (!hasDigit || (!explicit && !hasOp)) return "";

        const stripped = raw
            .replace(/\b(sqrt|sin|cos|tan|log|abs|round|floor|ceil|pi)\b/gi, "")
            .replace(/[0-9.+\-*/^%(),\s]/g, "");
        if (stripped.length > 0) return "";

        const jsExpr = raw
            .replace(/\^/g, "**")
            .replace(/\bpi\b/gi, "Math.PI")
            .replace(/\b(sqrt|sin|cos|tan|log|abs|round|floor|ceil)\b/gi, m => "Math." + m.toLowerCase());

        try {
            const val = Function('"use strict"; return (' + jsExpr + ');')();
            if (typeof val !== "number" || !isFinite(val) || isNaN(val)) return "";
            return String(Number(val.toFixed(10)));
        } catch (e) {
            return "";
        }
    }

    readonly property bool showCalc: calcResult !== ""

    function findRunningToplevel(app) {
        if (!app || !ToplevelManager.toplevels || !ToplevelManager.toplevels.values)
            return null;
        const list = ToplevelManager.toplevels.values;
        const candidates = [];
        if (app.startupClass) candidates.push(String(app.startupClass).toLowerCase());
        if (app.id) {
            const cleanId = String(app.id).toLowerCase().replace(/\.desktop$/, "");
            candidates.push(cleanId);
            const lastSeg = cleanId.split(".").pop();
            if (lastSeg && lastSeg.length > 2) candidates.push(lastSeg);
        }
        if (app.name) candidates.push(String(app.name).toLowerCase());

        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            if (!tl) continue;
            const aid = String(tl.appId || "").toLowerCase();
            const title = String(tl.title || "").toLowerCase();
            for (let j = 0; j < candidates.length; j++) {
                const c = candidates[j];
                if (!c) continue;
                if (aid === c || (aid.length > 0 && (aid.indexOf(c) !== -1 || c.indexOf(aid) !== -1)))
                    return tl;
                if (c.length >= 4 && title.indexOf(c) !== -1)
                    return tl;
            }
        }
        return null;
    }

    function fuzzyScore(text, query) {
        if (!text || !query) return -1;
        const t = text.toLowerCase();
        const q = query.toLowerCase();

        if (t === q) return 10000;
        if (t.startsWith(q)) return 6000 - (t.length - q.length);

        const subIdx = t.indexOf(q);
        if (subIdx !== -1) {
            const boundary = (subIdx === 0 || /[\s\-_./]/.test(t[subIdx - 1])) ? 500 : 0;
            return 3500 + boundary - (subIdx * 10);
        }

        let qi = 0;
        let score = 0;
        let streak = 0;
        let lastMatch = -2;

        for (let ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t[ti] === q[qi]) {
                score += 100;
                if (ti === lastMatch + 1) {
                    streak += 1;
                    score += streak * 45;
                } else {
                    streak = 0;
                }
                if (ti === 0 || /[\s\-_./]/.test(t[ti - 1])) {
                    score += 120;
                }
                lastMatch = ti;
                qi++;
            } else if (qi > 0) {
                score -= 2;
            }
        }

        return qi === q.length ? Math.max(1, score - (t.length - q.length)) : -1;
    }

    function relaxedFuzzyScore(text, query) {
        if (!text || !query) return 0;
        const t = text.toLowerCase();
        const q = query.toLowerCase();

        let qi = 0;
        let matched = 0;
        let streak = 0;
        let lastIdx = -2;

        for (let ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t[ti] === q[qi]) {
                matched += 1;
                streak = (ti === lastIdx + 1) ? (streak + 1) : 0;
                lastIdx = ti;
                qi += 1;
            }
        }

        let charHits = 0;
        for (let i = 0; i < q.length; i++) {
            if (t.indexOf(q[i]) !== -1) charHits += 1;
        }

        return (matched * 40) + (streak * 25) + (charHits * 8) - Math.min(30, t.length);
    }

    readonly property var topApps: {
        const all = Array.from(DesktopEntries.applications.values);
        const query = launcherWindow.cleanQuery.toLowerCase();
        const counts = Launcher.usageCounts;

        const seenNames = {};
        const scored = [];
        const candidates = [];

        for (let i = 0; i < all.length; i++) {
            const app = all[i];
            if (!app || app.noDisplay) continue;

            const name = (app.name || "").trim();
            const nameLower = name.toLowerCase();
            if (nameLower !== "" && seenNames[nameLower]) continue;
            if (nameLower !== "") seenNames[nameLower] = true;

            const key = app.id || app.name || "";
            const use = counts[key] || 0;
            candidates.push({ app: app, name: name, nameLower: nameLower, use: use });

            let score = 0;
            if (query !== "") {
                const sName = launcherWindow.fuzzyScore(name, query);
                const sGen = launcherWindow.fuzzyScore(app.genericName || "", query);
                const sCom = launcherWindow.fuzzyScore(app.comment || "", query);
                const sExec = launcherWindow.fuzzyScore(app.execString || "", query);

                const best = Math.max(
                    sName,
                    sGen > 0 ? Math.floor(sGen * 0.75) : -1,
                    sCom > 0 ? Math.floor(sCom * 0.55) : -1,
                    sExec > 0 ? Math.floor(sExec * 0.65) : -1
                );
                if (best < 0) continue;
                score = best;
            }

            scored.push({ app: app, score: score, use: use, nameLower: nameLower });
        }

        scored.sort((a, b) => {
            if (query !== "") {
                const totalA = a.score + Math.min(a.use * 35, 350);
                const totalB = b.score + Math.min(b.use * 35, 350);
                if (totalA !== totalB) return totalB - totalA;
            } else if (a.use !== b.use) {
                return b.use - a.use;
            }
            return a.nameLower.localeCompare(b.nameLower);
        });

        const out = [];
        const picked = {};
        const limit = Math.min(5, scored.length);
        for (let i = 0; i < limit; i++) {
            const item = scored[i];
            out.push(item.app);
            picked[item.nameLower] = true;
        }

        if (out.length < 5 && candidates.length > out.length) {
            const fallback = [];
            for (let i = 0; i < candidates.length; i++) {
                const c = candidates[i];
                if (picked[c.nameLower]) continue;
                const rScore = query !== ""
                    ? Math.max(
                        launcherWindow.relaxedFuzzyScore(c.name, query),
                        Math.floor(launcherWindow.relaxedFuzzyScore(c.app.genericName || "", query) * 0.75),
                        Math.floor(launcherWindow.relaxedFuzzyScore(c.app.comment || "", query) * 0.55)
                    )
                    : 0;
                fallback.push({ app: c.app, rScore: rScore, use: c.use, nameLower: c.nameLower });
            }

            fallback.sort((a, b) => {
                const totalA = a.rScore + Math.min(a.use * 30, 300);
                const totalB = b.rScore + Math.min(b.use * 30, 300);
                if (totalA !== totalB) return totalB - totalA;
                return a.nameLower.localeCompare(b.nameLower);
            });

            for (let i = 0; i < fallback.length && out.length < 5; i++) {
                out.push(fallback[i].app);
            }
        }

        return out;
    }

    readonly property var selectedApp: (topApps.length > 0 && selectedIndex >= 0 && selectedIndex < topApps.length)
        ? topApps[selectedIndex]
        : null
    readonly property string selectedAppKey: selectedApp ? (selectedApp.id || selectedApp.name || "") : ""
    readonly property var selectedToplevel: (Launcher.studioOpen && selectedApp)
        ? findRunningToplevel(selectedApp)
        : null
    readonly property int selectedUsage: selectedAppKey ? (Launcher.usageCounts[selectedAppKey] || 0) : 0
    readonly property var selectedMeta: selectedAppKey ? (Launcher.appMeta[selectedAppKey] || ({})) : ({})
    readonly property var usageStats: {
        const _counts = Launcher.usageCounts;
        return Launcher.getUsageStats(selectedAppKey);
    }
    readonly property bool isSelectedLive: selectedToplevel !== null || inspectData.procs > 0

    // Parse pacman / du disk size strings into MiB for relative footprint bar
    function parseDiskMb(str) {
        if (!str || str === "--" || str === "...") return 0;
        const m = /([\d.]+)\s*([KMGT])?/i.exec(String(str));
        if (!m) return 0;
        const val = parseFloat(m[1]) || 0;
        const unit = (m[2] || "M").toUpperCase();
        if (unit === "G") return val * 1024;
        if (unit === "K") return val / 1024;
        if (unit === "T") return val * 1024 * 1024;
        return val;
    }

    readonly property int ramPctLive: inspectData.procs > 0
        ? Math.min(100, Math.max(1, Math.round((inspectData.ramMb / Math.max(1024, Launcher.totalRamMb)) * 100)))
        : 0
    readonly property int diskFootprintPct: {
        const mb = parseDiskMb(inspectData.diskSize);
        if (mb <= 0) return 0;
        return Math.min(100, Math.max(8, Math.round((mb / 1024.0) * 100)));
    }
    readonly property int footprintPct: inspectData.procs > 0 ? ramPctLive : diskFootprintPct
    readonly property string footprintLabel: inspectData.procs > 0
        ? (ramPctLive + "% RAM · " + inspectData.cpuPct + "% CPU")
        : ((inspectData.diskSize && inspectData.diskSize !== "--") ? (inspectData.diskSize + " DISK") : "--")

    function formatDuration(mins) {
        if (!mins || mins <= 0) return "--";
        if (mins < 60) return mins + "m";
        const h = Math.floor(mins / 60);
        const m = mins % 60;
        return m > 0 ? (h + "h " + m + "m") : (h + "h");
    }

    function extractBinary(execStr) {
        const clean = stripFieldCodes(execStr);
        if (!clean) return "";
        const parts = clean.split(/\s+/);
        for (let i = 0; i < parts.length; i++) {
            const tok = parts[i].replace(/^["']|["']$/g, "");
            if (!tok || tok === "env" || tok.indexOf("=") !== -1) continue;
            return tok;
        }
        return "";
    }

    function requestInspect() {
        const app = launcherWindow.selectedApp;
        if (!app || !Launcher.studioOpen) return;
        const appKey = app.id || app.name || "";
        const bin = extractBinary(app.execString || "");
        const cached = Launcher.pkgCache[appKey] || null;
        const cats = (app.categories && app.categories.length > 0)
            ? Array.from(app.categories).filter(c => c && c !== "GTK" && c !== "Qt" && c !== "Application").slice(0, 2).join(" · ").toUpperCase()
            : "";

        if (cached) {
            inspectData = Object.assign({}, inspectData, cached, {
                category: cached.category || cats || "--"
            });
        } else {
            inspectData = {
                pkg: "...",
                source: "...",
                version: "",
                diskSize: "...",
                installDate: "...",
                category: cats || "--",
                ramMb: 0,
                cpuPct: "0.0",
                procs: 0,
                uptimeMins: 0
            };
        }

        if (inspectProc.running) inspectProc.running = false;
        inspectProc.targetKey = appKey;
        inspectProc.hasCachedPkg = Boolean(cached);
        inspectProc.fallbackCat = cats;
        // Collect live process RAM/CPU/uptime and (if uncached) pacman/AppImage package info
        inspectProc.command = [
            "bash", "-c",
            "bin=\"$1\"; app_id=\"$2\"; need_pkg=\"$3\"; " +
            "bin_base=\"$(basename \"$bin\" 2>/dev/null || echo '')\"; " +
            "ram_mb=0; cpu_pct='0.0'; procs=0; up_mins=0; " +
            "if [ -n \"$bin_base\" ]; then " +
            "  read -r procs ram_mb cpu_pct up_mins <<< \"$(ps -eo comm=,rss=,%cpu=,etimes= 2>/dev/null | awk -v b=\"${bin_base:0:15}\" 'BEGIN{IGNORECASE=1} index($1, b)==1 {c++; r+=$2; p+=$3; if($4>m) m=$4} END{printf \"%d %d %.1f %d\", c+0, int((r+512)/1024), p+0, int(m/60)}')\"; " +
            "fi; " +
            "pkg=''; src=''; ver=''; dsize=''; idate=''; cat=''; " +
            "if [ \"$need_pkg\" = \"1\" ]; then " +
            "  real_bin=\"$(command -v \"$bin\" 2>/dev/null || echo \"$bin\")\"; " +
            "  [ -e \"$real_bin\" ] && real_bin=\"$(readlink -f \"$real_bin\" 2>/dev/null || echo \"$real_bin\")\"; " +
            "  if [[ \"$real_bin\" == *.AppImage || \"$real_bin\" == *\"/Applications/\"* ]]; then " +
            "    pkg=\"$(basename \"$real_bin\")\"; src='APPIMAGE'; " +
            "    [ -f \"$real_bin\" ] && dsize=\"$(du -h \"$real_bin\" 2>/dev/null | awk '{print $1}')\" && idate=\"$(stat -c '%y' \"$real_bin\" 2>/dev/null | cut -d' ' -f1)\"; " +
            "  elif [[ \"$bin\" == *flatpak* ]]; then " +
            "    pkg=\"${app_id%.desktop}\"; src='FLATPAK'; " +
            "  elif [ -n \"$real_bin\" ] && [ -e \"$real_bin\" ]; then " +
            "    pkg=\"$(pacman -Qoq \"$real_bin\" 2>/dev/null | head -n 1 || true)\"; " +
            "    if [ -n \"$pkg\" ]; then " +
            "      if pacman -Qmq \"$pkg\" >/dev/null 2>&1; then src='AUR'; else src='REPO'; fi; " +
            "      info=\"$(LC_ALL=C pacman -Qi \"$pkg\" 2>/dev/null || true)\"; " +
            "      ver=\"$(printf '%s\\n' \"$info\" | awk -F': ' '/^Version/{print $2; exit}')\"; " +
            "      dsize=\"$(printf '%s\\n' \"$info\" | awk -F': ' '/^Installed Size/{print $2; exit}')\"; " +
            "      raw_date=\"$(printf '%s\\n' \"$info\" | awk -F': ' '/^Install Date/{print $2; exit}')\"; " +
            "      idate=\"$(date -d \"$raw_date\" '+%Y-%m-%d' 2>/dev/null || printf '%s' \"$raw_date\" | awk '{print $2, $3, $5}')\"; " +
            "    else " +
            "      pkg=\"$bin_base\"; src='LOCAL'; " +
            "      idate=\"$(stat -c '%y' \"$real_bin\" 2>/dev/null | cut -d' ' -f1)\"; " +
            "    fi; " +
            "  fi; " +
            "  desk=\"$(find /usr/share/applications \"$HOME/.local/share/applications\" -maxdepth 2 -name \"${app_id%.desktop}.desktop\" 2>/dev/null | head -n 1 || true)\"; " +
            "  if [ -n \"$desk\" ]; then " +
            "    cat=\"$(grep -m1 '^Categories=' \"$desk\" 2>/dev/null | cut -d= -f2- | tr ';' '\\n' | grep -Ev '^(|GTK|Qt|Application|GNOME|KDE|X-.*)$' | head -n 2 | paste -sd' · ' - || true)\"; " +
            "  fi; " +
            "fi; " +
            "printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\\n' \"$pkg\" \"$src\" \"$ver\" \"$dsize\" \"$idate\" \"$cat\" \"$procs\" \"$ram_mb\" \"$cpu_pct\" \"$up_mins\"",
            "bash", bin, appKey, cached ? "0" : "1"
        ];
        inspectProc.running = true;
    }

    Timer {
        id: inspectDebounce
        interval: 70
        repeat: false
        onTriggered: launcherWindow.requestInspect()
    }

    Process {
        id: inspectProc
        property string targetKey: ""
        property bool hasCachedPkg: false
        property string fallbackCat: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const line = this.text.trim();
                if (!line || inspectProc.targetKey !== launcherWindow.selectedAppKey) return;
                const p = line.split("|");
                if (p.length < 10) return;

                const procs = parseInt(p[6], 10) || 0;
                const ramMb = parseInt(p[7], 10) || 0;
                const cpuPct = p[8] || "0.0";
                const upMins = parseInt(p[9], 10) || 0;

                let basePkg = Launcher.pkgCache[inspectProc.targetKey] || null;
                if (!inspectProc.hasCachedPkg) {
                    basePkg = {
                        pkg: p[0] || "--",
                        source: p[1] || "SYSTEM",
                        version: p[2] || "",
                        diskSize: p[3] || "--",
                        installDate: p[4] || "--",
                        category: (p[5] || inspectProc.fallbackCat || "UTILITY").toUpperCase()
                    };
                    const nextCache = Object.assign({}, Launcher.pkgCache);
                    nextCache[inspectProc.targetKey] = basePkg;
                    Launcher.pkgCache = nextCache;
                }

                launcherWindow.inspectData = {
                    pkg: basePkg ? basePkg.pkg : "--",
                    source: basePkg ? basePkg.source : "--",
                    version: basePkg ? basePkg.version : "",
                    diskSize: basePkg ? basePkg.diskSize : "--",
                    installDate: basePkg ? basePkg.installDate : "--",
                    category: basePkg ? basePkg.category : "--",
                    procs: procs,
                    ramMb: ramMb,
                    cpuPct: cpuPct,
                    uptimeMins: upMins
                };

                if (procs > 0 && (ramMb > 0 || upMins > 0)) {
                    Launcher.recordRuntimeSample(inspectProc.targetKey, ramMb, upMins);
                }
            }
        }
    }

    onTopAppsChanged: {
        selectedIndex = 0;
        inspectDebounce.restart();
    }
    onSelectedIndexChanged: inspectDebounce.restart()
    onSearchTextChanged: {
        if (!hasRootPrefix && rootArmed) rootArmed = false;
    }

    function copyCalcResult() {
        if (!showCalc) return;
        Quickshell.execDetached(["wl-copy", "--", calcResult]);
        Launcher.closeStudio();
    }

    function stripFieldCodes(execStr) {
        return (execStr || "").replace(/%[fFuUdDnNickvm]/g, "").trim();
    }

    function isSingleInstanceApp(app) {
        if (!app) return false;
        const token = (
            String(app.id || "") + " " +
            String(app.startupClass || "") + " " +
            String(app.name || "")
        ).toLowerCase();
        const singleApps = [
            "spotify", "discord", "vesktop", "steam",
            "telegram", "obsidian", "simpmusic", "slack",
            "whatsapp", "bitwarden", "1password"
        ];
        for (let i = 0; i < singleApps.length; i++) {
            if (token.indexOf(singleApps[i]) !== -1) return true;
        }
        return false;
    }

    function launchSelected(asRoot) {
        if (showCalc && topApps.length === 0) {
            copyCalcResult();
            return;
        }
        if (topApps.length === 0) return;
        const app = topApps[selectedIndex];
        if (!app) return;

        const runRoot = Boolean(asRoot || effectiveRootMode);
        const existing = !runRoot ? findRunningToplevel(app) : null;

        Launcher.recordAppUsage(app.id || app.name);
        Launcher.closeStudio();

        if (existing && isSingleInstanceApp(app)) {
            existing.activate();
            return;
        }

        if (runRoot) {
            const cmd = stripFieldCodes(app.execString);
            if (!cmd) return;
            if (app.runInTerminal) {
                Quickshell.execDetached(["ghostty", "-e", "sudo", "bash", "-c", cmd]);
            } else {
                Quickshell.execDetached([
                    "bash", "-c",
                    'pkexec env DISPLAY="$DISPLAY" WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" sh -c "$1"',
                    "bash", cmd
                ]);
            }
            return;
        }

        if (app.runInTerminal) {
            Quickshell.execDetached(["ghostty", "-e", "bash", "-c", app.execString]);
        } else {
            app.execute();
        }
    }

    function startOpenAnim() {
        closeAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        shockwaveFrame.scale = 1.0;
        isClosing = false;
        riseProgress = 0.0;
        expandProgress = 0.0;
        contentOpacity = 0.0;
        trailStrength = 0.0;
        searchText = "";
        selectedIndex = 0;
        rootArmed = false;
        openAnim.restart();
        searchInput.forceActiveFocus();
        inspectDebounce.restart();
    }

    function startCloseAnim() {
        if (isClosing) return;
        openAnim.stop();
        shockwaveAnim.stop();
        shockwaveFrame.opacity = 0.0;
        SpawnFX.release();
        rootArmed = false;
        isClosing = true;
        closeAnim.restart();
    }

    SequentialAnimation {
        id: openAnim

        // Phase 1: square rises spinning with 6-ghost trail
        ParallelAnimation {
            NumberAnimation {
                target: launcherWindow
                property: "riseProgress"
                from: 0.0
                to: 1.0
                duration: 210
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                NumberAnimation { target: launcherWindow; property: "trailStrength"; from: 0.0; to: 1.0; duration: 50 }
                PauseAnimation { duration: 110 }
                NumberAnimation { target: launcherWindow; property: "trailStrength"; to: 0.0; duration: 50 }
            }
        }

        ScriptAction { script: { SpawnFX.trigger(); shockwaveAnim.restart(); } }

        // Phase 2: expand to full modal and fade in content
        ParallelAnimation {
            NumberAnimation {
                target: launcherWindow
                property: "expandProgress"
                from: 0.0
                to: 1.0
                duration: 180
                easing.type: Easing.OutExpo
            }
            SequentialAnimation {
                PauseAnimation { duration: 55 }
                NumberAnimation {
                    target: launcherWindow
                    property: "contentOpacity"
                    from: 0.0
                    to: 1.0
                    duration: 115
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closeAnim

        // Phase 1: hide content and collapse back to center square
        ParallelAnimation {
            NumberAnimation { target: launcherWindow; property: "contentOpacity"; to: 0.0; duration: 60; easing.type: Easing.InCubic }
            NumberAnimation { target: launcherWindow; property: "expandProgress"; to: 0.0; duration: 110; easing.type: Easing.InCubic }
        }

        // Phase 2: fall down spinning with trail
        ParallelAnimation {
            NumberAnimation { target: launcherWindow; property: "riseProgress"; to: 0.0; duration: 135; easing.type: Easing.InCubic }
            SequentialAnimation {
                NumberAnimation { target: launcherWindow; property: "trailStrength"; to: 0.85; duration: 30 }
                PauseAnimation { duration: 65 }
                NumberAnimation { target: launcherWindow; property: "trailStrength"; to: 0.0; duration: 40 }
            }
        }

        onFinished: Launcher.finishClose()
    }

    Component.onCompleted: {
        if (Launcher.studioOpen) {
            startOpenAnim();
        }
    }

    Component.onDestruction: {
        if (SpawnFX.active) SpawnFX.release();
    }

    Connections {
        target: Launcher
        function onStudioOpenChanged() {
            if (Launcher.studioOpen) {
                launcherWindow.startOpenAnim();
            } else {
                launcherWindow.startCloseAnim();
            }
        }
    }

    Region { id: emptyRegion }

    // Click-outside dismiss area (background dim handled by SpawnFX)
    MouseArea {
        anchors.fill: parent
        enabled: Launcher.studioOpen
        onClicked: Launcher.closeStudio()
    }

    // Rotating 6-square ghost trail
    Repeater {
        model: 6

        delegate: Rectangle {
            required property int index
            readonly property real lag: (index + 1) * 0.085
            readonly property real trailP: launcherWindow.isClosing
                ? Math.min(1.0, launcherWindow.riseProgress + lag)
                : Math.max(0.0, launcherWindow.riseProgress - lag)
            readonly property real ghostSize: launcherWindow.squareSize * (1.0 - (index * 0.10))

            width: ghostSize
            height: ghostSize
            x: (launcherWindow.width - width) / 2
            y: launcherWindow.startCenterY + ((launcherWindow.targetCenterY - launcherWindow.startCenterY) * trailP) - (height / 2)
            rotation: trailP * 360
            radius: Theme.radius
            color: (index % 2 === 0) ? launcherWindow.activeAccent : "transparent"
            border.width: Theme.borderWidth
            border.color: launcherWindow.activeAccent
            opacity: launcherWindow.trailStrength * Math.max(0.08, 0.58 - (index * 0.085))
            visible: launcherWindow.trailStrength > 0.01 && trailP > 0.01 && trailP < 0.995
            antialiasing: true
        }
    }

    // Perimeter shockwave frame triggered on Phase 2 expansion
    Rectangle {
        id: shockwaveFrame
        width: launcherWindow.panelWidth
        height: launcherWindow.panelHeight
        x: (launcherWindow.width - width) / 2
        y: launcherWindow.targetCenterY - (height / 2)
        radius: Theme.radius
        color: "transparent"
        border.width: Theme.borderWidth
        border.color: launcherWindow.activeAccent
        opacity: 0.0
        scale: 1.0
        visible: opacity > 0.01

        ParallelAnimation {
            id: shockwaveAnim
            NumberAnimation { target: shockwaveFrame; property: "scale"; from: 0.88; to: 1.08; duration: 220; easing.type: Easing.OutExpo }
            NumberAnimation { target: shockwaveFrame; property: "opacity"; from: 0.85; to: 0.0; duration: 220; easing.type: Easing.OutCubic }
        }
    }

    // Main animated panel container (28x28 square expanding to full modal)
    Item {
        id: panelWrap
        width: launcherWindow.animatedWidth
        height: launcherWindow.animatedHeight
        x: (launcherWindow.width - width) / 2
        y: launcherWindow.currentCenterY - (height / 2)
        rotation: launcherWindow.riseProgress * 360

        // Hard offset shadow revealed during expansion
        Rectangle {
            x: launcherWindow.shadowSize
            y: launcherWindow.shadowSize
            width: parent.width
            height: parent.height
            radius: Theme.radius
            color: launcherWindow.activeAccent
            opacity: launcherWindow.expandProgress

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        // Main brutalist container
        Rectangle {
            id: panelBody
            anchors.fill: parent
            radius: Theme.radius
            color: launcherWindow.expandProgress < 0.12 ? launcherWindow.activeAccent : Theme.bg
            border.width: Theme.borderWidth
            border.color: launcherWindow.expandProgress < 0.12
                ? launcherWindow.activeAccent
                : (launcherWindow.effectiveRootMode ? Theme.warn : Theme.text)
            clip: true

            MouseArea { anchors.fill: parent }

            // Fixed-size content host to prevent layout reflow while expanding
            Item {
                anchors.centerIn: parent
                width: launcherWindow.panelWidth - (Theme.borderWidth * 2)
                height: launcherWindow.panelHeight - (Theme.borderWidth * 2)
                opacity: launcherWindow.contentOpacity
                visible: launcherWindow.contentOpacity > 0.01

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                // Flush top header banner
                Rectangle {
                    id: surfBg_1
                    Layout.fillWidth: true
                    implicitHeight: 44
                    color: launcherWindow.activeAccent

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            implicitWidth: appCode.implicitWidth + 12
                            implicitHeight: 22
                            radius: Theme.radius
                            color: Theme.bg

                            Text {
                                id: appCode
                                anchors.centerIn: parent
                                text: launcherWindow.effectiveRootMode ? "ROOT-01" : "APP-01"
                                color: launcherWindow.activeAccent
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
                                text: launcherWindow.effectiveRootMode
                                    ? "特権 // ELEVATED LAUNCHER"
                                    : "起動 // LAUNCHER STUDIO"
                                color: Theme.contrastOn(surfBg_1.color)
                                font.family: Theme.cjkFont
                                font.pixelSize: 13
                                font.bold: true
                                font.letterSpacing: Theme.trackingWide
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: launcherWindow.effectiveRootMode
                                    ? "PKEXEC / SUDO ARMED — PRESS [↵] TO EXECUTE"
                                    : "FUZZY APPS  ·  CALC  ·  LIVE TELEMETRY"
                                color: Theme.contrastOn(surfBg_1.color)
                                opacity: 0.85
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                                elide: Text.ElideRight
                            }
                        }

                        HankoStamp {
                            kanji: launcherWindow.effectiveRootMode ? "特権" : "起動"
                            stampColor: Theme.bg
                            stampSize: 22
                            vertical: false
                            stampRotation: -3
                        }

                        Rectangle {
                            width: 26
                            height: 26
                            radius: Theme.radius
                            color: closeHover.containsMouse ? Theme.text : Theme.bg
                            border.width: 1
                            border.color: Theme.bg

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: closeHover.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: closeHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Launcher.closeStudio()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_1
                                x: closeHover.pressed ? 2 : (closeHover.containsMouse ? -1 : 0)
                                y: closeHover.pressed ? 2 : (closeHover.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_1.x
                                y: 2 - tactileTx_1.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: closeHover.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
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

                // Body: top search bar + two-column results and telemetry inspector
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 10
                    spacing: 8

                    // Top search input bar
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: Theme.radius
                        color: Theme.card
                        border.width: Theme.borderWidth
                        border.color: searchInput.activeFocus ? launcherWindow.activeAccent : Theme.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: launcherWindow.effectiveRootMode ? "#" : "❯"
                                color: launcherWindow.activeAccent
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                color: Theme.text
                                selectionColor: launcherWindow.activeAccent
                                selectedTextColor: Theme.bg
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                clip: true
                                text: launcherWindow.searchText
                                onTextChanged: launcherWindow.searchText = text

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "SEARCH APPS  ·  CALC (=)  ·  SUDO  ·  ⇧↵ ROOT"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 10
                                    font.bold: true
                                    visible: searchInput.text.length === 0
                                }

                                Keys.onEscapePressed: {
                                    if (launcherWindow.rootArmed) {
                                        launcherWindow.rootArmed = false;
                                    } else {
                                        Launcher.closeStudio();
                                    }
                                }

                                Keys.onUpPressed: {
                                    if (launcherWindow.topApps.length > 0) {
                                        launcherWindow.selectedIndex =
                                            (launcherWindow.selectedIndex - 1 + launcherWindow.topApps.length) %
                                            launcherWindow.topApps.length;
                                    }
                                }

                                Keys.onDownPressed: {
                                    if (launcherWindow.topApps.length > 0) {
                                        launcherWindow.selectedIndex =
                                            (launcherWindow.selectedIndex + 1) %
                                            launcherWindow.topApps.length;
                                    }
                                }

                                Keys.onReturnPressed: event => {
                                    if ((event.modifiers & Qt.ShiftModifier) && !launcherWindow.effectiveRootMode) {
                                        launcherWindow.rootArmed = true;
                                    } else if (launcherWindow.showCalc && launcherWindow.searchText.trim().startsWith("=")) {
                                        launcherWindow.copyCalcResult();
                                    } else {
                                        launcherWindow.launchSelected(false);
                                    }
                                }

                                Keys.onEnterPressed: event => {
                                    if ((event.modifiers & Qt.ShiftModifier) && !launcherWindow.effectiveRootMode) {
                                        launcherWindow.rootArmed = true;
                                    } else if (launcherWindow.showCalc && launcherWindow.searchText.trim().startsWith("=")) {
                                        launcherWindow.copyCalcResult();
                                    } else {
                                        launcherWindow.launchSelected(false);
                                    }
                                }
                            }

                            Rectangle {
                                visible: launcherWindow.showCalc
                                implicitWidth: calcPill.implicitWidth + 10
                                implicitHeight: 20
                                radius: Theme.radius
                                color: calcArea.containsMouse ? Theme.text : Theme.info

                                Text {
                                    id: calcPill
                                    anchors.centerIn: parent
                                    text: "= " + launcherWindow.calcResult + "  [COPY]"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }

                                MouseArea {
                                    id: calcArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: launcherWindow.copyCalcResult()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: calcArea.pressed ? 2 : (calcArea.containsMouse ? -1 : 0)
                                    y: calcArea.pressed ? 2 : (calcArea.containsMouse ? -1 : 0)
                                    Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    z: -1
                                    x: 2 - tactileTx_2.x
                                    y: 2 - tactileTx_2.y
                                    width: parent.width
                                    height: parent.height
                                    radius: parent.radius
                                    color: calcArea.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }

                    // Asymmetric two-column area: Left 5-app list (52%) + Right Telemetry Inspector (48%)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8

                        // LEFT COLUMN: 5 App Results with strictly bounded 24x24 icons
                        Rectangle {
                            Layout.fillHeight: true
                            Layout.fillWidth: true
                            Layout.preferredWidth: 52
                            radius: Theme.radius
                            color: Theme.bg
                            border.width: Theme.borderWidth
                            border.color: Theme.border
                            clip: true

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        implicitWidth: rTag.implicitWidth + 8
                                        implicitHeight: 15
                                        radius: Theme.radius
                                        color: launcherWindow.activeAccent

                                        Text {
                                            id: rTag
                                            anchors.centerIn: parent
                                            text: "APP-01"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Text {
                                        text: "一覧 // APPLICATIONS"
                                        color: Theme.text
                                        font.family: Theme.cjkFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: launcherWindow.topApps.length + " MATCHES"
                                        color: Theme.muted
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }

                                Repeater {
                                    model: launcherWindow.topApps

                                    delegate: Rectangle {
                                        id: appDelegate
                                        required property var modelData
                                        required property int index
                                        readonly property bool isSelected: index === launcherWindow.selectedIndex
                                        readonly property var runningTl: Launcher.studioOpen ? launcherWindow.findRunningToplevel(modelData) : null

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.preferredHeight: 1
                                        Layout.minimumHeight: 46
                                        radius: Theme.radius
                                        color: isSelected ? Theme.cardAlt : (itemHover.containsMouse ? Theme.card : Theme.bg)
                                        border.width: isSelected ? Theme.borderWidth : 1
                                        border.color: isSelected ? launcherWindow.activeAccent : Theme.border
                                        clip: true

                                        // Running app accent indicator bar
                                        Rectangle {
                                            visible: appDelegate.runningTl !== null
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: 3
                                            color: Theme.success
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 10

                                            // Fixed 24x24 icon wrapper to prevent RowLayout overflow
                                            Item {
                                                Layout.preferredWidth: 24
                                                Layout.preferredHeight: 24
                                                Layout.minimumWidth: 24
                                                Layout.maximumWidth: 24
                                                Layout.minimumHeight: 24
                                                Layout.maximumHeight: 24
                                                Layout.alignment: Qt.AlignVCenter

                                                Image {
                                                    anchors.fill: parent
                                                    source: appDelegate.modelData.icon ? Quickshell.iconPath(appDelegate.modelData.icon, true) : ""
                                                    sourceSize.width: 32
                                                    sourceSize.height: 32
                                                    fillMode: Image.PreserveAspectFit
                                                    asynchronous: true
                                                    visible: status === Image.Ready
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 1

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: appDelegate.modelData.name || ""
                                                    color: Theme.text
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 12
                                                    font.bold: appDelegate.isSelected
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: appDelegate.modelData.genericName || appDelegate.modelData.comment || appDelegate.modelData.id || ""
                                                    color: Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 8
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Rectangle {
                                                visible: appDelegate.runningTl !== null
                                                Layout.alignment: Qt.AlignVCenter
                                                implicitWidth: runLbl.implicitWidth + 8
                                                implicitHeight: 15
                                                radius: Theme.radius
                                                color: Theme.success

                                                Text {
                                                    id: runLbl
                                                    anchors.centerIn: parent
                                                    text: "LIVE"
                                                    color: Theme.contrastOn(parent.color)
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }
                                            }

                                            Text {
                                                visible: appDelegate.isSelected
                                                Layout.alignment: Qt.AlignVCenter
                                                text: "↵"
                                                color: launcherWindow.activeAccent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.bold: true
                                            }
                                        }

                                        MouseArea {
                                            id: itemHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: launcherWindow.selectedIndex = appDelegate.index
                                            onClicked: {
                                                launcherWindow.selectedIndex = appDelegate.index;
                                                launcherWindow.launchSelected(false);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // RIGHT COLUMN: Fixed two-tile layout (APP-02 3 KPIs + Bars, APP-03 Compact Spec Sheet)
                        ColumnLayout {
                            Layout.fillHeight: true
                            Layout.fillWidth: true
                            Layout.preferredWidth: 48
                            spacing: 8

                            // TILE APP-02: 3 KPI Cards + 2 Segmented Progress Bars
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 156
                                Layout.minimumHeight: 156
                                Layout.maximumHeight: 156
                                radius: Theme.radius
                                color: Theme.bg
                                border.width: Theme.borderWidth
                                border.color: launcherWindow.isSelectedLive ? Theme.success : Theme.border
                                clip: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 9
                                    spacing: 7

                                    // Tile header + live/idle status chip
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            implicitWidth: mTag.implicitWidth + 8
                                            implicitHeight: 15
                                            radius: Theme.radius
                                            color: launcherWindow.isSelectedLive ? Theme.success : launcherWindow.activeAccent

                                            Text {
                                                id: mTag
                                                anchors.centerIn: parent
                                                text: "APP-02"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            text: "指標 // METRICS"
                                            color: Theme.text
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Item { Layout.fillWidth: true }

                                        Rectangle {
                                            implicitWidth: livePillTxt.implicitWidth + 10
                                            implicitHeight: 15
                                            radius: Theme.radius
                                            color: launcherWindow.isSelectedLive ? Theme.success : Theme.cardAlt
                                            border.width: 1
                                            border.color: launcherWindow.isSelectedLive ? Theme.success : Theme.border

                                            Text {
                                                id: livePillTxt
                                                anchors.centerIn: parent
                                                text: launcherWindow.isSelectedLive
                                                    ? ("LIVE" + (launcherWindow.inspectData.procs > 0 ? (" · " + launcherWindow.inspectData.procs + "P") : ""))
                                                    : "IDLE"
                                                color: launcherWindow.isSelectedLive ? Theme.contrastOn(parent.color) : Theme.sub
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                                font.bold: true
                                            }
                                        }
                                    }

                                    // Top row: 3 numeric KPI cards (RANK, MEMORY, RUNS)
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        // KPI 1: RANK
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            implicitHeight: 46
                                            radius: Theme.radius
                                            color: Theme.card
                                            border.width: 1
                                            border.color: Theme.border

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 2

                                                Text {
                                                    text: "RANK"
                                                    color: Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.usageStats.rank > 0 ? ("#" + launcherWindow.usageStats.rank) : "--"
                                                    color: launcherWindow.activeAccent
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 14
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        // KPI 2: MEMORY
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1.35
                                            implicitHeight: 46
                                            radius: Theme.radius
                                            color: Theme.card
                                            border.width: 1
                                            border.color: launcherWindow.inspectData.procs > 0 ? Theme.success : Theme.border

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 2

                                                Text {
                                                    text: launcherWindow.inspectData.procs > 0 ? "MEMORY · LIVE" : "MEMORY · AVG"
                                                    color: launcherWindow.inspectData.procs > 0 ? Theme.success : Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.inspectData.procs > 0
                                                        ? (launcherWindow.inspectData.ramMb + " MB")
                                                        : (launcherWindow.selectedMeta.avgRamMb ? ("~" + launcherWindow.selectedMeta.avgRamMb + " MB") : "0 MB")
                                                    color: launcherWindow.inspectData.procs > 0 ? Theme.success : Theme.text
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 14
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        // KPI 3: RUNS
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            implicitHeight: 46
                                            radius: Theme.radius
                                            color: Theme.card
                                            border.width: 1
                                            border.color: Theme.border

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 2

                                                Text {
                                                    text: "RUNS"
                                                    color: Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: String(launcherWindow.selectedUsage)
                                                    color: Theme.text
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 14
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }

                                    // Bottom row: 2 segmented progress bars (USAGE SHARE & FOOTPRINT)
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 6

                                        // Bar 1: USAGE SHARE
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true

                                                Text {
                                                    text: "USAGE SHARE"
                                                    color: Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }

                                                Item { Layout.fillWidth: true }

                                                Text {
                                                    text: launcherWindow.usageStats.sharePct + "% OF " + launcherWindow.usageStats.totalRuns
                                                    color: launcherWindow.activeAccent
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 3

                                                Repeater {
                                                    model: 12
                                                    delegate: Rectangle {
                                                        required property int index
                                                        readonly property int filled: Math.round((launcherWindow.usageStats.sharePct / 100.0) * 12)
                                                        readonly property bool lit: index < (launcherWindow.usageStats.sharePct > 0 ? Math.max(1, filled) : 0)
                                                        Layout.fillWidth: true
                                                        Layout.preferredWidth: 1
                                                        implicitHeight: 9
                                                        radius: Theme.radius
                                                        color: lit ? launcherWindow.activeAccent : Theme.cardAlt
                                                        border.width: 1
                                                        border.color: lit ? launcherWindow.activeAccent : Theme.border
                                                    }
                                                }
                                            }
                                        }

                                        // Bar 2: FOOTPRINT (live RAM/CPU or disk size)
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true

                                                Text {
                                                    text: "FOOTPRINT"
                                                    color: Theme.muted
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }

                                                Item { Layout.fillWidth: true }

                                                Text {
                                                    text: launcherWindow.footprintLabel
                                                    color: launcherWindow.inspectData.procs > 0 ? Theme.success : Theme.sub
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 3

                                                Repeater {
                                                    model: 12
                                                    delegate: Rectangle {
                                                        required property int index
                                                        readonly property int filled: Math.round((launcherWindow.footprintPct / 100.0) * 12)
                                                        readonly property bool lit: index < (launcherWindow.footprintPct > 0 ? Math.max(1, filled) : 0)
                                                        readonly property color barCol: launcherWindow.inspectData.procs > 0 ? Theme.success : Theme.accentSoft
                                                        Layout.fillWidth: true
                                                        Layout.preferredWidth: 1
                                                        implicitHeight: 9
                                                        radius: Theme.radius
                                                        color: lit ? barCol : Theme.cardAlt
                                                        border.width: 1
                                                        border.color: lit ? barCol : Theme.border
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // TILE APP-03: Compact Spec Sheet (without LAST USED)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: Theme.bg
                                border.width: Theme.borderWidth
                                border.color: Theme.border
                                clip: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 9
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            implicitWidth: spTag.implicitWidth + 8
                                            implicitHeight: 15
                                            radius: Theme.radius
                                            color: Theme.text

                                            Text {
                                                id: spTag
                                                anchors.centerIn: parent
                                                text: "APP-03"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            text: "詳細 // SPEC SHEET"
                                            color: Theme.text
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Item { Layout.fillWidth: true }

                                        Rectangle {
                                            implicitWidth: srcChip.implicitWidth + 8
                                            implicitHeight: 15
                                            radius: Theme.radius
                                            color: Theme.cardAlt
                                            border.width: 1
                                            border.color: launcherWindow.activeAccent

                                            Text {
                                                id: srcChip
                                                anchors.centerIn: parent
                                                text: (launcherWindow.inspectData.source || "--")
                                                    + " · "
                                                    + (launcherWindow.selectedApp && launcherWindow.selectedApp.runInTerminal ? "TUI" : "GUI")
                                                color: launcherWindow.activeAccent
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 7
                                                font.bold: true
                                            }
                                        }
                                    }

                                    // Top-aligned spec grid without vertical stretching
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Theme.radius
                                        color: Theme.card
                                        border.width: 1
                                        border.color: Theme.border
                                        clip: true

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 0

                                            GridLayout {
                                                Layout.fillWidth: true
                                                columns: 2
                                                columnSpacing: 10
                                                rowSpacing: 6

                                                Text { text: "CATEGORY"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.inspectData.category || "--"
                                                    color: Theme.text; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true; elide: Text.ElideRight
                                                }

                                                Text { text: "PACKAGE"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.inspectData.pkg + (launcherWindow.inspectData.version ? ("  " + launcherWindow.inspectData.version) : "")
                                                    color: launcherWindow.activeAccent; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true; elide: Text.ElideRight
                                                }

                                                Text { text: "INSTALLED"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.inspectData.installDate + "  //  " + launcherWindow.inspectData.diskSize
                                                    color: Theme.text; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true; elide: Text.ElideRight
                                                }

                                                Text { text: "MEMORY"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.inspectData.procs > 0
                                                        ? (launcherWindow.inspectData.ramMb + " MB LIVE  ·  " + launcherWindow.inspectData.cpuPct + "% CPU")
                                                        : (launcherWindow.selectedMeta.avgRamMb ? ("~" + launcherWindow.selectedMeta.avgRamMb + " MB AVG") : "IDLE (0 MB)")
                                                    color: launcherWindow.inspectData.procs > 0 ? Theme.success : Theme.sub
                                                    font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true; elide: Text.ElideRight
                                                }

                                                Text { text: "AVG TIME"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.inspectData.procs > 0
                                                        ? (launcherWindow.formatDuration(launcherWindow.inspectData.uptimeMins) + " ACTIVE" + (launcherWindow.selectedMeta.avgMins ? ("  //  ~" + launcherWindow.formatDuration(launcherWindow.selectedMeta.avgMins) + " AVG") : ""))
                                                        : (launcherWindow.selectedMeta.avgMins ? ("~" + launcherWindow.formatDuration(launcherWindow.selectedMeta.avgMins) + " / SESSION") : "NO SAMPLES YET")
                                                    color: Theme.text; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true; elide: Text.ElideRight
                                                }

                                                Text { text: "EXEC"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 8; font.bold: true }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: launcherWindow.selectedApp ? launcherWindow.stripFieldCodes(launcherWindow.selectedApp.execString) : "--"
                                                    color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 8; elide: Text.ElideRight
                                                }
                                            }

                                            Item { Layout.fillHeight: true }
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
                            text: "[↑/↓] SELECT   [↵] LAUNCH   [⇧↵] ROOT   [=] CALC   [ESC] CLOSE"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingTight
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: launcherWindow.effectiveRootMode ? "ROOT // PKEXEC" : "APP-01 // FUZZY"
                            color: launcherWindow.activeAccent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }
                }
            }
        }
    }
}
