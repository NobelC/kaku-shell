import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../common"

// Created Japanese kanban ClockView with Master Chrono, Calendar, Pomodoro, World Clocks, and Stopwatch
Item {
    id: root

    readonly property var enLocale: Qt.locale("en_US")
    readonly property var jpDays: ["日", "月", "火", "水", "木", "金", "土"]
    readonly property var enMonths: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    readonly property var calWeekdays: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

    // Calendar month cursor
    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth()

    SystemClock {
        id: liveClock
        precision: SystemClock.Seconds
    }

    readonly property int dayOfYear: {
        const d = liveClock.date;
        const start = new Date(d.getFullYear(), 0, 0);
        return Math.floor((d - start) / 86400000);
    }

    readonly property int daysInYear: {
        const y = liveClock.date.getFullYear();
        return ((y % 4 === 0 && y % 100 !== 0) || (y % 400 === 0)) ? 366 : 365;
    }

    readonly property int yearPct: Math.round((dayOfYear / daysInYear) * 100)

    readonly property string utcOffsetText: {
        const offsetMin = -liveClock.date.getTimezoneOffset();
        const sign = offsetMin >= 0 ? "+" : "-";
        const absMin = Math.abs(offsetMin);
        const h = Math.floor(absMin / 60);
        const m = absMin % 60;
        return m === 0 ? ("UTC" + sign + h) : ("UTC" + sign + h + ":" + String(m).padStart(2, "0"));
    }

    readonly property var calendarCells: {
        const y = viewYear;
        const m = viewMonth;
        const firstDay = new Date(y, m, 1);
        const startOffset = (firstDay.getDay() + 6) % 7; // Monday = 0
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const prevMonthDays = new Date(y, m, 0).getDate();

        const now = liveClock.date;
        const ty = now.getFullYear();
        const tm = now.getMonth();
        const td = now.getDate();

        const cells = [];
        for (let i = 0; i < 42; i++) {
            const num = i - startOffset + 1;
            if (num <= 0) {
                cells.push({ day: prevMonthDays + num, inMonth: false, today: false });
            } else if (num > daysInMonth) {
                cells.push({ day: num - daysInMonth, inMonth: false, today: false });
            } else {
                cells.push({ day: num, inMonth: true, today: (y === ty && m === tm && num === td) });
            }
        }
        return cells;
    }

    readonly property real pomoProgress: ClockService.pomoDurationSec > 0
        ? Math.max(0, Math.min(1, 1.0 - (ClockService.pomoRemainingSec / ClockService.pomoDurationSec)))
        : 0.0

    function shiftMonth(delta) {
        let m = viewMonth + delta;
        let y = viewYear;
        if (m < 0) { m = 11; y -= 1; }
        else if (m > 11) { m = 0; y += 1; }
        viewMonth = m;
        viewYear = y;
    }

    function jumpToday() {
        const now = new Date();
        viewYear = now.getFullYear();
        viewMonth = now.getMonth();
    }

    // Format time at a fixed UTC hour offset without spawning external processes
    function worldTime(utcOffsetHours) {
        const d = liveClock.date;
        const utcMs = d.getTime() + (d.getTimezoneOffset() * 60000);
        const target = new Date(utcMs + (utcOffsetHours * 3600000));
        return String(target.getHours()).padStart(2, "0") + ":" + String(target.getMinutes()).padStart(2, "0");
    }

    Connections {
        target: liveClock
        function onDateChanged() { dialCanvas.requestPaint(); }
    }

    // Main asymmetric two-column Japanese kanban mosaic
    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // LEFT COLUMN: Master Chrono (184px) + Month Calendar Matrix (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 53
            spacing: 10

            // TILE CLK-01: Analog Tactical Dial + Digital Chrono Readout
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 184
                Layout.maximumHeight: 184
                Layout.fillHeight: false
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
                                implicitWidth: c1Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.accent

                                Text {
                                    id: c1Tag
                                    anchors.centerIn: parent
                                    text: "CLK-01"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "時刻 // MASTER CHRONO"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.utcOffsetText + " // DAY " + root.dayOfYear + "/" + root.daysInYear
                                color: Theme.sub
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

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 10
                        spacing: 12

                        // Brutalist analog dial Canvas
                        Item {
                            Layout.preferredWidth: 126
                            Layout.fillHeight: true

                            Canvas {
                                id: dialCanvas
                                anchors.fill: parent
                                antialiasing: true

                                Connections {
                                    target: Theme
                                    function onAccentChanged() { dialCanvas.requestPaint(); }
                                    function onTextChanged() { dialCanvas.requestPaint(); }
                                }

                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()

                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);

                                    const cx = width / 2;
                                    const cy = height / 2;
                                    const R = Math.max(24, Math.min(cx, cy) - 6);

                                    const d = liveClock.date;
                                    const sec = d.getSeconds();
                                    const min = d.getMinutes() + (sec / 60.0);
                                    const hr = (d.getHours() % 12) + (min / 60.0);

                                    // Outer bezel ring
                                    ctx.strokeStyle = Theme.border.toString();
                                    ctx.lineWidth = 2;
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, R, 0, Math.PI * 2);
                                    ctx.stroke();

                                    // Seconds progress arc
                                    const startA = -Math.PI / 2;
                                    ctx.strokeStyle = Theme.accent.toString();
                                    ctx.lineWidth = 3;
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, R - 4, startA, startA + (Math.PI * 2 * (sec / 60.0)));
                                    ctx.stroke();

                                    // 12 hour ticks
                                    for (let i = 0; i < 12; i++) {
                                        const ang = (i * Math.PI / 6) - (Math.PI / 2);
                                        const major = (i % 3 === 0);
                                        const r1 = R - (major ? 14 : 10);
                                        const r2 = R - 6;
                                        ctx.strokeStyle = major ? Theme.text.toString() : Theme.muted.toString();
                                        ctx.lineWidth = major ? 2 : 1;
                                        ctx.beginPath();
                                        ctx.moveTo(cx + Math.cos(ang) * r1, cy + Math.sin(ang) * r1);
                                        ctx.lineTo(cx + Math.cos(ang) * r2, cy + Math.sin(ang) * r2);
                                        ctx.stroke();
                                    }

                                    // Hour hand
                                    const hAng = (hr / 12.0) * Math.PI * 2 - Math.PI / 2;
                                    ctx.strokeStyle = Theme.text.toString();
                                    ctx.lineWidth = 3;
                                    ctx.beginPath();
                                    ctx.moveTo(cx, cy);
                                    ctx.lineTo(cx + Math.cos(hAng) * (R * 0.46), cy + Math.sin(hAng) * (R * 0.46));
                                    ctx.stroke();

                                    // Minute hand
                                    const mAng = (min / 60.0) * Math.PI * 2 - Math.PI / 2;
                                    ctx.strokeStyle = Theme.accentSoft.toString();
                                    ctx.lineWidth = 2;
                                    ctx.beginPath();
                                    ctx.moveTo(cx, cy);
                                    ctx.lineTo(cx + Math.cos(mAng) * (R * 0.68), cy + Math.sin(mAng) * (R * 0.68));
                                    ctx.stroke();

                                    // Second hand
                                    const sAng = (sec / 60.0) * Math.PI * 2 - Math.PI / 2;
                                    ctx.strokeStyle = Theme.accent.toString();
                                    ctx.lineWidth = 1.2;
                                    ctx.beginPath();
                                    ctx.moveTo(cx, cy);
                                    ctx.lineTo(cx + Math.cos(sAng) * (R * 0.78), cy + Math.sin(sAng) * (R * 0.78));
                                    ctx.stroke();

                                    // Center pivot square
                                    ctx.fillStyle = Theme.accent.toString();
                                    ctx.fillRect(cx - 3, cy - 3, 6, 6);
                                }
                            }
                        }

                        // Right side digital readout & year progress
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            HankoStamp {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                kanji: "時刻"
                                stampColor: Theme.accent
                                stampSize: 24
                                vertical: false
                                stampRotation: -4
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.rightMargin: 30
                                    spacing: 4

                                    Text {
                                        // Use explicit 24-hour format
                                        text: root.enLocale.toString(liveClock.date, "HH:mm")
                                        color: Theme.text
                                        font.family: Theme.industrialFont || Theme.fontFamily
                                        font.weight: Font.Black
                                        font.pixelSize: 34
                                    }

                                    Column {
                                        Layout.alignment: Qt.AlignBottom
                                        Layout.bottomMargin: 4
                                        spacing: 0

                                        Text {
                                            text: ":" + root.enLocale.toString(liveClock.date, "ss")
                                            color: Theme.accent
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        const d = liveClock.date;
                                        return d.getFullYear() + "年"
                                            + String(d.getMonth() + 1).padStart(2, "0") + "月"
                                            + String(d.getDate()).padStart(2, "0") + "日 ("
                                            + root.jpDays[d.getDay()] + ")";
                                    }
                                    color: Theme.accentSoft
                                    font.family: Theme.cjkFont
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.enLocale.toString(liveClock.date, "dddd // dd MMM yyyy").toUpperCase()
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Item { Layout.fillHeight: true }

                                // Year progress gauge
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "YEAR PROGRESS"
                                            color: Theme.muted
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 7
                                            font.bold: true
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: root.yearPct + "%"
                                            color: Theme.accent
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 10
                                        radius: Theme.radius
                                        color: Theme.card
                                        border.width: 1
                                        border.color: Theme.border

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 2
                                            width: Math.max(4, (parent.width - 4) * (root.yearPct / 100.0))
                                            color: Theme.accent
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // TILE CLK-02: Compact Interactive Month Calendar Matrix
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
                                implicitWidth: c2Tag.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: c2Tag
                                    anchors.centerIn: parent
                                    text: "CLK-02"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "暦 // " + root.enMonths[root.viewMonth] + " " + root.viewYear
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                implicitWidth: 20
                                implicitHeight: 18
                                radius: Theme.radius
                                color: prevM.containsMouse ? Theme.accent : Theme.bg
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "‹"
                                    color: prevM.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                MouseArea {
                                    id: prevM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.shiftMonth(-1)
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_1
                                    x: prevM.pressed ? 2 : (prevM.containsMouse ? -1 : 0)
                                    y: prevM.pressed ? 2 : (prevM.containsMouse ? -1 : 0)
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
                                    color: prevM.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                implicitWidth: 42
                                implicitHeight: 18
                                radius: Theme.radius
                                color: todM.containsMouse ? Theme.accent : Theme.bg
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "TODAY"
                                    color: todM.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                                MouseArea {
                                    id: todM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.jumpToday()
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_2
                                    x: todM.pressed ? 2 : (todM.containsMouse ? -1 : 0)
                                    y: todM.pressed ? 2 : (todM.containsMouse ? -1 : 0)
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
                                    color: todM.containsMouse ? Theme.accent : Theme.border
                                    opacity: 0.7
                                    Behavior on color { ColorAnimation { duration: 60 } }
                                }
}

                            Rectangle {
                                implicitWidth: 20
                                implicitHeight: 18
                                radius: Theme.radius
                                color: nextM.containsMouse ? Theme.accent : Theme.bg
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: "›"
                                    color: nextM.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                MouseArea {
                                    id: nextM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.shiftMonth(1)
                                }
                            
                                // Tactile lift on hover and press
                                transform: Translate {
                                    id: tactileTx_3
                                    x: nextM.pressed ? 2 : (nextM.containsMouse ? -1 : 0)
                                    y: nextM.pressed ? 2 : (nextM.containsMouse ? -1 : 0)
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
                                    color: nextM.containsMouse ? Theme.accent : Theme.border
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
                            color: Theme.border
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 4

                        // Weekday headers
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: root.calWeekdays
                                delegate: Text {
                                    required property string modelData
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    color: Theme.accentSoft
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }
                        }

                        // 7x6 day matrix
                        GridLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            columns: 7
                            columnSpacing: 6
                            rowSpacing: 6

                            Repeater {
                                model: root.calendarCells
                                delegate: Rectangle {
                                    required property var modelData

                                    // Elevate current day cell with larger scale and hard offset shadow
                                    z: modelData.today ? 4 : 0
                                    scale: modelData.today ? 1.04 : 1.0
                                    transform: Translate {
                                        y: modelData.today ? -1 : 0
                                    }

                                    Rectangle {
                                        id: todayShadow
                                        z: -1
                                        visible: modelData.today
                                        x: 2
                                        y: 2
                                        width: parent.width
                                        height: parent.height
                                        radius: Theme.radius
                                        color: Theme.text
                                        opacity: 0.85
                                    }
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius
                                    color: modelData.today ? Theme.accent : (modelData.inMonth ? Theme.card : "transparent")
                                    border.width: modelData.today ? Theme.borderWidth : (modelData.inMonth ? 1 : 0)
                                    border.color: modelData.today ? Theme.text : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(modelData.day).padStart(2, "0")
                                        color: modelData.today ? Theme.contrastOn(parent.color) : (modelData.inMonth ? Theme.text : Theme.muted)
                                        opacity: modelData.inMonth ? 1.0 : 0.4
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 10
                                        font.bold: modelData.today || modelData.inMonth
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Pomodoro Engine (186px) + World Clocks (74px) + Stopwatch & Laps (fill)
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 47
            spacing: 8

            // TILE CLK-03: Pomodoro Focus Engine
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 186
                Layout.maximumHeight: 186
                Layout.fillHeight: false
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: ClockService.pomoRunning
                    ? (ClockService.pomoMode === "focus" ? Theme.warn : Theme.accent)
                    : Theme.border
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
                                implicitWidth: c3Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: ClockService.pomoRunning ? Theme.warn : Theme.accent

                                Text {
                                    id: c3Tag
                                    anchors.centerIn: parent
                                    text: "CLK-03"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "集中 // POMODORO"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "DONE: " + String(ClockService.pomoCompleted).padStart(2, "0")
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

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 8
                            kanji: !ClockService.pomoRunning
                                ? "待機"
                                : (ClockService.pomoMode === "focus" ? "集中" : "休憩")
                            stampColor: ClockService.pomoRunning
                                ? (ClockService.pomoMode === "focus" ? Theme.warn : Theme.accent)
                                : Theme.muted
                            stampSize: 26
                            vertical: false
                            stampRotation: -4
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 7

                            // Giant countdown + mode tag
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.rightMargin: 34
                                spacing: 10

                                Text {
                                    text: ClockService.formatMinSec(ClockService.pomoRemainingSec)
                                    color: ClockService.pomoRunning
                                        ? (ClockService.pomoMode === "focus" ? Theme.warn : Theme.accent)
                                        : Theme.text
                                    font.family: Theme.industrialFont || Theme.fontFamily
                                    font.weight: Font.Black
                                    font.pixelSize: 34
                                }

                                Column {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1

                                    Text {
                                        text: ClockService.pomoMode === "focus"
                                            ? "FOCUS BLOCK"
                                            : (ClockService.pomoMode === "short" ? "SHORT BREAK" : "LONG BREAK")
                                        color: Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                    Text {
                                        text: ClockService.pomoRunning ? "RUNNING IN BG" : "READY [SPACE]"
                                        color: Theme.sub
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                }
                            }

                            // 20-segment Pomodoro progress bar
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Repeater {
                                    model: 20
                                    Rectangle {
                                        required property int index
                                        readonly property bool lit: index < Math.round(root.pomoProgress * 20)
                                        Layout.fillWidth: true
                                        implicitHeight: 12
                                        radius: Theme.radius
                                        color: lit
                                            ? (ClockService.pomoMode === "focus" ? Theme.warn : Theme.accent)
                                            : Theme.card
                                        border.width: 1
                                        border.color: lit ? Theme.text : Theme.border
                                    }
                                }
                            }

                            // Presets row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5

                                Repeater {
                                    model: [
                                        { mode: "focus", min: 25, lbl: "25M FOCUS" },
                                        { mode: "focus", min: 50, lbl: "50M DEEP"  },
                                        { mode: "short", min: 5,  lbl: "05M BREAK" },
                                        { mode: "long",  min: 15, lbl: "15M LONG"  }
                                    ]

                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: ClockService.pomoMode === modelData.mode
                                            && ClockService.pomoDurationSec === modelData.min * 60
                                        Layout.fillWidth: true
                                        implicitHeight: 20
                                        radius: Theme.radius
                                        color: sel ? Theme.accent : (pmHover.containsMouse ? Theme.border : Theme.card)
                                        border.width: 1
                                        border.color: sel ? Theme.accent : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.lbl
                                            color: sel ? Theme.contrastOn(parent.color) : Theme.text
                                            font.family: Theme.codeTagFont
                                            font.pixelSize: 7
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: pmHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ClockService.setPomoPreset(modelData.mode, modelData.min)
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }

                            // Start / Reset / Skip controls
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: pStartMouse.containsMouse
                                        ? Theme.text
                                        : (ClockService.pomoRunning ? Theme.warn : Theme.accent)

                                    Text {
                                        anchors.centerIn: parent
                                        text: ClockService.pomoRunning ? "PAUSE [SPACE]" : "START [SPACE]"
                                        color: Theme.contrastOn(parent.color)
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: pStartMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ClockService.togglePomo()
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_4
                                        x: pStartMouse.pressed ? 2 : (pStartMouse.containsMouse ? -1 : 0)
                                        y: pStartMouse.pressed ? 2 : (pStartMouse.containsMouse ? -1 : 0)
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
                                        color: pStartMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}

                                Rectangle {
                                    implicitWidth: 66
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: pRstMouse.containsMouse ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: "RESET [R]"
                                        color: pRstMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: pRstMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ClockService.resetPomo()
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_5
                                        x: pRstMouse.pressed ? 2 : (pRstMouse.containsMouse ? -1 : 0)
                                        y: pRstMouse.pressed ? 2 : (pRstMouse.containsMouse ? -1 : 0)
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
                                        color: pRstMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}

                                Rectangle {
                                    implicitWidth: 50
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: pSkipMouse.containsMouse ? Theme.accent : Theme.card
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: "SKIP"
                                        color: pSkipMouse.containsMouse ? Theme.contrastOn(parent.color) : Theme.text
                                        font.family: Theme.codeTagFont
                                        font.pixelSize: 8
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: pSkipMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ClockService.skipPomoPhase()
                                    }
                                
                                    // Tactile lift on hover and press
                                    transform: Translate {
                                        id: tactileTx_6
                                        x: pSkipMouse.pressed ? 2 : (pSkipMouse.containsMouse ? -1 : 0)
                                        y: pSkipMouse.pressed ? 2 : (pSkipMouse.containsMouse ? -1 : 0)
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
                                        color: pSkipMouse.containsMouse ? Theme.accent : Theme.border
                                        opacity: 0.7
                                        Behavior on color { ColorAnimation { duration: 60 } }
                                    }
}
                            }
                        }
                    }
                }
            }

            // COMPACT SPLIT MOSAIC CLK-04: 3 World Clocks locked to 74px with no header divider
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                Layout.minimumHeight: 74
                Layout.maximumHeight: 74
                Layout.fillHeight: false
                spacing: 8

                Repeater {
                    model: [
                        { jp: "東京", city: "TOKYO", tag: "UTC+9", off: 9  },
                        { jp: "世界", city: "UTC",   tag: "UTC+0", off: 0  },
                        { jp: "西岸", city: "LA",    tag: "UTC-8", off: -8 }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: Theme.bg
                        border.width: Theme.borderWidth
                        border.color: Theme.border

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: modelData.jp + " // " + modelData.city
                                    color: Theme.accent
                                    font.family: Theme.cjkFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.tag
                                    color: Theme.muted
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }

                            Item { Layout.fillHeight: true }

                            Text {
                                Layout.fillWidth: true
                                text: root.worldTime(modelData.off)
                                color: Theme.text
                                font.family: Theme.industrialFont || Theme.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: 20
                            }
                        }
                    }
                }
            }

            // TILE CLK-05: Solar Trajectory & Lunar Phase
            Rectangle {
                id: astroTile
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.bg
                border.width: Theme.borderWidth
                border.color: Theme.border
                clip: true

                // Minute-quantized time avoids per-second canvas repaints
                readonly property int minuteOfDay: liveClock.date.getHours() * 60 + liveClock.date.getMinutes()
                readonly property real dayProgress: minuteOfDay / 1440.0
                readonly property bool isDaytime: minuteOfDay >= 360 && minuteOfDay < 1080
                readonly property string solarPeriod: {
                    const m = minuteOfDay;
                    if (m >= 330 && m < 450) return "DAWN";
                    if (m >= 450 && m < 1020) return "DAYLIGHT";
                    if (m >= 1020 && m < 1140) return "DUSK";
                    return "NIGHT";
                }

                // Pure JS synodic lunar phase (0.0 = new, 0.5 = full)
                readonly property real lunarPhase: {
                    const _hourTick = Math.floor(minuteOfDay / 60);
                    const refMs = Date.UTC(2000, 0, 6, 18, 14, 0);
                    const synodicMs = 29.53058867 * 86400000.0;
                    const diff = liveClock.date.getTime() - refMs;
                    return (((diff / synodicMs) % 1) + 1) % 1;
                }
                readonly property real lunarAgeDays: lunarPhase * 29.53058867
                readonly property int lunarIllumPct: Math.round(((1.0 - Math.cos(lunarPhase * Math.PI * 2.0)) / 2.0) * 100.0)
                readonly property string lunarKanji: {
                    const p = lunarPhase;
                    if (p < 0.0625 || p >= 0.9375) return "新月";
                    if (p < 0.1875) return "三日月";
                    if (p < 0.3125) return "上弦";
                    if (p < 0.4375) return "十三夜";
                    if (p < 0.5625) return "満月";
                    if (p < 0.6875) return "居待月";
                    if (p < 0.8125) return "下弦";
                    return "有明月";
                }
                readonly property string lunarLabel: {
                    const p = lunarPhase;
                    if (p < 0.0625 || p >= 0.9375) return "NEW MOON";
                    if (p < 0.1875) return "WAX CRES";
                    if (p < 0.3125) return "FIRST QTR";
                    if (p < 0.4375) return "WAX GIB";
                    if (p < 0.5625) return "FULL MOON";
                    if (p < 0.6875) return "WAN GIB";
                    if (p < 0.8125) return "LAST QTR";
                    return "WAN CRES";
                }

                onMinuteOfDayChanged: solarCanvas.requestPaint()
                onLunarPhaseChanged: lunarCanvas.requestPaint()

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.borderWidth
                    spacing: 0

                    // Module header bar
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
                                implicitWidth: c5Tag.implicitWidth + 8
                                implicitHeight: 15
                                radius: Theme.radius
                                color: Theme.text

                                Text {
                                    id: c5Tag
                                    anchors.centerIn: parent
                                    text: "CLK-05"
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }

                            Text {
                                text: "天体 // SOLAR & LUNAR"
                                color: Theme.text
                                font.family: Theme.cjkFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: astroTile.solarPeriod + " · " + astroTile.lunarIllumPct + "%"
                                color: astroTile.isDaytime ? Theme.accent : Theme.accentSoft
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

                    // Split body: left solar trajectory arc, right geometric lunar disc
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 8
                        spacing: 8

                        // Left: Horizontal solar arc
                        Rectangle {
                            id: solarBox
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.border
                            clip: true

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 2

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Canvas {
                                        id: solarCanvas
                                        anchors.fill: parent
                                        antialiasing: true

                                        Connections {
                                            target: Theme
                                            function onAccentChanged() { solarCanvas.requestPaint(); }
                                            function onTextChanged() { solarCanvas.requestPaint(); }
                                            function onBorderChanged() { solarCanvas.requestPaint(); }
                                        }

                                        onWidthChanged: requestPaint()
                                        onHeightChanged: requestPaint()

                                        onPaint: {
                                            const ctx = getContext("2d");
                                            ctx.clearRect(0, 0, width, height);
                                            if (width <= 16 || height <= 16) return;

                                            const padX = 10;
                                            const usableW = width - padX * 2;
                                            const horizonY = Math.round(height * 0.62) + 0.5;
                                            const ampUp = horizonY - 12;
                                            const ampDown = (height - horizonY) - 8;

                                            function yFor(t) {
                                                const elev = -Math.cos(t * Math.PI * 2.0);
                                                return elev >= 0
                                                    ? horizonY - elev * ampUp
                                                    : horizonY - elev * ampDown;
                                            }

                                            // Horizon guide line
                                            ctx.strokeStyle = Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.75).toString();
                                            ctx.lineWidth = 1;
                                            ctx.beginPath();
                                            ctx.moveTo(padX, horizonY);
                                            ctx.lineTo(width - padX, horizonY);
                                            ctx.stroke();

                                            // Quarter-day vertical ticks (06, 12, 18)
                                            for (let q = 1; q <= 3; q++) {
                                                const tx = Math.round(padX + usableW * (q * 0.25)) + 0.5;
                                                ctx.beginPath();
                                                ctx.moveTo(tx, horizonY - 4);
                                                ctx.lineTo(tx, horizonY + 4);
                                                ctx.stroke();
                                            }

                                            // Full 24h trajectory track
                                            const steps = 64;
                                            ctx.strokeStyle = Qt.rgba(Theme.sub.r, Theme.sub.g, Theme.sub.b, 0.35).toString();
                                            ctx.lineWidth = 1.5;
                                            ctx.beginPath();
                                            for (let i = 0; i <= steps; i++) {
                                                const t = i / steps;
                                                const x = padX + usableW * t;
                                                const y = yFor(t);
                                                if (i === 0) ctx.moveTo(x, y);
                                                else ctx.lineTo(x, y);
                                            }
                                            ctx.stroke();

                                            // Elapsed trajectory and subtle fill above horizon
                                            const curT = astroTile.dayProgress;
                                            const activeCol = astroTile.isDaytime ? Theme.accent : Theme.accentSoft;
                                            const curSteps = Math.max(1, Math.round(steps * curT));

                                            if (curT > 0.25) {
                                                const startDayT = 0.25;
                                                const endDayT = Math.min(0.75, curT);
                                                ctx.beginPath();
                                                ctx.moveTo(padX + usableW * startDayT, horizonY);
                                                for (let i = 0; i <= 32; i++) {
                                                    const t = startDayT + (endDayT - startDayT) * (i / 32);
                                                    ctx.lineTo(padX + usableW * t, yFor(t));
                                                }
                                                ctx.lineTo(padX + usableW * endDayT, horizonY);
                                                ctx.closePath();
                                                ctx.fillStyle = Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16).toString();
                                                ctx.fill();
                                            }

                                            ctx.strokeStyle = activeCol.toString();
                                            ctx.lineWidth = 2.0;
                                            ctx.beginPath();
                                            for (let i = 0; i <= curSteps; i++) {
                                                const t = (curT * i) / curSteps;
                                                const x = padX + usableW * t;
                                                const y = yFor(t);
                                                if (i === 0) ctx.moveTo(x, y);
                                                else ctx.lineTo(x, y);
                                            }
                                            ctx.stroke();

                                            // Real-time sun / night marker with soft halo
                                            const sx = padX + usableW * curT;
                                            const sy = yFor(curT);

                                            ctx.fillStyle = Qt.rgba(activeCol.r, activeCol.g, activeCol.b, 0.26).toString();
                                            ctx.beginPath();
                                            ctx.arc(sx, sy, 8, 0, Math.PI * 2);
                                            ctx.fill();

                                            ctx.fillStyle = activeCol.toString();
                                            ctx.beginPath();
                                            ctx.arc(sx, sy, 4, 0, Math.PI * 2);
                                            ctx.fill();

                                            ctx.strokeStyle = Theme.text.toString();
                                            ctx.lineWidth = 1.2;
                                            ctx.beginPath();
                                            ctx.arc(sx, sy, 4, 0, Math.PI * 2);
                                            ctx.stroke();
                                        }
                                    }
                                }

                                // Solar axis labels
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 4
                                    Layout.rightMargin: 4

                                    Text { text: "00"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Text { text: "06 DAWN"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Text { text: "12 ZENITH"; color: Theme.accent; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Text { text: "18 DUSK"; color: Theme.sub; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Text { text: "24"; color: Theme.muted; font.family: Theme.codeTagFont; font.pixelSize: 7; font.bold: true }
                                }
                            }
                        }

                        // Right: Geometric lunar phase card
                        Rectangle {
                            id: lunarBox
                            Layout.preferredWidth: 118
                            Layout.fillHeight: true
                            radius: Theme.radius
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.border

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 4

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Canvas {
                                        id: lunarCanvas
                                        anchors.centerIn: parent
                                        width: Math.max(36, Math.min(parent.width, parent.height) - 4)
                                        height: width
                                        antialiasing: true

                                        Connections {
                                            target: Theme
                                            function onAccentChanged() { lunarCanvas.requestPaint(); }
                                            function onTextChanged() { lunarCanvas.requestPaint(); }
                                            function onBgChanged() { lunarCanvas.requestPaint(); }
                                        }

                                        onWidthChanged: requestPaint()
                                        onHeightChanged: requestPaint()

                                        onPaint: {
                                            const ctx = getContext("2d");
                                            ctx.clearRect(0, 0, width, height);
                                            const cx = width / 2;
                                            const cy = height / 2;
                                            const r = Math.max(10, (Math.min(width, height) / 2) - 4);
                                            const p = astroTile.lunarPhase;

                                            // Dark lunar base
                                            ctx.fillStyle = Theme.bg.toString();
                                            ctx.beginPath();
                                            ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                            ctx.fill();

                                            // Lit hemisphere clipped to disc
                                            ctx.save();
                                            ctx.beginPath();
                                            ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                            ctx.clip();

                                            const waxing = p < 0.5;
                                            const cosP = Math.cos(p * Math.PI * 2.0);
                                            const termRx = Math.max(0.5, r * Math.abs(cosP));

                                            // Base lit half (right when waxing, left when waning)
                                            ctx.fillStyle = Theme.accent.toString();
                                            ctx.beginPath();
                                            if (waxing) {
                                                ctx.arc(cx, cy, r, -Math.PI / 2, Math.PI / 2, false);
                                            } else {
                                                ctx.arc(cx, cy, r, Math.PI / 2, -Math.PI / 2, false);
                                            }
                                            ctx.closePath();
                                            ctx.fill();

                                            // Elliptical terminator (dark for crescent, lit for gibbous)
                                            const isGibbous = p > 0.25 && p < 0.75;
                                            ctx.fillStyle = isGibbous ? Theme.accent.toString() : Theme.bg.toString();
                                            ctx.save();
                                            ctx.translate(cx, cy);
                                            ctx.scale(termRx / r, 1.0);
                                            ctx.beginPath();
                                            ctx.arc(0, 0, r, 0, Math.PI * 2);
                                            ctx.fill();
                                            ctx.restore();
                                            ctx.restore();

                                            // Crisp geometric outer rim
                                            ctx.strokeStyle = Theme.text.toString();
                                            ctx.lineWidth = 1.5;
                                            ctx.beginPath();
                                            ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                            ctx.stroke();
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: astroTile.lunarKanji + " // " + astroTile.lunarIllumPct + "%"
                                    color: Theme.contrastOn(lunarBox.color)
                                    font.family: Theme.cjkFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: astroTile.lunarLabel + " · D" + astroTile.lunarAgeDays.toFixed(1)
                                    color: Theme.sub
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
