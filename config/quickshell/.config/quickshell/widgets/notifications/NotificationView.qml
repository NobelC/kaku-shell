import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "../../services"
import "../common"

// Created Japanese kanban mosaic view for centralized Notifications & DND Schedule
Item {
    id: root

    property string activeFilter: "all" // "all" | "crit" | "live"
    property string statusMsg: ""
    property bool wipeArmed: false

    // Editable schedule draft synced with Notifications singleton
    property string draftStart: Notifications.scheduleStart
    property string draftEnd: Notifications.scheduleEnd
    property var draftDays: Notifications.scheduleDays ? Notifications.scheduleDays.slice() : [1, 2, 3, 4, 5]

    readonly property int criticalCount: {
        let c = 0;
        const list = Notifications.history || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].urgency === NotificationUrgency.Critical) c++;
        }
        return c;
    }

    readonly property int liveCount: {
        let c = 0;
        const list = Notifications.history || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isAlive) c++;
        }
        return c;
    }

    readonly property int appCount: {
        const seen = {};
        const list = Notifications.history || [];
        for (let i = 0; i < list.length; i++) {
            if (!list[i]) continue;
            seen[String(list[i].appName || "System").toLowerCase()] = true;
        }
        return Object.keys(seen).length;
    }

    readonly property var filteredHistory: {
        const list = Notifications.history || [];
        if (activeFilter === "all") return list;
        if (activeFilter === "crit") {
            return list.filter(n => n && n.urgency === NotificationUrgency.Critical);
        }
        return list.filter(n => n && n.isAlive);
    }

    readonly property string dndReason: {
        if (Privacy.active) return "PRIVACY LOCK ACTIVE";
        if (Notifications.dnd) return "MANUAL SILENCE ON";
        if (Notifications.scheduledDndActive) return "SCHEDULE WINDOW ACTIVE";
        return "RECEIVING ALL ALERTS";
    }

    function parseMin(hhmm) {
        const m = /^(\d{1,2}):(\d{2})$/.exec(String(hhmm || "").trim());
        if (!m) return -1;
        const h = parseInt(m[1], 10);
        const min = parseInt(m[2], 10);
        if (h < 0 || h > 23 || min < 0 || min > 59) return -1;
        return (h * 60) + min;
    }

    function hasDay(dayNum) {
        return Array.isArray(draftDays) && draftDays.indexOf(dayNum) !== -1;
    }

    function toggleDay(dayNum) {
        const next = Array.isArray(draftDays) ? draftDays.slice() : [];
        const idx = next.indexOf(dayNum);
        if (idx === -1) next.push(dayNum);
        else next.splice(idx, 1);
        next.sort((a, b) => a - b);
        draftDays = next;
        schedCanvas.requestPaint();
    }

    function applyPreset(s, e, days) {
        draftStart = s;
        draftEnd = e;
        draftDays = days.slice();
        Notifications.setSchedule(true, s, e, draftDays);
        statusMsg = "PRESET SAVED";
        schedCanvas.requestPaint();
    }

    function saveDraftSchedule() {
        const sm = parseMin(draftStart);
        const em = parseMin(draftEnd);
        if (sm < 0 || em < 0 || sm === em) {
            statusMsg = "INVALID HH:MM";
            return;
        }
        Notifications.setSchedule(Notifications.scheduleEnabled, draftStart.trim(), draftEnd.trim(), draftDays);
        statusMsg = "SCHEDULE SAVED";
        schedCanvas.requestPaint();
    }

    function triggerWipe() {
        if (Notifications.unreadCount === 0) return;
        if (!wipeArmed) {
            wipeArmed = true;
            wipeResetTimer.restart();
            return;
        }
        wipeArmed = false;
        Notifications.clearHistory();
        statusMsg = "HISTORY CLEARED";
    }

    function sendTestAlert() {
        Quickshell.execDetached([
            "notify-send",
            "-a", "NTF-01",
            "System Ping",
            "Notification console test signal received."
        ]);
        statusMsg = "TEST PING SENT";
    }

    Timer {
        id: wipeResetTimer
        interval: 3000
        repeat: false
        onTriggered: root.wipeArmed = false
    }

    Connections {
        target: Notifications
        function onHistoryChanged() { activityCanvas.requestPaint(); }
        function onScheduleEnabledChanged() { schedCanvas.requestPaint(); }
        function onScheduleStartChanged() {
            root.draftStart = Notifications.scheduleStart;
            schedCanvas.requestPaint();
        }
        function onScheduleEndChanged() {
            root.draftEnd = Notifications.scheduleEnd;
            schedCanvas.requestPaint();
        }
        function onScheduleDaysChanged() {
            root.draftDays = Notifications.scheduleDays ? Notifications.scheduleDays.slice() : [1, 2, 3, 4, 5];
            schedCanvas.requestPaint();
        }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: 12h Alert Activity Chart + Notification Feed
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 56
            spacing: 10

            // TILE NTF-01: 12-Hour Alert Activity & Filter Strip
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 156
                Layout.maximumHeight: 156
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: root.criticalCount > 0 ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 26
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: n1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Notifications.effectiveDnd ? Theme.warn : Theme.accent

                                Text {
                                    id: n1Tag
                                    anchors.centerIn: parent
                                    text: "NTF-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "統計 // ALERT ACTIVITY"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "TOT:" + String(Notifications.unreadCount).padStart(2, "0")
                                    + "  CRIT:" + String(root.criticalCount).padStart(2, "0")
                                    + "  APPS:" + String(root.appCount).padStart(2, "0")
                                color: root.criticalCount > 0 ? Theme.warn : Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 6

                        // 12-hour bar distribution Canvas
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Canvas {
                                id: activityCanvas
                                anchors.fill: parent
                                antialiasing: false

                                Connections {
                                    target: Theme
                                    function onAccentChanged() { activityCanvas.requestPaint(); }
                                    function onTextChanged() { activityCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const buckets = [];
                                    const critBuckets = [];
                                    for (let b = 0; b < 12; b++) {
                                        buckets.push(0);
                                        critBuckets.push(false);
                                    }

                                    const nowMs = Date.now();
                                    const list = Notifications.history || [];
                                    for (let i = 0; i < list.length; i++) {
                                        const item = list[i];
                                        if (!item) continue;
                                        const ageHours = Math.floor(Math.max(0, (nowMs - (item.timestamp || nowMs)) / 3600000));
                                        if (ageHours < 12) {
                                            const idx = 11 - ageHours;
                                            buckets[idx] += 1;
                                            if (item.urgency === NotificationUrgency.Critical) critBuckets[idx] = true;
                                        }
                                    }

                                    let maxVal = 1;
                                    for (let j = 0; j < 12; j++) maxVal = Math.max(maxVal, buckets[j]);

                                    const padB = 14;
                                    const plotH = Math.max(12, height - padB - 4);
                                    const gap = 4;
                                    const barW = Math.max(8, Math.floor((width - (gap * 11)) / 12));
                                    const startX = Math.floor((width - ((barW * 12) + (gap * 11))) / 2);

                                    // Baseline
                                    ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.7).toString();
                                    ctx.lineWidth = 1;
                                    ctx.beginPath();
                                    ctx.moveTo(0, plotH + 2.5);
                                    ctx.lineTo(width, plotH + 2.5);
                                    ctx.stroke();

                                    ctx.font = "bold 7px JetBrainsMono Nerd Font";
                                    ctx.textAlign = "center";

                                    for (let k = 0; k < 12; k++) {
                                        const bx = startX + k * (barW + gap);
                                        const val = buckets[k];
                                        const bh = val > 0 ? Math.max(6, Math.round((val / maxVal) * (plotH - 2))) : 3;
                                        const by = plotH + 2 - bh;

                                        ctx.fillStyle = val === 0
                                            ? Theme.card.toString()
                                            : (critBuckets[k] ? Theme.warn.toString() : Theme.accent.toString());
                                        ctx.fillRect(bx, by, barW, bh);

                                        if (val > 0) {
                                            ctx.strokeStyle = Theme.text.toString();
                                            ctx.lineWidth = 1;
                                            ctx.strokeRect(bx + 0.5, by + 0.5, barW - 1, bh - 1);
                                        }

                                        if (k === 0 || k === 5 || k === 11) {
                                            ctx.fillStyle = Theme.muted.toString();
                                            const lbl = k === 11 ? "NOW" : ("-" + (11 - k) + "H");
                                            ctx.fillText(lbl, bx + barW / 2, height - 2);
                                        }
                                    }
                                }
                            }
                        }

                        // Filter pills row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: [
                                    { id: "all",  label: "ALL (" + Notifications.unreadCount + ")" },
                                    { id: "crit", label: "CRITICAL (" + root.criticalCount + ")" },
                                    { id: "live", label: "ACTIVE (" + root.liveCount + ")" }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: root.activeFilter === modelData.id
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    radius: Theme.radius
                                    color: sel
                                        ? (modelData.id === "crit" ? Theme.warn : Theme.accent)
                                        : (fltMouse.containsMouse ? Theme.border : Theme.card)
                                    border.width: 1
                                    border.color: sel ? Theme.text : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: sel ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: fltMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.activeFilter = modelData.id
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE NTF-02: Scrollable Notification Feed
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
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 26
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: n2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: n2Tag
                                    anchors.centerIn: parent
                                    text: "NTF-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "履歴 // ALERT FEED"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "[ " + String(root.filteredHistory.length).padStart(2, "0") + " ] LOGS"
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    // Empty state
                    Item {
                        visible: root.filteredHistory.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰂚"
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 22
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.activeFilter === "all"
                                    ? "NTF-01 // 通知なし // NO NOTIFICATIONS"
                                    : "NTF-01 // NO MATCHING ALERTS"
                                color: Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                    }

                    ListView {
                        id: feedList
                        visible: root.filteredHistory.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 6
                        spacing: 6
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.filteredHistory

                        delegate: Rectangle {
                            id: nCard
                            required property var modelData
                            readonly property var item: modelData
                            readonly property color stripeColor: item ? Notifications.colorFor(item) : Theme.accent
                            readonly property bool isCrit: item && item.urgency === NotificationUrgency.Critical

                            width: feedList.width
                            implicitHeight: cardCol.implicitHeight + 14
                            radius: Theme.radius
                            color: Theme.card
                            border.width: Theme.borderWidth
                            border.color: isCrit ? Theme.warn : Theme.border
                            clip: true

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: Theme.borderWidth
                                width: 3
                                color: nCard.stripeColor
                            }

                            ColumnLayout {
                                id: cardCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.topMargin: 7
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: String(nCard.item ? nCard.item.appName : "SYSTEM").toUpperCase()
                                        color: nCard.stripeColor
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    Text {
                                        text: nCard.item ? ("// " + (nCard.item.time || "")) : ""
                                        color: Theme.muted
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    Item { Layout.fillWidth: true }

                                    Rectangle {
                                        implicitWidth: 18
                                        implicitHeight: 16
                                        radius: Theme.radius
                                        color: delNMouse.containsMouse ? Theme.warn : Theme.bg
                                        border.width: 1
                                        border.color: delNMouse.containsMouse ? Theme.warn : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✕"
                                            color: delNMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.sub
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 8
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: delNMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (nCard.item) Notifications.deleteHistoryItem(nCard.item.id);
                                            }
                                        }
                                    
                                        // Tactile lift on hover and press
                                        transform: Translate {
                                            id: tactileTx_1
                                            x: delNMouse.pressed ? 2 : (delNMouse.containsMouse ? -1 : 0)
                                            y: delNMouse.pressed ? 2 : (delNMouse.containsMouse ? -1 : 0)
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
                                            color: delNMouse.containsMouse ? Theme.accent : Theme.border
                                            opacity: 0.7
                                            Behavior on color { ColorAnimation { duration: 60 } }
                                        }
}
                                }

                                Text {
                                    visible: nCard.item && String(nCard.item.summary || "") !== ""
                                    Layout.fillWidth: true
                                    text: nCard.item ? nCard.item.summary : ""
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: nCard.item && String(nCard.item.body || "") !== ""
                                    Layout.fillWidth: true
                                    text: nCard.item ? nCard.item.body : ""
                                    color: Theme.sub
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }

                                // Live notification action buttons
                                Row {
                                    visible: nCard.item && nCard.item.isAlive && nCard.item.actions && nCard.item.actions.length > 0
                                    Layout.topMargin: 3
                                    spacing: 5

                                    Repeater {
                                        model: (nCard.item && nCard.item.actions) ? nCard.item.actions : []

                                        delegate: Rectangle {
                                            required property var modelData
                                            implicitWidth: actBtnTxt.implicitWidth + 12
                                            implicitHeight: 20
                                            radius: Theme.radius
                                            color: actBtnMouse.containsMouse ? Theme.accent : Theme.bg
                                            border.width: 1
                                            border.color: actBtnMouse.containsMouse ? Theme.accent : Theme.border

                                            Text {
                                                id: actBtnTxt
                                                anchors.centerIn: parent
                                                text: String(modelData.text || "OPEN").toUpperCase()
                                                color: actBtnMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                                font.family: Theme.codeTagFont
                                                font.pixelSize: 8
                                                font.bold: true
                                            }

                                            MouseArea {
                                                id: actBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (nCard.item) Notifications.invokeAction(nCard.item.id, modelData.identifier);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: DND Control (100px) + Split Quick Tools (72px) + DND Schedule (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 44
            spacing: 8

            // TILE NTF-03: Master Do Not Disturb & Privacy Status
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 100
                Layout.maximumHeight: 100
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Notifications.effectiveDnd ? Theme.warn : Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: n3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Notifications.effectiveDnd ? Theme.warn : Theme.accent

                                Text {
                                    id: n3Tag
                                    anchors.centerIn: parent
                                    text: "NTF-03"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "消音 // DND CONTROL"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: root.statusMsg !== ""
                                text: root.statusMsg
                                color: Theme.accent
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.maximumWidth: 120
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 6
                            kanji: Notifications.effectiveDnd ? "静音" : "受信"
                            stampColor: Notifications.effectiveDnd ? Theme.warn : Theme.accent
                            stampSize: 22
                            vertical: false
                            stampRotation: -4
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 5

                            Text {
                                Layout.fillWidth: true
                                Layout.rightMargin: 32
                                text: Notifications.effectiveDnd ? "DO NOT DISTURB" : "ALERTS ENABLED"
                                color: Notifications.effectiveDnd ? Theme.warn : Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.dndReason
                                color: Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 22
                                radius: Theme.radius
                                opacity: Privacy.active ? 0.5 : 1.0
                                color: dndBtnMouse.containsMouse
                                    ? Theme.text
                                    : (Notifications.dnd ? Theme.warn : Theme.accent)

                                Text {
                                    anchors.centerIn: parent
                                    text: Notifications.dnd ? "DISABLE DND [D]" : "ENABLE DND [D]"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: dndBtnMouse
                                    anchors.fill: parent
                                    enabled: !Privacy.active
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifications.toggleDnd()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: dndBtnMouse.pressed ? 2 : (dndBtnMouse.containsMouse ? -1 : 0)
                                    y: dndBtnMouse.pressed ? 2 : (dndBtnMouse.containsMouse ? -1 : 0)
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
                                    color: dndBtnMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC NTF-04: Locked to 72px height with no header divider
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                Layout.minimumHeight: 72
                Layout.maximumHeight: 72
                Layout.fillHeight: false
                spacing: 8

                // NTF-04A: Schedule quick toggle
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: Notifications.scheduleEnabled ? Theme.accent : Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "NTF-04A // 予約 SCHED"
                                color: Notifications.scheduleEnabled ? Theme.accent : Theme.sub
                                font.family: Theme.cjkFont
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: Notifications.scheduleEnabled ? "ON" : "OFF"
                                color: Notifications.scheduleEnabled ? Theme.accent : Theme.muted
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Notifications.scheduleEnabled ? Theme.accent : Theme.card
                            border.width: 1
                            border.color: Notifications.scheduleEnabled ? Theme.accent : Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: Notifications.scheduleStart + " - " + Notifications.scheduleEnd
                                color: Notifications.scheduleEnabled ? Theme.contrastOn(parent.color) : Theme.text
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Notifications.toggleSchedule()
                            }
                        }
                    }
                }

                // NTF-04B: Test ping & Wipe history
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius
                    color: Theme.bg
                    border.width: Theme.borderWidth
                    border.color: root.wipeArmed ? Theme.warn : Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: "NTF-04B // 整理 TOOLS"
                            color: Theme.text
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
                                color: pingMouse.containsMouse ? Theme.accent : Theme.card
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "TEST"
                                    color: pingMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: pingMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.sendTestAlert()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_3
                                    x: pingMouse.pressed ? 2 : (pingMouse.containsMouse ? -1 : 0)
                                    y: pingMouse.pressed ? 2 : (pingMouse.containsMouse ? -1 : 0)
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
                                    color: pingMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radius
                                opacity: Notifications.unreadCount > 0 ? 1.0 : 0.45
                                color: root.wipeArmed
                                    ? Theme.warn
                                    : (wipeMouse.containsMouse ? Theme.warn : Theme.card)
                                border.width: 1
                                border.color: root.wipeArmed ? Theme.warn : Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.wipeArmed ? "CONFIRM?" : "WIPE [C]"
                                    color: (root.wipeArmed || wipeMouse.containsMouse) ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }

                                MouseArea {
                                    id: wipeMouse
                                    anchors.fill: parent
                                    enabled: Notifications.unreadCount > 0
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerWipe()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_4
                                    x: wipeMouse.pressed ? 2 : (wipeMouse.containsMouse ? -1 : 0)
                                    y: wipeMouse.pressed ? 2 : (wipeMouse.containsMouse ? -1 : 0)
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
                                    color: wipeMouse.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}
                        }
                    }
                }
            }

            // TILE NTF-05: Full DND Schedule Configurator + 24h Timeline Bar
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
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        color: Theme.card

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                implicitWidth: n5Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: n5Tag
                                    anchors.centerIn: parent
                                    text: "NTF-05"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "時間 // DND SCHEDULE"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: Notifications.scheduledDndActive ? "WINDOW LIVE" : "24H MATRIX"
                                color: Notifications.scheduledDndActive ? Theme.warn : Theme.sub
                                font.family: Theme.codeTagFont
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Theme.borderWidth
                            color: Theme.border
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 7

                        // 24-hour visual quiet-window timeline Canvas
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.border

                            Canvas {
                                id: schedCanvas
                                anchors.fill: parent
                                anchors.margins: 4
                                antialiasing: false

                                Connections {
                                    target: Theme
                                    function onAccentChanged() { schedCanvas.requestPaint(); }
                                    function onWarnChanged() { schedCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const barH = 14;
                                    const barY = 2;

                                    // Base 24h track
                                    ctx.fillStyle = Theme.bg.toString();
                                    ctx.fillRect(0, barY, width, barH);

                                    const sMin = root.parseMin(root.draftStart);
                                    const eMin = root.parseMin(root.draftEnd);

                                    if (sMin >= 0 && eMin >= 0 && sMin !== eMin) {
                                        const sx = (sMin / 1440.0) * width;
                                        const ex = (eMin / 1440.0) * width;
                                        const fillCol = Notifications.scheduleEnabled ? Theme.warn : Theme.accent;
                                        ctx.fillStyle = Qt.rgba(fillCol.r, fillCol.g, fillCol.b, Notifications.scheduleEnabled ? 0.65 : 0.35).toString();
                                        if (sMin < eMin) {
                                            ctx.fillRect(sx, barY, Math.max(2, ex - sx), barH);
                                        } else {
                                            // Cross-midnight range
                                            ctx.fillRect(sx, barY, Math.max(2, width - sx), barH);
                                            ctx.fillRect(0, barY, Math.max(2, ex), barH);
                                        }
                                    }

                                    // Hour ticks every 6 hours
                                    ctx.font = "bold 7px JetBrainsMono Nerd Font";
                                    ctx.fillStyle = Theme.muted.toString();
                                    const marks = [0, 6, 12, 18, 24];
                                    for (let i = 0; i < marks.length; i++) {
                                        const mx = Math.round((marks[i] / 24.0) * (width - 1)) + 0.5;
                                        ctx.strokeStyle = Theme.border.toString();
                                        ctx.lineWidth = 1;
                                        ctx.beginPath();
                                        ctx.moveTo(mx, barY);
                                        ctx.lineTo(mx, barY + barH);
                                        ctx.stroke();

                                        ctx.textAlign = i === 0 ? "left" : (i === marks.length - 1 ? "right" : "center");
                                        ctx.fillText(String(marks[i]).padStart(2, "0") + "H", mx, height - 1);
                                    }

                                    // Current time indicator needle
                                    const now = new Date();
                                    const nowMin = (now.getHours() * 60) + now.getMinutes();
                                    const nx = Math.round((nowMin / 1440.0) * width);
                                    ctx.fillStyle = Theme.text.toString();
                                    ctx.fillRect(nx - 1, barY - 2, 2, barH + 4);
                                }
                            }
                        }

                        // Start / End time inputs
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "START (HH:MM)"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: 1
                                    border.color: startIn.activeFocus ? Theme.accent : Theme.border

                                    TextInput {
                                        id: startIn
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        text: root.draftStart
                                        onTextEdited: {
                                            root.draftStart = text;
                                            schedCanvas.requestPaint();
                                        }
                                        onAccepted: root.saveDraftSchedule()
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "END (HH:MM)"
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: Theme.card
                                    border.width: 1
                                    border.color: endIn.activeFocus ? Theme.accent : Theme.border

                                    TextInput {
                                        id: endIn
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        text: root.draftEnd
                                        onTextEdited: {
                                            root.draftEnd = text;
                                            schedCanvas.requestPaint();
                                        }
                                        onAccepted: root.saveDraftSchedule()
                                    }
                                }
                            }
                        }

                        // ISO Weekday selector (1=Mon .. 7=Sun)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { d: 1, lbl: "M" },
                                    { d: 2, lbl: "T" },
                                    { d: 3, lbl: "W" },
                                    { d: 4, lbl: "T" },
                                    { d: 5, lbl: "F" },
                                    { d: 6, lbl: "S" },
                                    { d: 7, lbl: "S" }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: root.hasDay(modelData.d)
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: sel ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: sel ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.lbl
                                        color: sel ? Theme.contrastOn(parent.color) : Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleDay(modelData.d)
                                    }
                                }
                            }
                        }

                        // Quick schedule presets
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            Repeater {
                                model: [
                                    { lbl: "NIGHT 23-07", s: "23:00", e: "07:00", days: [1, 2, 3, 4, 5, 6, 7] },
                                    { lbl: "FOCUS 08-12", s: "08:00", e: "12:00", days: [1, 2, 3, 4, 5] },
                                    { lbl: "WORK 09-18",  s: "09:00", e: "18:00", days: [1, 2, 3, 4, 5] }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 20
                                    radius: Theme.radius
                                    color: preS.containsMouse ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.lbl
                                        color: preS.containsMouse ? Theme.contrastOn(parent.color) : Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 7
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: preS
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.applyPreset(modelData.s, modelData.e, modelData.days)
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Save schedule action button
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: Theme.radius
                            color: saveBtnMouse.containsMouse ? Theme.text : Theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: "SAVE SCHEDULE"
                                color: Theme.contrastOn(parent.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                            }

                            MouseArea {
                                id: saveBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.saveDraftSchedule()
                            }
                        
                            // Tactile lift on hover and press
                            transform: Translate {
                                id: tactileTx_5
                                x: saveBtnMouse.pressed ? 2 : (saveBtnMouse.containsMouse ? -1 : 0)
                                y: saveBtnMouse.pressed ? 2 : (saveBtnMouse.containsMouse ? -1 : 0)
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
                                color: saveBtnMouse.containsMouse ? Theme.accent : Theme.border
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
