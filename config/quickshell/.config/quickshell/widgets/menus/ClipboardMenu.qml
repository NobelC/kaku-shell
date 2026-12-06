import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services"
import "../common"

// Upgraded ClipboardMenu to unified StudioShutter modal console with inspector pane
PanelWindow {
    id: studioWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: true
    exclusionMode: ExclusionMode.Ignore
    mask: isOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-clipboard-studio"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property bool isOpen: Niri.activeBarMenu === "clipboard"
    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real panelWidth: width > 0 ? Math.min(860, Math.max(600, width - 80)) : 860
    readonly property real panelHeight: height > 0 ? Math.min(520, Math.max(400, height - 96)) : 520

    property var allEntries: []
    property string searchText: ""
    property string typeFilter: "all" // "all" | "txt" | "img"
    property int selectedIndex: 0
    property string fullPreviewText: ""
    property string previewLoadedId: ""
    property bool wipeArmed: false

    readonly property var filteredEntries: {
        const q = searchText.trim().toLowerCase();
        return allEntries.filter(item => {
            if (typeFilter === "txt" && item.isImage) return false;
            if (typeFilter === "img" && !item.isImage) return false;
            if (q === "") return true;
            return item.preview.toLowerCase().indexOf(q) !== -1
                || (item.isImage && ("image imagen img png jpg".indexOf(q) !== -1));
        });
    }

    readonly property var currentEntry: (selectedIndex >= 0 && selectedIndex < filteredEntries.length)
        ? filteredEntries[selectedIndex]
        : null

    onFilteredEntriesChanged: {
        if (selectedIndex >= filteredEntries.length) {
            selectedIndex = Math.max(0, filteredEntries.length - 1);
        }
        schedulePreviewLoad();
    }

    onSelectedIndexChanged: schedulePreviewLoad()

    function cycleFilter() {
        if (typeFilter === "all") typeFilter = "txt";
        else if (typeFilter === "txt") typeFilter = "img";
        else typeFilter = "all";
        selectedIndex = 0;
    }

    function schedulePreviewLoad() {
        const entry = currentEntry;
        if (!entry || entry.isImage) {
            previewDebounce.stop();
            fullPreviewText = "";
            previewLoadedId = "";
            return;
        }
        if (entry.id === previewLoadedId) return;
        fullPreviewText = entry.preview;
        previewDebounce.restart();
    }

    function refresh() {
        if (!listProc.running) {
            listProc.running = true;
        }
    }

    function copyItem(item) {
        if (!item) return;
        const targetId = String(item.id);
        Niri.closeBarMenu();

        // Wait for overlay focus release so Wayland accepts wl-copy ownership
        Quickshell.execDetached([
            "bash", "-c",
            "sleep 0.1; line=$(cliphist list | awk -F'\\t' -v id=\"$1\" '$1==id {print; exit}'); " +
            "[ -z \"$line\" ] && exit 1; " +
            "printf '%s\\n' \"$line\" | cliphist decode | wl-copy",
            "bash", targetId
        ]);
    }

    function deleteItem(item) {
        if (!item) return;
        if (item.id === previewLoadedId) {
            previewLoadedId = "";
            fullPreviewText = "";
        }
        deleteProc.command = [
            "bash", "-c",
            "cliphist list | awk -F'\\t' -v id=\"$1\" '$1==id {print; exit}' | cliphist delete; rm -f \"/tmp/qs-cliphist-thumbs/$1.img\"",
            "bash", String(item.id)
        ];
        deleteProc.running = true;
    }

    function triggerWipe() {
        if (!wipeArmed) {
            wipeArmed = true;
            wipeDisarmTimer.restart();
            return;
        }
        wipeDisarmTimer.stop();
        wipeArmed = false;
        wipeProc.running = true;
    }

    Component.onCompleted: {
        if (studioWindow.isOpen) {
            refresh();
            Qt.callLater(function() { searchInput.forceActiveFocus(); });
        }
    }

    onIsOpenChanged: {
        if (studioWindow.isOpen) {
            searchText = "";
            typeFilter = "all";
            selectedIndex = 0;
            wipeArmed = false;
            previewLoadedId = "";
            fullPreviewText = "";
            refresh();
            Qt.callLater(function() { searchInput.forceActiveFocus(); });
        } else {
            wipeDisarmTimer.stop();
            wipeArmed = false;
            previewDebounce.stop();
        }
    }

    Timer {
        id: wipeDisarmTimer
        interval: 3000
        repeat: false
        onTriggered: studioWindow.wipeArmed = false
    }

    Timer {
        id: previewDebounce
        interval: 90
        repeat: false
        onTriggered: {
            const entry = studioWindow.currentEntry;
            if (!entry || entry.isImage) return;
            previewProc.targetId = String(entry.id);
            previewProc.command = [
                "bash", "-c",
                "cliphist list | awk -F'\\t' -v id=\"$1\" '$1==id {print; exit}' | cliphist decode | head -c 8192",
                "bash", String(entry.id)
            ];
            previewProc.running = true;
        }
    }

    Process {
        id: listProc
        command: [
            "bash", "-c",
            "THUMBS=/tmp/qs-cliphist-thumbs; mkdir -p \"$THUMBS\"; " +
            "cliphist list | head -n 60 | while IFS= read -r line; do " +
            "  id=\"${line%%$'\\t'*}\"; rest=\"${line#*$'\\t'}\"; " +
            "  if [[ \"$rest\" == '[[ binary data '* ]]; then " +
            "    out=\"$THUMBS/${id}.img\"; " +
            "    [ -s \"$out\" ] || printf '%s\\n' \"$line\" | cliphist decode > \"$out\" 2>/dev/null; " +
            "    printf '%s\\tIMG\\t%s\\t%s\\n' \"$id\" \"$out\" \"$rest\"; " +
            "  else " +
            "    printf '%s\\tTXT\\t\\t%s\\n' \"$id\" \"$rest\"; " +
            "  fi; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const parsed = [];
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i];
                    if (!l) continue;
                    const p1 = l.indexOf("\t");
                    if (p1 < 0) continue;
                    const p2 = l.indexOf("\t", p1 + 1);
                    if (p2 < 0) continue;
                    const p3 = l.indexOf("\t", p2 + 1);
                    if (p3 < 0) continue;

                    const id = l.slice(0, p1);
                    const kind = l.slice(p1 + 1, p2);
                    const thumb = l.slice(p2 + 1, p3);
                    const preview = l.slice(p3 + 1);

                    parsed.push({
                        id: id,
                        isImage: kind === "IMG",
                        thumb: thumb,
                        preview: preview
                    });
                }
                studioWindow.allEntries = parsed;
                studioWindow.schedulePreviewLoad();
            }
        }
    }

    Process {
        id: previewProc
        property string targetId: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (studioWindow.currentEntry && String(studioWindow.currentEntry.id) === previewProc.targetId) {
                    studioWindow.previewLoadedId = previewProc.targetId;
                    studioWindow.fullPreviewText = text;
                }
            }
        }
    }

    Process {
        id: deleteProc
        onExited: studioWindow.refresh()
    }

    Process {
        id: wipeProc
        command: ["bash", "-c", "cliphist wipe && rm -rf /tmp/qs-cliphist-thumbs"]
        onExited: {
            studioWindow.allEntries = [];
            studioWindow.selectedIndex = 0;
            studioWindow.fullPreviewText = "";
            studioWindow.previewLoadedId = "";
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: studioWindow.isOpen

        Keys.onEscapePressed: {
            Niri.closeBarMenu();
        }

        StudioShutter {
            isOpen: studioWindow.isOpen
            panelWidth: studioWindow.panelWidth
            panelHeight: studioWindow.panelHeight
            shadowSize: studioWindow.shadowSize
            accentColor: Theme.accent
            onDismissRequested: Niri.closeBarMenu()

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Flush top header banner matching AudioStudio / MediaMenu
                Rectangle {
                    id: headerBg
                    Layout.fillWidth: true
                    implicitHeight: 44
                    color: Theme.accent

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            implicitWidth: codeLbl.implicitWidth + 12
                            implicitHeight: 22
                            radius: Theme.radius
                            color: Theme.bg

                            Text {
                                id: codeLbl
                                anchors.centerIn: parent
                                text: "CLP-01"
                                color: Theme.accent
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
                                text: "履歴 // CLIPBOARD CONSOLE"
                                color: Theme.contrastOn(headerBg.color)
                                font.family: Theme.cjkFont
                                font.pixelSize: 13
                                font.bold: true
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: Theme.trackingWide
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "[ " + String(studioWindow.filteredEntries.length).padStart(2, "0") + " / "
                                    + String(studioWindow.allEntries.length).padStart(2, "0") + " ] ENTRIES // CLIPHIST + WL-COPY"
                                color: Theme.contrastOn(headerBg.color)
                                opacity: 0.85
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                                elide: Text.ElideRight
                            }
                        }

                        // Two-click confirmed WIPE button
                        Rectangle {
                            id: wipeBtn
                            visible: studioWindow.allEntries.length > 0
                            implicitWidth: wipeTxt.implicitWidth + 14
                            implicitHeight: 24
                            radius: Theme.radius
                            color: (studioWindow.wipeArmed || wipeArea.containsMouse) ? Theme.warn : Theme.bg
                            border.width: 1
                            border.color: (studioWindow.wipeArmed || wipeArea.containsMouse) ? Theme.warn : Theme.bg

                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            Text {
                                id: wipeTxt
                                anchors.centerIn: parent
                                text: studioWindow.wipeArmed ? "CONFIRM WIPE?" : "WIPE ALL"
                                color: (studioWindow.wipeArmed || wipeArea.containsMouse)
                                    ? Theme.contrastOn(wipeBtn.color)
                                    : Theme.warn
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingNormal
                            }

                            MouseArea {
                                id: wipeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: studioWindow.triggerWipe()
                            }
                        }

                        Rectangle {
                            implicitWidth: kanjiTag.implicitWidth + 12
                            implicitHeight: 24
                            radius: Theme.radius
                            color: Theme.bg

                            Text {
                                id: kanjiTag
                                anchors.centerIn: parent
                                text: "履歴"
                                color: Theme.accent
                                font.family: Theme.cjkFont
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        Rectangle {
                            id: closeBtn
                            width: 26
                            height: 26
                            radius: Theme.radius
                            color: closeHover.containsMouse ? Theme.text : Theme.bg
                            border.width: 1
                            border.color: Theme.bg

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: Theme.contrastOn(closeBtn.color)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: closeHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Niri.closeBarMenu()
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

                // Main workspace body
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.bg

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        // Search bar + segmented type filter
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                id: searchBox
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: searchInput.activeFocus ? Theme.accent : Theme.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        text: "❯"
                                        color: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.bold: true
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        color: Theme.contrastOn(searchBox.color)
                                        selectionColor: Theme.accent
                                        selectedTextColor: Theme.contrastOn(Theme.accent)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        clip: true

                                        text: studioWindow.searchText
                                        onTextChanged: {
                                            studioWindow.searchText = text;
                                            studioWindow.selectedIndex = 0;
                                        }

                                        Text {
                                            anchors.fill: parent
                                            verticalAlignment: Text.AlignVCenter
                                            text: "FILTER HISTORY..."
                                            color: Theme.contrastOn(searchBox.color)
                                            opacity: 0.45
                                            font: searchInput.font
                                            visible: searchInput.text.length === 0
                                        }

                                        Keys.onEscapePressed: Niri.closeBarMenu()

                                        Keys.onTabPressed: event => {
                                            studioWindow.cycleFilter();
                                            event.accepted = true;
                                        }

                                        Keys.onUpPressed: {
                                            if (studioWindow.filteredEntries.length > 0) {
                                                studioWindow.selectedIndex = (studioWindow.selectedIndex - 1 + studioWindow.filteredEntries.length) % studioWindow.filteredEntries.length;
                                                clipList.positionViewAtIndex(studioWindow.selectedIndex, ListView.Contain);
                                            }
                                        }

                                        Keys.onDownPressed: {
                                            if (studioWindow.filteredEntries.length > 0) {
                                                studioWindow.selectedIndex = (studioWindow.selectedIndex + 1) % studioWindow.filteredEntries.length;
                                                clipList.positionViewAtIndex(studioWindow.selectedIndex, ListView.Contain);
                                            }
                                        }

                                        Keys.onReturnPressed: {
                                            if (studioWindow.currentEntry)
                                                studioWindow.copyItem(studioWindow.currentEntry);
                                        }
                                        Keys.onEnterPressed: {
                                            if (studioWindow.currentEntry)
                                                studioWindow.copyItem(studioWindow.currentEntry);
                                        }

                                        Keys.onPressed: event => {
                                            if (event.key === Qt.Key_Delete && (searchInput.text.length === 0 || (event.modifiers & Qt.ShiftModifier))) {
                                                if (studioWindow.currentEntry) {
                                                    studioWindow.deleteItem(studioWindow.currentEntry);
                                                    event.accepted = true;
                                                }
                                            }
                                        }
                                    }

                                    // Clear query button
                                    Rectangle {
                                        visible: studioWindow.searchText.length > 0
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        radius: Theme.radius
                                        color: clrHover.containsMouse ? Theme.accent : Theme.cardAlt

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✕"
                                            color: Theme.contrastOn(parent.color)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: clrHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                studioWindow.searchText = "";
                                                searchInput.forceActiveFocus();
                                            }
                                        }
                                    }
                                }
                            }

                            // Segmented type filter pills
                            Rectangle {
                                Layout.preferredHeight: 34
                                implicitWidth: filterRow.implicitWidth + 8
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: Theme.border

                                Row {
                                    id: filterRow
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Repeater {
                                        model: [
                                            { id: "all", label: "ALL" },
                                            { id: "txt", label: "TXT" },
                                            { id: "img", label: "IMG" }
                                        ]

                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool sel: studioWindow.typeFilter === modelData.id

                                            implicitWidth: fLbl.implicitWidth + 14
                                            height: 24
                                            radius: Theme.radius
                                            color: sel ? Theme.accent : (fHover.containsMouse ? Theme.cardAlt : "transparent")

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            Text {
                                                id: fLbl
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                color: sel
                                                    ? Theme.contrastOn(Theme.accent)
                                                    : (fHover.containsMouse ? Theme.contrastOn(Theme.cardAlt) : Theme.sub)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: Theme.trackingNormal
                                            }

                                            MouseArea {
                                                id: fHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    studioWindow.typeFilter = modelData.id;
                                                    studioWindow.selectedIndex = 0;
                                                    searchInput.forceActiveFocus();
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Two-column split: History list + Inspector preview
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10

                            // Left panel: History list
                            Rectangle {
                                id: listCard
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 460
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: Theme.border

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            implicitWidth: histCode.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text

                                            Text {
                                                id: histCode
                                                anchors.centerIn: parent
                                                text: "CLP-01"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "一覧 // HISTORY"
                                            color: Theme.contrastOn(listCard.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Text {
                                            text: "[ " + String(studioWindow.filteredEntries.length).padStart(2, "0") + " ]"
                                            color: Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 1
                                        color: Theme.border
                                    }

                                    // Empty state
                                    Item {
                                        visible: studioWindow.filteredEntries.length === 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 6

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: "󰅌"
                                                color: Theme.accent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 26
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: studioWindow.searchText.length > 0
                                                    ? "CLP-01 // 一致なし // NO MATCHES"
                                                    : "CLP-01 // 履歴なし // CLIPBOARD EMPTY"
                                                color: Theme.contrastOn(listCard.color)
                                                font.family: Theme.cjkFont
                                                font.pixelSize: 11
                                                font.bold: true
                                                font.letterSpacing: Theme.trackingWide
                                            }
                                        }
                                    }

                                    ListView {
                                        id: clipList
                                        visible: studioWindow.filteredEntries.length > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        spacing: 5
                                        boundsBehavior: Flickable.StopAtBounds
                                        model: studioWindow.filteredEntries

                                        delegate: Rectangle {
                                            id: clipRow
                                            required property var modelData
                                            required property int index

                                            readonly property bool isSelected: index === studioWindow.selectedIndex

                                            width: clipList.width
                                            height: modelData.isImage ? 58 : 38
                                            radius: Theme.radius
                                            color: isSelected
                                                ? Theme.accent
                                                : (rowHover.containsMouse ? Theme.cardAlt : Theme.bg)
                                            border.width: 1
                                            border.color: isSelected
                                                ? Theme.text
                                                : (rowHover.containsMouse ? Theme.accentSoft : Theme.border)

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            MouseArea {
                                                id: rowHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: studioWindow.selectedIndex = clipRow.index
                                                onClicked: studioWindow.copyItem(clipRow.modelData)
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                Text {
                                                    Layout.preferredWidth: 18
                                                    text: String(clipRow.index + 1).padStart(2, "0")
                                                    color: Theme.contrastOn(clipRow.color)
                                                    opacity: clipRow.isSelected ? 0.9 : 0.65
                                                    font.family: Theme.codeTagFont
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                }

                                                // Image thumbnail
                                                Rectangle {
                                                    visible: clipRow.modelData.isImage
                                                    Layout.preferredWidth: 64
                                                    Layout.preferredHeight: 44
                                                    radius: Theme.radius
                                                    color: Theme.bg
                                                    border.width: 1
                                                    border.color: clipRow.isSelected ? Theme.contrastOn(clipRow.color) : Theme.border
                                                    clip: true

                                                    Image {
                                                        anchors.fill: parent
                                                        anchors.margins: 1
                                                        source: clipRow.modelData.isImage && clipRow.modelData.thumb !== ""
                                                            ? ("file://" + clipRow.modelData.thumb)
                                                            : ""
                                                        fillMode: Image.PreserveAspectCrop
                                                        asynchronous: true
                                                        cache: true
                                                        sourceSize.width: 128
                                                        sourceSize.height: 88
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: clipRow.modelData.isImage ? "CLP-01 // 画像 // BITMAP" : clipRow.modelData.preview
                                                        color: Theme.contrastOn(clipRow.color)
                                                        font.family: Theme.codeTagFont
                                                        font.pixelSize: Theme.codeTagSize
                                                        font.bold: clipRow.isSelected || clipRow.modelData.isImage
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        visible: clipRow.modelData.isImage
                                                        Layout.fillWidth: true
                                                        text: clipRow.modelData.preview.replace("[[ binary data ", "").replace(" ]]", "").toUpperCase()
                                                        color: Theme.contrastOn(clipRow.color)
                                                        opacity: 0.78
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 8
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                // Delete entry button
                                                Rectangle {
                                                    Layout.preferredWidth: 22
                                                    Layout.preferredHeight: 22
                                                    radius: Theme.radius
                                                    color: delArea.containsMouse ? Theme.warn : Theme.card
                                                    border.width: 1
                                                    border.color: delArea.containsMouse ? Theme.warn : Theme.border

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "✕"
                                                        color: Theme.contrastOn(parent.color)
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                    }

                                                    MouseArea {
                                                        id: delArea
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: mouse => {
                                                            mouse.accepted = true;
                                                            studioWindow.deleteItem(clipRow.modelData);
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Right panel: Live inspector preview
                            Rectangle {
                                id: inspectorCard
                                Layout.preferredWidth: 320
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: Theme.card
                                border.width: Theme.borderWidth
                                border.color: Theme.border

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            implicitWidth: inspCode.implicitWidth + 8
                                            implicitHeight: 16
                                            radius: Theme.radius
                                            color: Theme.text

                                            Text {
                                                id: inspCode
                                                anchors.centerIn: parent
                                                text: "CLP-02"
                                                color: Theme.contrastOn(parent.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "詳細 // INSPECTOR"
                                            color: Theme.contrastOn(inspectorCard.color)
                                            font.family: Theme.cjkFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        Text {
                                            visible: studioWindow.currentEntry !== null
                                            text: studioWindow.currentEntry
                                                ? (studioWindow.currentEntry.isImage ? "IMG" : (studioWindow.fullPreviewText.length + " CHR"))
                                                : ""
                                            color: Theme.accent
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 1
                                        color: Theme.border
                                    }

                                    // Preview surface
                                    Rectangle {
                                        id: previewSurface
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Theme.radius
                                        color: Theme.bg
                                        border.width: 1
                                        border.color: Theme.border
                                        clip: true

                                        Text {
                                            visible: studioWindow.currentEntry === null
                                            anchors.centerIn: parent
                                            text: "SELECT AN ENTRY"
                                            color: Theme.sub
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 9
                                            font.bold: true
                                            font.letterSpacing: Theme.trackingWide
                                        }

                                        // Full image preview
                                        Image {
                                            visible: studioWindow.currentEntry !== null && studioWindow.currentEntry.isImage
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            source: (studioWindow.currentEntry && studioWindow.currentEntry.isImage && studioWindow.currentEntry.thumb !== "")
                                                ? ("file://" + studioWindow.currentEntry.thumb)
                                                : ""
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            cache: true
                                        }

                                        // Full multiline text preview
                                        Flickable {
                                            visible: studioWindow.currentEntry !== null && !studioWindow.currentEntry.isImage
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            contentWidth: width
                                            contentHeight: previewTxt.implicitHeight
                                            clip: true
                                            boundsBehavior: Flickable.StopAtBounds

                                            Text {
                                                id: previewTxt
                                                width: parent.width
                                                text: studioWindow.fullPreviewText
                                                color: Theme.contrastOn(previewSurface.color)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                wrapMode: Text.WrapAnywhere
                                            }
                                        }
                                    }

                                    // Inspector action buttons
                                    RowLayout {
                                        visible: studioWindow.currentEntry !== null
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            id: copyBtn
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 28
                                            radius: Theme.radius
                                            color: Theme.accent
                                            border.width: 1
                                            border.color: Theme.accent

                                            transform: Translate {
                                                y: copyMouse.pressed ? 1 : (copyMouse.containsMouse ? -1 : 0)
                                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "COPY [↵]"
                                                color: Theme.contrastOn(copyBtn.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: Theme.trackingNormal
                                            }

                                            MouseArea {
                                                id: copyMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: studioWindow.copyItem(studioWindow.currentEntry)
                                            }
                                        }

                                        Rectangle {
                                            id: rmBtn
                                            Layout.preferredWidth: 88
                                            Layout.preferredHeight: 28
                                            radius: Theme.radius
                                            color: rmMouse.containsMouse ? Theme.warn : Theme.cardAlt
                                            border.width: 1
                                            border.color: rmMouse.containsMouse ? Theme.warn : Theme.border

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            transform: Translate {
                                                y: rmMouse.pressed ? 1 : (rmMouse.containsMouse ? -1 : 0)
                                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "REMOVE"
                                                color: Theme.contrastOn(rmBtn.color)
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: Theme.trackingNormal
                                            }

                                            MouseArea {
                                                id: rmMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: studioWindow.deleteItem(studioWindow.currentEntry)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Compact keybind footer matching AudioStudio / MediaMenu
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
                            text: "[↑/↓] NAV   [↵] COPY   [TAB] FILTER   [SHIFT+DEL] REMOVE   [ESC] CLOSE"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingTight
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "CLP-01 // CLIPHIST"
                            color: Theme.accent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: Theme.trackingNormal
                        }
                    }
                }
            }
        }
    }
}
