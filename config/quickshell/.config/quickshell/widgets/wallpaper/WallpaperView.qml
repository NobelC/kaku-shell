import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../services"
import "../common"

// Updated WallpaperView with search (/), favorites (F), Matugen scheme/seed, wall-only, and awww transitions
Item {
    id: root

    property var wallpapers: Wallpaper.cachedWallpapers
    property string searchQuery: ""
    property bool favsOnly: false
    property bool searchActive: false
    property int currentIndex: 0
    property var previewSwatches: [Theme.bg, Theme.cardAlt, Theme.accent, Theme.accentSoft, Theme.highlight]
    property string statusMsg: ""

    readonly property var filteredWallpapers: {
        const list = root.wallpapers || [];
        const q = root.searchQuery.trim().toLowerCase();
        const favOnly = root.favsOnly;
        const favs = Wallpaper.favorites || [];
        if (!q && !favOnly) return list;
        return list.filter(item => {
            if (favOnly && favs.indexOf(item.path) === -1) return false;
            if (q) {
                const hay = (item.name + " " + item.folder).toLowerCase();
                if (hay.indexOf(q) === -1) return false;
            }
            return true;
        });
    }

    readonly property var currentItem: (filteredWallpapers && filteredWallpapers.length > 0 && currentIndex >= 0 && currentIndex < filteredWallpapers.length)
        ? filteredWallpapers[currentIndex]
        : null
    readonly property bool isCurrentActive: currentItem !== null && currentItem.path === LockState.currentWallpaper
    readonly property bool isCurrentFav: currentItem !== null && Wallpaper.isFavorite(currentItem.path)

    readonly property color previewAccent: (previewSwatches && previewSwatches.length >= 3) ? previewSwatches[2] : Theme.accent
    readonly property color previewBg: (previewSwatches && previewSwatches.length >= 1) ? previewSwatches[0] : Theme.bg
    readonly property color previewCard: (previewSwatches && previewSwatches.length >= 2) ? previewSwatches[1] : Theme.cardAlt
    readonly property color previewSoft: (previewSwatches && previewSwatches.length >= 4) ? previewSwatches[3] : Theme.accentSoft
    readonly property color previewHigh: (previewSwatches && previewSwatches.length >= 5) ? previewSwatches[4] : Theme.highlight

    function schemeShortLabel(s) {
        if (s === "scheme-tonal-spot") return "TONAL";
        if (s === "scheme-fidelity") return "FIDELITY";
        if (s === "scheme-content") return "CONTENT";
        if (s === "scheme-monochrome") return "MONO";
        return "VIBRANT";
    }

    function setScheme(scheme) {
        Wallpaper.selectedScheme = scheme;
        if (currentItem && currentItem.path) {
            Wallpaper.savePresetFor(currentItem.path, Wallpaper.selectedScheme, Wallpaper.selectedColorIndex, Wallpaper.selectedTransition);
        }
    }

    function setColorIndex(idx) {
        Wallpaper.selectedColorIndex = idx;
        if (currentItem && currentItem.path) {
            Wallpaper.savePresetFor(currentItem.path, Wallpaper.selectedScheme, Wallpaper.selectedColorIndex, Wallpaper.selectedTransition);
        }
    }

    function setTransition(trans) {
        Wallpaper.selectedTransition = trans;
        if (currentItem && currentItem.path) {
            Wallpaper.savePresetFor(currentItem.path, Wallpaper.selectedScheme, Wallpaper.selectedColorIndex, Wallpaper.selectedTransition);
        }
    }

    function selectIndex(idx) {
        const list = root.filteredWallpapers;
        if (!list || list.length === 0) {
            currentIndex = 0;
            return;
        }
        const len = list.length;
        const wrapped = ((idx % len) + len) % len;
        currentIndex = wrapped;
        thumbList.positionViewAtIndex(wrapped, ListView.Contain);
        if (list[wrapped] && list[wrapped].path) {
            Wallpaper.loadPresetFor(list[wrapped].path);
        }
        paletteDebounce.restart();
    }

    function step(delta) {
        selectIndex(currentIndex + delta);
    }

    function pickRandom() {
        const list = root.filteredWallpapers;
        if (!list || list.length <= 1) return;
        let next = currentIndex;
        for (let tries = 0; tries < 6 && next === currentIndex; tries++) {
            next = Math.floor(Math.random() * list.length);
        }
        selectIndex(next);
        statusMsg = "RANDOM PICK";
    }

    function toggleCurrentFavorite() {
        if (!currentItem || !currentItem.path) return;
        const wasFav = Wallpaper.isFavorite(currentItem.path);
        Wallpaper.toggleFavorite(currentItem.path);
        statusMsg = wasFav ? "REMOVED FAV" : "SAVED FAV";
        if (favsOnly && wasFav) {
            currentIndex = Math.max(0, Math.min(currentIndex, filteredWallpapers.length - 1));
            paletteDebounce.restart();
        }
    }

    function focusSearch() {
        searchActive = true;
        searchInput.forceActiveFocus();
    }

    function clearSearch() {
        searchQuery = "";
        searchActive = false;
        selectIndex(0);
    }

    function applyCurrent() {
        if (!currentItem || !currentItem.path) return;
        Wallpaper.applyWallpaper(currentItem.path);
        Wallpaper.closeStudio();
    }

    function refreshList() {
        // Clear in-memory palette cache on manual sync
        Wallpaper.paletteCache = ({});
        if (!scanProc.running) scanProc.running = true;
    }

    function requestPreviewPalette() {
        if (!currentItem || !currentItem.path) return;
        const path = currentItem.path;
        const scheme = Wallpaper.selectedScheme;
        const idx = Wallpaper.selectedColorIndex;
        const cacheKey = path + "|" + scheme + "|" + idx;

        if (Wallpaper.paletteCache[cacheKey]) {
            previewSwatches = Wallpaper.paletteCache[cacheKey];
            return;
        }

        if (paletteProc.running) paletteProc.running = false;
        paletteProc.targetKey = cacheKey;
        paletteProc.targetPath = path;
        // Mirror set-wallpaper pipeline (.hex + matugen color hex) for active scheme and seed index
        paletteProc.command = [
            "bash", "-c",
            "img=\"$1\"; scheme=\"$2\"; idx=\"$3\"; " +
            "cache_dir=\"${XDG_CACHE_HOME:-$HOME/.cache}/arch-niri/wallpapers\"; mkdir -p \"$cache_dir\"; " +
            "h=\"$(stat -c '%s-%Y-%n' \"$img\" 2>/dev/null | cksum | awk '{print $1}')\"; " +
            "if [ \"$idx\" = \"0\" ]; then hfile=\"$cache_dir/${h}.hex\"; else hfile=\"$cache_dir/${h}-i${idx}.hex\"; fi; " +
            "if [ \"$scheme\" = \"scheme-vibrant\" ] && [ \"$idx\" = \"0\" ]; then cfile=\"$cache_dir/${h}-swatches.json\"; else cfile=\"$cache_dir/${h}-${scheme}-i${idx}-swatches.json\"; fi; " +
            "if [ -s \"$cfile\" ]; then cat \"$cfile\"; exit 0; fi; " +
            "hex=\"\"; [ -s \"$hfile\" ] && hex=\"$(tr -d '[:space:]' < \"$hfile\" 2>/dev/null || true)\"; " +
            "if ! [[ \"$hex\" =~ ^#[0-9a-fA-F]{6}$ ]]; then " +
            "  tmp_s=\"$(mktemp /tmp/wp-sample-XXXXXX.jpg)\"; " +
            "  if python3 -c \"import sys; from PIL import Image; im=Image.open(sys.argv[1]).convert('RGB'); im.thumbnail((256,144), Image.Resampling.LANCZOS); im.save(sys.argv[2], format='JPEG', quality=92)\" \"$img\" \"$tmp_s\" 2>/dev/null; then src=\"$tmp_s\"; else src=\"$img\"; fi; " +
            "  jimg=\"$(matugen image \"$src\" -t \"$scheme\" --source-color-index \"$idx\" --resize-filter nearest --json hex --dry-run 2>/dev/null || true)\"; " +
            "  rm -f \"$tmp_s\"; " +
            "  hex=\"$(printf '%s' \"$jimg\" | jq -r '[.colors.source_color | .. | strings | select(test(\"^#[0-9a-fA-F]{6}$\"))] | first // empty' 2>/dev/null || true)\"; " +
            "  if [[ \"$hex\" =~ ^#[0-9a-fA-F]{6}$ ]]; then printf '%s\\n' \"$hex\" > \"$hfile\"; fi; " +
            "fi; " +
            "if [[ \"$hex\" =~ ^#[0-9a-fA-F]{6}$ ]]; then " +
            "  json=\"$(matugen color hex \"$hex\" -t \"$scheme\" --json hex --dry-run 2>/dev/null || true)\"; " +
            "  if [ -n \"$json\" ]; then " +
            "    out=\"$(printf '%s' \"$json\" | jq -c '[" +
            "      (.colors.surface.default.color // .colors.surface.dark.color // empty)," +
            "      (.colors.surface_container_high.default.color // .colors.surface_container_high.dark.color // empty)," +
            "      (.colors.source_color.default.color // .colors.source_color.dark.color // empty)," +
            "      (.colors.primary.default.color // .colors.primary.dark.color // empty)," +
            "      (.colors.tertiary.default.color // .colors.tertiary.dark.color // empty)" +
            "    ] | select(length == 5 and all(type == \"string\" and startswith(\"#\")))' 2>/dev/null || true)\"; " +
            "    if [ -n \"$out\" ]; then printf '%s' \"$out\" > \"$cfile\"; printf '%s' \"$out\"; fi; " +
            "  fi; " +
            "fi",
            "bash", path, scheme, String(idx)
        ];
        paletteProc.running = true;
    }

    onSearchQueryChanged: {
        currentIndex = 0;
        paletteDebounce.restart();
    }

    onFavsOnlyChanged: {
        currentIndex = 0;
        paletteDebounce.restart();
    }

    Connections {
        target: Wallpaper
        function onSelectedSchemeChanged() { paletteDebounce.restart(); }
        function onSelectedColorIndexChanged() { paletteDebounce.restart(); }
    }

    Component.onCompleted: {
        if (filteredWallpapers.length > 0) {
            const cur = LockState.currentWallpaper;
            const idx = filteredWallpapers.findIndex(w => w.path === cur);
            currentIndex = idx >= 0 ? idx : 0;
            if (filteredWallpapers[currentIndex]) {
                Wallpaper.loadPresetFor(filteredWallpapers[currentIndex].path);
            }
            requestPreviewPalette();
        }
        refreshList();
    }

    Timer {
        id: paletteDebounce
        interval: 60
        repeat: false
        onTriggered: root.requestPreviewPalette()
    }

    // Single-call wallpaper directory scanner with size and folder metadata
    Process {
        id: scanProc
        command: [
            "bash", "-c",
            "mkdir -p \"$1\" && find -L \"$1\" -maxdepth 2 -type f " +
            "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.avif' \\) " +
            "-printf '%s|%p\\n' 2>/dev/null | sort -t'|' -k2,2V",
            "bash", Wallpaper.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const baseDir = Wallpaper.wallpaperDir.replace(/\/+$/, "");
                const lines = this.text.split("\n");
                const list = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const sep = line.indexOf("|");
                    if (sep === -1) continue;
                    const bytes = parseInt(line.slice(0, sep), 10) || 0;
                    const fullPath = line.slice(sep + 1);
                    const name = fullPath.split("/").pop();
                    const rel = fullPath.indexOf(baseDir + "/") === 0 ? fullPath.slice(baseDir.length + 1) : name;
                    const slash = rel.indexOf("/");
                    const folder = slash !== -1 ? rel.slice(0, slash) : "ROOT";
                    const ext = (name.split(".").pop() || "IMG").toUpperCase();
                    const sizeStr = bytes >= 1048576
                        ? ((bytes / 1048576.0).toFixed(1) + " MB")
                        : (Math.max(1, Math.round(bytes / 1024.0)) + " KB");
                    list.push({
                        path: fullPath,
                        name: name,
                        folder: folder.toUpperCase(),
                        ext: ext,
                        size: sizeStr
                    });
                }

                const prevPath = root.currentItem ? root.currentItem.path : LockState.currentWallpaper;
                root.wallpapers = list;
                Wallpaper.cachedWallpapers = list;

                const flist = root.filteredWallpapers;
                if (flist.length > 0) {
                    const idx = flist.findIndex(w => w.path === prevPath);
                    root.currentIndex = idx >= 0 ? idx : 0;
                    thumbList.positionViewAtIndex(root.currentIndex, ListView.Contain);
                    if (flist[root.currentIndex]) {
                        Wallpaper.loadPresetFor(flist[root.currentIndex].path);
                    }
                    root.requestPreviewPalette();
                } else {
                    root.currentIndex = 0;
                }
            }
        }
    }

    Process {
        id: paletteProc
        property string targetKey: ""
        property string targetPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text.trim();
                if (!raw) return;
                try {
                    const arr = JSON.parse(raw);
                    if (Array.isArray(arr) && arr.length === 5 && arr.every(c => typeof c === "string" && c.startsWith("#"))) {
                        const updated = Object.assign({}, Wallpaper.paletteCache);
                        updated[paletteProc.targetKey] = arr;
                        Wallpaper.paletteCache = updated;
                        const activeKey = root.currentItem
                            ? (root.currentItem.path + "|" + Wallpaper.selectedScheme + "|" + Wallpaper.selectedColorIndex)
                            : "";
                        if (activeKey === paletteProc.targetKey) {
                            root.previewSwatches = arr;
                        }
                    }
                } catch (e) {}
            }
        }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Hero Preview (fill) + Search/Favorites Gallery Strip (134px)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 57
            spacing: 8

            // TILE WLP-01: Large Hero Preview + Inline Metadata + Favorite Button
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.isCurrentActive ? root.previewAccent : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: w1Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: root.previewAccent

                            Text {
                                id: w1Tag
                                anchors.centerIn: parent
                                text: "WLP-01"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "照準 // HERO PREVIEW"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        // Favorite toggle pill
                        Rectangle {
                            visible: root.currentItem !== null
                            implicitWidth: favBtnTxt.implicitWidth + 10
                            implicitHeight: 16
                            radius: Theme.radius
                            color: root.isCurrentFav ? Theme.warn : (favBtnMouse.containsMouse ? Theme.cardAlt : Theme.card)
                            border.width: 1
                            border.color: root.isCurrentFav ? Theme.warn : Theme.border

                            Text {
                                id: favBtnTxt
                                anchors.centerIn: parent
                                text: root.isCurrentFav ? "★ FAV" : "☆ FAV [F]"
                                color: root.isCurrentFav ? Theme.contrastOn(parent.color) : Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 7
                                font.bold: true
                            }

                            MouseArea {
                                id: favBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleCurrentFavorite()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_1
                                x: favBtnMouse.pressed ? 2 : (favBtnMouse.containsMouse ? -1 : 0)
                                y: favBtnMouse.pressed ? 2 : (favBtnMouse.containsMouse ? -1 : 0)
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
                                color: favBtnMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}

                        Rectangle {
                            visible: root.isCurrentActive
                            implicitWidth: actLbl.implicitWidth + 8
                            implicitHeight: 16
                            radius: Theme.radius
                            color: root.previewAccent

                            Text {
                                id: actLbl
                                anchors.centerIn: parent
                                text: "ACTIVE"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 7
                                font.bold: true
                            }
                        }

                        Text {
                            text: root.filteredWallpapers.length > 0
                                ? ("[ " + String(root.currentIndex + 1).padStart(2, "0") + " / " + String(root.filteredWallpapers.length).padStart(2, "0") + " ]")
                                : "[ 00 / 00 ]"
                            color: root.previewAccent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    // Framed 16:9 Hero Image
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: Theme.card
                        border.width: 1
                        border.color: Theme.border
                        clip: true

                        Image {
                            id: heroImg
                            anchors.fill: parent
                            anchors.margins: 2
                            source: root.currentItem ? ("file://" + root.currentItem.path) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize.width: 640
                            sourceSize.height: 360
                        }

                        Text {
                            visible: root.filteredWallpapers.length === 0
                            anchors.centerIn: parent
                            text: root.favsOnly
                                ? "NO FAVORITES SAVED — PRESS [F] TO STAR"
                                : (root.searchQuery !== "" ? "NO MATCHES FOR \"" + root.searchQuery.toUpperCase() + "\"" : "NO WALLPAPERS FOUND")
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                        }

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 8
                            kanji: root.isCurrentActive ? "適用" : "壁紙"
                            stampColor: root.previewAccent
                            stampSize: 24
                            vertical: false
                            stampRotation: -4
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onDoubleClicked: root.applyCurrent()
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0) root.step(-1);
                                else if (wheel.angleDelta.y < 0) root.step(1);
                            }
                        }
                    }

                    // Compact inline file metadata line
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: root.currentItem ? root.currentItem.name : "--"
                            color: Theme.text
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: root.currentItem
                                ? (root.currentItem.folder + "  //  " + root.currentItem.ext + "  //  " + root.currentItem.size)
                                : "--"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }
                }
            }

            // TILE WLP-02: Gallery Strip with Inline Search (/) & Favorites Filter
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 134
                Layout.minimumHeight: 134
                Layout.maximumHeight: 134
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.searchActive ? root.previewAccent : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: w2Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.text

                            Text {
                                id: w2Tag
                                anchors.centerIn: parent
                                text: "WLP-02"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        // ALL / FAVS filter chips
                        Rectangle {
                            implicitWidth: allChipTxt.implicitWidth + 10
                            implicitHeight: 17
                            radius: Theme.radius
                            color: !root.favsOnly ? root.previewAccent : Theme.card
                            border.width: 1
                            border.color: !root.favsOnly ? root.previewAccent : Theme.border

                            Text {
                                id: allChipTxt
                                anchors.centerIn: parent
                                text: "ALL (" + root.wallpapers.length + ")"
                                color: !root.favsOnly ? Theme.contrastOn(parent.color) : Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 7
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.favsOnly = false
                            }
                        }

                        Rectangle {
                            implicitWidth: favChipTxt.implicitWidth + 10
                            implicitHeight: 17
                            radius: Theme.radius
                            color: root.favsOnly ? Theme.warn : Theme.card
                            border.width: 1
                            border.color: root.favsOnly ? Theme.warn : Theme.border

                            Text {
                                id: favChipTxt
                                anchors.centerIn: parent
                                text: "★ FAVS (" + Wallpaper.favorites.length + ")"
                                color: root.favsOnly ? Theme.contrastOn(parent.color) : Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 7
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.favsOnly = !root.favsOnly
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Compact inline search box triggered by /
                        Rectangle {
                            Layout.preferredWidth: 164
                            implicitHeight: 18
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: root.searchActive ? root.previewAccent : Theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 5
                                anchors.rightMargin: 4
                                spacing: 4

                                Text {
                                    text: "/"
                                    color: root.searchActive ? root.previewAccent : Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }

                                TextInput {
                                    id: searchInput
                                    Layout.fillWidth: true
                                    color: Theme.text
                                    selectionColor: root.previewAccent
                                    selectedTextColor: Theme.bg
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                    clip: true
                                    text: root.searchQuery
                                    onTextEdited: root.searchQuery = text
                                    onActiveFocusChanged: root.searchActive = activeFocus

                                    Text {
                                        visible: !searchInput.text && !searchInput.activeFocus
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "FILTER..."
                                        color: Theme.muted
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    Keys.onEscapePressed: {
                                        if (root.searchQuery !== "") {
                                            root.clearSearch();
                                        } else {
                                            searchInput.focus = false;
                                        }
                                    }
                                    Keys.onReturnPressed: {
                                        searchInput.focus = false;
                                        root.applyCurrent();
                                    }
                                }

                                Text {
                                    visible: root.searchQuery !== ""
                                    text: "✕"
                                    color: Theme.sub
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.clearSearch()
                                    }
                                }
                            }
                        }
                    }

                    ListView {
                        id: thumbList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        orientation: ListView.Horizontal
                        spacing: 7
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.filteredWallpapers

                        delegate: Rectangle {
                            id: tCard
                            required property var modelData
                            required property int index
                            readonly property bool sel: index === root.currentIndex
                            readonly property bool isAct: modelData.path === LockState.currentWallpaper
                            readonly property bool isFav: Wallpaper.favorites.indexOf(modelData.path) !== -1

                            width: 136
                            height: thumbList.height
                            radius: Theme.radius
                            color: Theme.card
                            border.width: sel ? Theme.borderWidth : 1
                            border.color: sel ? root.previewAccent : (isAct ? Theme.text : Theme.border)
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: tCard.sel ? 2 : 1
                                source: "file://" + tCard.modelData.path
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                sourceSize.width: 220
                                sourceSize.height: 124
                            }

                            // Active indicator bar at top
                            Rectangle {
                                visible: tCard.isAct
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 3
                                color: Theme.accent
                            }

                            // Favorite star badge
                            Rectangle {
                                visible: tCard.isFav
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 3
                                implicitWidth: 14
                                implicitHeight: 14
                                radius: Theme.radius
                                color: Theme.warn

                                Text {
                                    anchors.centerIn: parent
                                    text: "★"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            // Index badge
                            Rectangle {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.margins: 3
                                implicitWidth: idxTxt.implicitWidth + 6
                                implicitHeight: 13
                                radius: Theme.radius
                                color: tCard.sel ? root.previewAccent : Qt.rgba(0, 0, 0, 0.72)

                                Text {
                                    id: idxTxt
                                    anchors.centerIn: parent
                                    text: String(tCard.index + 1).padStart(2, "0")
                                    color: tCard.sel ? Theme.contrastOn(parent.color) : Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectIndex(tCard.index)
                                onDoubleClicked: {
                                    root.selectIndex(tCard.index);
                                    root.applyCurrent();
                                }
                                onWheel: wheel => {
                                    if (wheel.angleDelta.y > 0) root.step(-1);
                                    else if (wheel.angleDelta.y < 0) root.step(1);
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Palette Preview (156px) + Engine Options (148px) + Apply & Tools (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 43
            spacing: 8

            // TILE WLP-03: Matugen 5-Swatch + Live Mini UI Preview Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 156
                Layout.maximumHeight: 156
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: w3Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Wallpaper.themeSync ? root.previewAccent : Theme.muted

                            Text {
                                id: w3Tag
                                anchors.centerIn: parent
                                text: "WLP-03"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "配色 // PALETTE PREVIEW"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: Wallpaper.themeSync
                                ? (root.schemeShortLabel(Wallpaper.selectedScheme) + " · #" + Wallpaper.selectedColorIndex)
                                : "WALL ONLY"
                            color: Wallpaper.themeSync ? root.previewAccent : Theme.warn
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    // 5 equal-width extracted color swatches
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        opacity: Wallpaper.themeSync ? 1.0 : 0.4

                        Repeater {
                            model: root.previewSwatches
                            delegate: ColumnLayout {
                                required property color modelData
                                required property int index
                                readonly property var labels: ["BG", "CARD", "ACNT", "SOFT", "HIGH"]
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.minimumWidth: 0
                                spacing: 2

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: modelData
                                    border.width: 1
                                    border.color: Theme.text

                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: labels[index] || ""
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }
                        }
                    }

                    // Live mini UI contrast mockup rendered with the extracted Matugen palette
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        opacity: Wallpaper.themeSync ? 1.0 : 0.4
                        color: root.previewBg
                        border.width: 2
                        border.color: root.previewAccent

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 7

                            Rectangle {
                                Layout.preferredWidth: 50
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: root.previewAccent

                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "THEME"
                                    color: root.previewBg
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 14
                                    radius: Theme.radius
                                    color: root.previewCard

                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 6
                                        text: String(root.previewAccent).toUpperCase() + " // LIVE CONTRAST"
                                        color: root.previewSoft
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        implicitHeight: 8
                                        color: root.previewAccent
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        implicitHeight: 8
                                        color: root.previewSoft
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        implicitHeight: 8
                                        color: root.previewHigh
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE WLP-04: Matugen Scheme, Seed Index (0-3), Theme Sync & awww Transition
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 170
                Layout.minimumHeight: 170
                Layout.maximumHeight: 170
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: w4Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.text

                            Text {
                                id: w4Tag
                                anchors.centerIn: parent
                                text: "WLP-04"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "制御 // ENGINE OPTIONS"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        // Theme Sync / Wall Only toggle chip
                        Rectangle {
                            implicitWidth: syncModeTxt.implicitWidth + 10
                            implicitHeight: 16
                            radius: Theme.radius
                            color: Wallpaper.themeSync ? root.previewAccent : Theme.warn

                            Text {
                                id: syncModeTxt
                                anchors.centerIn: parent
                                text: Wallpaper.themeSync ? "THEME SYNC" : "WALL ONLY"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 7
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Wallpaper.themeSync = !Wallpaper.themeSync
                            }
                        }
                    }

                    // Row 1: Matugen scheme selector
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        opacity: Wallpaper.themeSync ? 1.0 : 0.45

                        Text {
                            text: "MATUGEN SCHEME"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 7
                            font.bold: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "scheme-vibrant",    lbl: "VIB"   },
                                    { id: "scheme-tonal-spot", lbl: "TONAL" },
                                    { id: "scheme-fidelity",   lbl: "FIDEL" },
                                    { id: "scheme-content",    lbl: "CONT"  },
                                    { id: "scheme-monochrome", lbl: "MONO"  }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: Wallpaper.selectedScheme === modelData.id
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    implicitHeight: 20
                                    radius: Theme.radius
                                    color: active ? root.previewAccent : (schMouse.containsMouse ? Theme.cardAlt : Theme.card)
                                    border.width: 1
                                    border.color: active ? root.previewAccent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.lbl
                                        color: active ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: schMouse
                                        anchors.fill: parent
                                        enabled: Wallpaper.themeSync
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.setScheme(modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    // Row 2: Source color index (0..3)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        opacity: Wallpaper.themeSync ? 1.0 : 0.45

                        Text {
                            text: "SEED [1-4]"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 7
                            font.bold: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: 4
                                delegate: Rectangle {
                                    required property int index
                                    readonly property bool active: Wallpaper.selectedColorIndex === index
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    implicitHeight: 20
                                    radius: Theme.radius
                                    color: active ? root.previewAccent : (idxMouse.containsMouse ? Theme.cardAlt : Theme.card)
                                    border.width: 1
                                    border.color: active ? root.previewAccent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: "#" + index
                                        color: active ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: idxMouse
                                        anchors.fill: parent
                                        enabled: Wallpaper.themeSync
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.setColorIndex(index)
                                    }
                                }
                            }
                        }
                    }
                    // Target output selector: ALL displays or FOCUSED output
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "OUTPUT"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 7
                            font.bold: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "all",     lbl: "ALL"     },
                                    { id: "focused", lbl: "FOCUSED" }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: Wallpaper.outputTarget === modelData.id
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    implicitHeight: 19
                                    radius: Theme.radius
                                    color: active ? root.previewAccent : (outMouse.containsMouse ? Theme.cardAlt : Theme.card)
                                    border.width: 1
                                    border.color: active ? root.previewAccent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.lbl
                                        color: active ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: outMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Wallpaper.outputTarget = modelData.id
                                    }
                                }
                            }
                        }
                    }

                    // Row 3: awww transition mode
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            text: "AWWW TRANSITION"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 7
                            font.bold: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "wipe",  lbl: "WIPE"  },
                                    { id: "wave",  lbl: "WAVE"  },
                                    { id: "outer", lbl: "OUTER" },
                                    { id: "none",  lbl: "NONE"  }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: Wallpaper.selectedTransition === modelData.id
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    implicitHeight: 20
                                    radius: Theme.radius
                                    color: active ? Theme.text : (trMouse.containsMouse ? Theme.cardAlt : Theme.card)
                                    border.width: 1
                                    border.color: active ? Theme.text : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.lbl
                                        color: active ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: trMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.setTransition(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE WLP-05: Apply Action & Quick Tools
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
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: w5Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.accent

                            Text {
                                id: w5Tag
                                anchors.centerIn: parent
                                text: "WLP-05"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "操作 // APPLY & TOOLS"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            visible: root.statusMsg !== ""
                            text: root.statusMsg
                            color: root.previewAccent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    // Primary apply button tinted with preview accent
                    Rectangle {
                        id: surfBg_1
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        opacity: root.currentItem ? 1.0 : 0.45
                        color: applyBtnMouse.containsMouse ? Theme.text : root.previewAccent
                        border.width: Theme.borderWidth
                        border.color: Theme.text

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Wallpaper.themeSync ? "APPLY WALLPAPER [↵]" : "APPLY WALL ONLY [↵]"
                                color: Theme.contrastOn(surfBg_1.color)
                                font.family: Theme.industrialFont || Theme.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: 13
                                font.letterSpacing: Theme.trackingWide
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "AWWW " + Wallpaper.selectedTransition.toUpperCase()
                                    + ("  ·  " + Wallpaper.outputTarget.toUpperCase()) + (Wallpaper.themeSync ? ("  ·  " + root.schemeShortLabel(Wallpaper.selectedScheme) + " #" + Wallpaper.selectedColorIndex) : "  ·  KEEP THEME")
                                color: Theme.contrastOn(surfBg_1.color)
                                opacity: 0.85
                                font.family: Theme.codeTagFont
                                font.pixelSize: 7
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: applyBtnMouse
                            anchors.fill: parent
                            enabled: root.currentItem !== null
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.applyCurrent()
                        }
                    
                        // Tactile lift on hover and press
                        transform: Translate {
                            id: tactileTx_2
                            x: applyBtnMouse.pressed ? 2 : (applyBtnMouse.containsMouse ? -1 : 0)
                            y: applyBtnMouse.pressed ? 2 : (applyBtnMouse.containsMouse ? -1 : 0)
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
                            color: applyBtnMouse.containsMouse ? Theme.accent : Theme.border
                            opacity: 0.7
                            Behavior on color { ColorAnimation { duration: 60 } }
                        }
}

                    // Secondary quick actions row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 24
                            radius: Theme.radius
                            color: rndMouse.containsMouse ? root.previewAccent : Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: "RANDOM [R]"
                                color: rndMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: rndMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pickRandom()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_3
                                x: rndMouse.pressed ? 2 : (rndMouse.containsMouse ? -1 : 0)
                                y: rndMouse.pressed ? 2 : (rndMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_3.x
                                y: 2 - tactileTx_3.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: rndMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 24
                            radius: Theme.radius
                            color: dirMouse.containsMouse ? Theme.accent : Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: "OPEN DIR"
                                color: dirMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: dirMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Wallpaper.closeStudio();
                                    Quickshell.execDetached(["xdg-open", Wallpaper.wallpaperDir]);
                                }
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_4
                                x: dirMouse.pressed ? 2 : (dirMouse.containsMouse ? -1 : 0)
                                y: dirMouse.pressed ? 2 : (dirMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_4.x
                                y: 2 - tactileTx_4.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: dirMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}

                        Rectangle {
                            implicitWidth: 56
                            implicitHeight: 24
                            radius: Theme.radius
                            color: refWMouse.containsMouse ? Theme.accent : Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: "SYNC"
                                color: refWMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: refWMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.refreshList();
                                    root.statusMsg = "LIST SYNCED";
                                }
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_5
                                x: refWMouse.pressed ? 2 : (refWMouse.containsMouse ? -1 : 0)
                                y: refWMouse.pressed ? 2 : (refWMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_5.x
                                y: 2 - tactileTx_5.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: refWMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}
                    }
                }
            }
        }
    }
}
