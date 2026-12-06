import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../services"
import "../common"

// Created Japanese kanban CaptureView with seamless headers, live preview, and recent gallery
Item {
    id: root

    property var recentFiles: []
    property var selectedFile: null
    property int shotCount: 0
    property int recCount: 0
    property string statusMsg: ""
    property bool deleteArmed: false

    readonly property bool isSelectedImage: selectedFile !== null && selectedFile.kind === "PNG"

    function refreshGallery() {
        if (!galleryProc.running) galleryProc.running = true;
    }

    function triggerCapture(action) {
        if (action === "stop") {
            Capture.stopRecording();
            statusMsg = "STOPPING REC...";
            return;
        }
        Capture.runStudioAction(action);
    }

    function copySelected() {
        if (!selectedFile || !selectedFile.path) return;
        if (selectedFile.kind === "PNG") {
            Quickshell.execDetached(["bash", "-c", "wl-copy --type image/png < \"$1\"", "bash", selectedFile.path]);
            statusMsg = "COPIED IMAGE";
        } else {
            Quickshell.execDetached(["wl-copy", selectedFile.path]);
            statusMsg = "COPIED PATH";
        }
    }

    function openSelected() {
        if (!selectedFile || !selectedFile.path) return;
        Capture.closeStudio();
        Quickshell.execDetached(["xdg-open", selectedFile.path]);
    }

    function deleteSelected() {
        if (!selectedFile || !selectedFile.path) return;
        if (!deleteArmed) {
            deleteArmed = true;
            delResetTimer.restart();
            return;
        }
        deleteArmed = false;
        delProc.command = ["rm", "-f", selectedFile.path];
        delProc.running = true;
    }

    Component.onCompleted: refreshGallery()

    Connections {
        target: Capture
        function onRecordingChanged() { refreshGallery(); }
        function onLastFileChanged() { refreshGallery(); }
    }

    Timer {
        id: delResetTimer
        interval: 3000
        repeat: false
        onTriggered: root.deleteArmed = false
    }

    // Single-call on-demand gallery scanner for Screenshots and Recordings
    Process {
        id: galleryProc
        command: [
            "bash", "-c",
            "SDIR=\"${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots\"; " +
            "RDIR=\"${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings\"; " +
            "sc=$(find \"$SDIR\" -maxdepth 1 -type f 2>/dev/null | wc -l); " +
            "rc=$(find \"$RDIR\" -maxdepth 1 -type f 2>/dev/null | wc -l); " +
            "printf 'COUNTS=%s|%s\n' \"$sc\" \"$rc\"; " +
            "find \"$SDIR\" \"$RDIR\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.mp4' -o -iname '*.mkv' -o -iname '*.gif' \\) -printf '%T@|%s|%TY-%Tm-%Td %TH:%TM|%p\n' 2>/dev/null " +
            "| sort -t'|' -k1,1nr | head -n 16"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                const items = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    if (line.indexOf("COUNTS=") === 0) {
                        const c = line.slice(7).split("|");
                        root.shotCount = parseInt(c[0], 10) || 0;
                        root.recCount = parseInt(c[1], 10) || 0;
                        continue;
                    }
                    const p = line.split("|");
                    if (p.length < 4) continue;
                    const bytes = parseInt(p[1], 10) || 0;
                    const stamp = p[2] || "";
                    const fullPath = p.slice(3).join("|");
                    const name = fullPath.split("/").pop();
                    const ext = (name.split(".").pop() || "").toUpperCase();
                    const kind = (ext === "MP4" || ext === "MKV") ? "MP4" : (ext === "GIF" ? "GIF" : "PNG");
                    const sizeStr = bytes >= 1048576
                        ? ((bytes / 1048576.0).toFixed(1) + " MB")
                        : (Math.max(1, Math.round(bytes / 1024.0)) + " KB");
                    items.push({
                        name: name,
                        path: fullPath,
                        kind: kind,
                        size: sizeStr,
                        stamp: stamp
                    });
                }
                root.recentFiles = items;
                if (root.selectedFile) {
                    const match = items.find(x => x.path === root.selectedFile.path);
                    root.selectedFile = match || (items.length > 0 ? items[0] : null);
                } else if (items.length > 0) {
                    root.selectedFile = items[0];
                }
            }
        }
    }

    Process {
        id: delProc
        onExited: code => {
            root.statusMsg = code === 0 ? "FILE DELETED" : "DELETE FAILED";
            root.refreshGallery();
        }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Capture Deck (216px) + Recent Captures (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 53
            spacing: 8

            // TILE CAP-01: Capture & Recording Action Deck (seamless header)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 216
                Layout.maximumHeight: 216
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Capture.recording ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: c1Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Capture.recording ? Theme.warn : Theme.accent

                            Text {
                                id: c1Tag
                                anchors.centerIn: parent
                                text: "CAP-01"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "撮影 // CAPTURE DECK"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: Capture.recording
                                ? ("REC // " + Capture.elapsedText)
                                : (root.statusMsg !== "" ? root.statusMsg : "GRIM · WF-REC")
                            color: Capture.recording ? Theme.warn : Theme.accent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    // Active recording stop banner
                    Rectangle {
                        id: surfBg_1
                        visible: Capture.recording
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: stopMouse.containsMouse ? Theme.text : Theme.warn
                        border.width: Theme.borderWidth
                        border.color: Theme.text

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰓛 STOP RECORDING [S]"
                                color: Theme.contrastOn(surfBg_1.color)
                                font.family: Theme.industrialFont || Theme.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: 16
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "ELAPSED // " + Capture.elapsedText + "  ·  SAVES TO VIDEOS/RECORDINGS"
                                color: Theme.contrastOn(surfBg_1.color)
                                opacity: 0.9
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: stopMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.triggerCapture("stop")
                        }
                    
                        // Tactile lift on hover and press
                        transform: Translate {
                            id: tactileTx_1
                            x: stopMouse.pressed ? 2 : (stopMouse.containsMouse ? -1 : 0)
                            y: stopMouse.pressed ? 2 : (stopMouse.containsMouse ? -1 : 0)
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
                            color: stopMouse.containsMouse ? Theme.accent : Theme.border
                            opacity: 0.7
                            Behavior on color { ColorAnimation { duration: 60 } }
                        }
}

                    // 3x2 Capture & Record matrix when not recording
                    GridLayout {
                        visible: !Capture.recording
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 3
                        columnSpacing: 7
                        rowSpacing: 7

                        Repeater {
                            model: [
                                { act: "region",        key: "01", glyph: "󰩭", title: "REGION",    sub: "PNG · CLIP",  rec: false },
                                { act: "full",          key: "02", glyph: "󰹑", title: "FULL SCR",  sub: "MONITOR",     rec: false },
                                { act: "window",        key: "03", glyph: "󰖯", title: "WINDOW",    sub: "FOCUSED",     rec: false },
                                { act: "record-region", key: "04", glyph: "󰑊", title: "REC AREA",  sub: "60FPS MP4",   rec: true  },
                                { act: "record-full",   key: "05", glyph: "󰕧", title: "REC FULL",  sub: "60FPS MP4",   rec: true  },
                                { act: "gif",           key: "06", glyph: "󰵸", title: "GIF CLIP",  sub: "8S · 20FPS",  rec: true  }
                            ]

                            delegate: Rectangle {
                                id: actCard
                                required property var modelData
                                readonly property color hiCol: modelData.rec ? Theme.warn : Theme.accent

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: actMouse.containsMouse ? hiCol : Theme.card
                                border.width: Theme.borderWidth
                                border.color: actMouse.containsMouse ? Theme.text : Theme.border

                                Text {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 5
                                    text: actCard.modelData.key
                                    color: actMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: actCard.modelData.glyph
                                        color: actMouse.containsMouse ? Theme.contrastOn(actCard.color) : actCard.hiCol
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 19
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: actCard.modelData.title
                                        color: actMouse.containsMouse ? Theme.contrastOn(actCard.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: actCard.modelData.sub
                                        color: actMouse.containsMouse ? Theme.contrastOn(actCard.color) : Theme.sub
                                        opacity: actMouse.containsMouse ? 0.85 : 1.0
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: actMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerCapture(actCard.modelData.act)
                                }
                            }
                        }
                    }
                }
            }

            // TILE CAP-02: Recent Captures Gallery List (seamless header)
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
                            implicitWidth: c2Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.text

                            Text {
                                id: c2Tag
                                anchors.centerIn: parent
                                text: "CAP-02"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "記録 // RECENT CAPTURES"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "[ " + String(root.recentFiles.length).padStart(2, "0") + " ] FILES"
                            color: Theme.accent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    Item {
                        visible: root.recentFiles.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            text: "CAP-01 // NO RECENT CAPTURES FOUND"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    ListView {
                        id: fileList
                        visible: root.recentFiles.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 4
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.recentFiles

                        delegate: Rectangle {
                            id: fRow
                            required property var modelData
                            readonly property bool sel: root.selectedFile !== null && root.selectedFile.path === modelData.path

                            width: fileList.width
                            height: 34
                            radius: Theme.radius
                            color: sel ? Theme.cardAlt : (fMouse.containsMouse ? Theme.card : Theme.bg)
                            border.width: sel ? Theme.borderWidth : 1
                            border.color: sel ? Theme.accent : Theme.border

                            MouseArea {
                                id: fMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedFile = fRow.modelData;
                                    root.deleteArmed = false;
                                }
                                onDoubleClicked: root.openSelected()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 7
                                anchors.rightMargin: 7
                                spacing: 7

                                Rectangle {
                                    implicitWidth: 30
                                    implicitHeight: 16
                                    radius: Theme.radius
                                    color: fRow.modelData.kind === "MP4"
                                        ? Theme.warn
                                        : (fRow.modelData.kind === "GIF" ? Theme.accentWarn2 : Theme.accent)

                                    Text {
                                        anchors.centerIn: parent
                                        text: fRow.modelData.kind
                                        color: Theme.contrastOn(parent.color)
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: fRow.modelData.name
                                    color: fRow.sel ? Theme.accent : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: fRow.modelData.size
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Preview Stage (216px) + Split Storage/Pipeline (74px) + File Actions (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 47
            spacing: 8

            // TILE CAP-03: Live Screenshot Preview / Recording Viewfinder (seamless header)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 216
                Layout.maximumHeight: 216
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Capture.recording ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: c3Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.accent

                            Text {
                                id: c3Tag
                                anchors.centerIn: parent
                                text: "CAP-03"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "照準 // PREVIEW STAGE"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.selectedFile ? root.selectedFile.kind : "IDLE"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: Theme.card
                        border.width: 1
                        border.color: Theme.border
                        clip: true

                        Image {
                            id: prevImg
                            visible: !Capture.recording && root.isSelectedImage
                            anchors.fill: parent
                            anchors.margins: 4
                            source: root.isSelectedImage ? ("file://" + root.selectedFile.path) : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                            sourceSize.width: 480
                            sourceSize.height: 270
                        }

                        // Video / GIF / Recording placeholder HUD
                        Column {
                            visible: Capture.recording || !root.isSelectedImage
                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Capture.recording ? "󰑊" : (root.selectedFile ? "󰕧" : "󰄀")
                                color: Capture.recording ? Theme.warn : Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: 28
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Capture.recording
                                    ? ("RECORDING // " + Capture.elapsedText)
                                    : (root.selectedFile ? (root.selectedFile.kind + " CLIP READY") : "NO PREVIEW AVAILABLE")
                                color: Capture.recording ? Theme.warn : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Text {
                                visible: !Capture.recording && root.selectedFile !== null
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.selectedFile ? root.selectedFile.name : ""
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 6
                            kanji: Capture.recording ? "録画" : "撮影"
                            stampColor: Capture.recording ? Theme.warn : Theme.accent
                            stampSize: 22
                            vertical: false
                            stampRotation: -4
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC CAP-04: Folders + Engine Spec locked to 74px
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                Layout.minimumHeight: 74
                Layout.maximumHeight: 74
                Layout.fillHeight: false
                spacing: 8

                // CAP-04A: Quick Folders
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: "CAP-04A // 保存 FOLDERS"
                            color: Theme.accent
                            font.family: Theme.cjkFont
                            font.pixelSize: 9
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: sDirMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "SHOTS (" + root.shotCount + ")"
                                    color: sDirMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }

                                MouseArea {
                                    id: sDirMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerCapture("open-shots")
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: sDirMouse.pressed ? 2 : (sDirMouse.containsMouse ? -1 : 0)
                                    y: sDirMouse.pressed ? 2 : (sDirMouse.containsMouse ? -1 : 0)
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
                                    color: sDirMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                color: rDirMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "RECS (" + root.recCount + ")"
                                    color: rDirMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }

                                MouseArea {
                                    id: rDirMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerCapture("open-recs")
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_3
                                    x: rDirMouse.pressed ? 2 : (rDirMouse.containsMouse ? -1 : 0)
                                    y: rDirMouse.pressed ? 2 : (rDirMouse.containsMouse ? -1 : 0)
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
                                    color: rDirMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }

                // CAP-04B: Pipeline Info
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 3

                        Text {
                            Layout.fillWidth: true
                            text: "CAP-04B // 仕様 ENGINE"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 9
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "PNG: GRIM -L1 · CLIP"
                            color: Theme.accentSoft
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "VID: 60FPS H264 VAAPI"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // TILE CAP-05: Selected File Details & Actions (seamless header)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.deleteArmed ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: c5Tag.implicitWidth + 8
                            implicitHeight: 15
                            radius: Theme.radius
                            color: Theme.text

                            Text {
                                id: c5Tag
                                anchors.centerIn: parent
                                text: "CAP-05"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Text {
                            text: "操作 // FILE INSPECTOR"
                            color: Theme.text
                            font.family: Theme.cjkFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.selectedFile ? root.selectedFile.size : "--"
                            color: Theme.accent
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 3

                        Text {
                            text: "FILE"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.selectedFile ? root.selectedFile.name : "SELECT A CAPTURE"
                            color: Theme.text
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "DATE"
                            color: Theme.muted
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.selectedFile ? (root.selectedFile.stamp + "  //  " + root.selectedFile.kind) : "--"
                            color: Theme.sub
                            font.family: Theme.codeTagFont
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Theme.radius
                            opacity: root.selectedFile ? 1.0 : 0.45
                            color: cpMouse.containsMouse ? Theme.text : Theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: root.isSelectedImage ? "COPY IMG" : "COPY PATH"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: cpMouse
                                anchors.fill: parent
                                enabled: root.selectedFile !== null
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.copySelected()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_4
                                x: cpMouse.pressed ? 2 : (cpMouse.containsMouse ? -1 : 0)
                                y: cpMouse.pressed ? 2 : (cpMouse.containsMouse ? -1 : 0)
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
                                color: cpMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}

                        Rectangle {
                            implicitWidth: 56
                            implicitHeight: 24
                            radius: Theme.radius
                            opacity: root.selectedFile ? 1.0 : 0.45
                            color: opMouse.containsMouse ? Theme.accent : Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: "OPEN"
                                color: opMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: opMouse
                                anchors.fill: parent
                                enabled: root.selectedFile !== null
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openSelected()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_5
                                x: opMouse.pressed ? 2 : (opMouse.containsMouse ? -1 : 0)
                                y: opMouse.pressed ? 2 : (opMouse.containsMouse ? -1 : 0)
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
                                color: opMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}

                        Rectangle {
                            implicitWidth: root.deleteArmed ? 66 : 52
                            implicitHeight: 24
                            radius: Theme.radius
                            opacity: root.selectedFile ? 1.0 : 0.45
                            color: root.deleteArmed
                                ? Theme.warn
                                : (dlMouse.containsMouse ? Theme.warn : Theme.card)
                            border.width: 1
                            border.color: root.deleteArmed ? Theme.warn : Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: root.deleteArmed ? "CONFIRM?" : "DEL"
                                color: (root.deleteArmed || dlMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: dlMouse
                                anchors.fill: parent
                                enabled: root.selectedFile !== null
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleteSelected()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_6
                                x: dlMouse.pressed ? 2 : (dlMouse.containsMouse ? -1 : 0)
                                y: dlMouse.pressed ? 2 : (dlMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_6.x
                                y: 2 - tactileTx_6.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: dlMouse.containsMouse ? Theme.accent : Theme.border
                                opacity: 0.7
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }
}

                        Rectangle {
                            implicitWidth: 42
                            implicitHeight: 24
                            radius: Theme.radius
                            color: rfMouse.containsMouse ? Theme.accent : Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: "[R]"
                                color: rfMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            MouseArea {
                                id: rfMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.refreshGallery()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_7
                                x: rfMouse.pressed ? 2 : (rfMouse.containsMouse ? -1 : 0)
                                y: rfMouse.pressed ? 2 : (rfMouse.containsMouse ? -1 : 0)
                                Behavior on x { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                z: -1
                                x: 2 - tactileTx_7.x
                                y: 2 - tactileTx_7.y
                                width: parent.width
                                height: parent.height
                                radius: parent.radius
                                color: rfMouse.containsMouse ? Theme.accent : Theme.border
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
