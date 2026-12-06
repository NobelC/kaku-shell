import Quickshell
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import "../../services"
import "../common"
Item {
    id: root

    required property string screenName

    // Local UI tokens with safe fallbacks
    readonly property int uiRadius: Theme.radius !== undefined ? Theme.radius : 0
    readonly property int uiBorder: Theme.borderWidth !== undefined ? Theme.borderWidth : 2
    readonly property int uiShadow: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property string uiCjkFont: Theme.cjkFont !== undefined ? Theme.cjkFont : "Noto Sans CJK JP"
    readonly property color uiGridColor: Theme.gridColor !== undefined
        ? Theme.gridColor
        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

    // Passkey input box settings
    property int capacity: 18
    property int cellW: 26
    property int boxHeight: 58
    readonly property int typed: LockState.buffer.length
    readonly property string wallpaper: LockState.currentWallpaper
    property bool drainingError: false
    readonly property bool isError: LockState.status === "error" || drainingError
    readonly property bool isUnlocking: LockState.unlocking
    property color stateAccent: isError ? Theme.warn : Theme.accent
    readonly property color stateAccentSoft: isError ? Theme.warn : Theme.accentSoft
    Behavior on stateAccent { ColorAnimation { duration: 120 } }

    // Active MPRIS player selector (prefers playing instance)
    readonly property var mprisPlayer: {
        const list = Mpris.players.values;
        let first = null;
        for (let i = 0; i < list.length; i++) {
            const pl = list[i];
            if (pl.isPlaying) return pl;
            if (first === null) first = pl;
        }
        return first;
    }

    // Two-step confirmation state for power actions
    property string armedPowerAction: ""

    Timer {
        id: powerDisarmTimer
        interval: 3000
        repeat: false
        onTriggered: root.armedPowerAction = ""
    }

    function triggerPowerAction(actionId) {
        if (root.armedPowerAction !== actionId) {
            root.armedPowerAction = actionId;
            powerDisarmTimer.restart();
            return;
        }
        powerDisarmTimer.stop();
        root.armedPowerAction = "";
        if (actionId === "suspend") Quickshell.execDetached(["systemctl", "suspend"]);
        else if (actionId === "reboot") Quickshell.execDetached(["systemctl", "reboot"]);
        else if (actionId === "poweroff") Quickshell.execDetached(["systemctl", "poweroff"]);
    }
    readonly property color activeStroke: isError
        ? stateAccent
        : (isUnlocking || root.typed > 0 || LockState.busy ? stateAccent : Theme.text)

    // Animated unlock progress inside passBox
    property real unlockProgress: 0.0
    readonly property int litUnlockBlocks: Math.round(unlockProgress * capacity)

    onIsUnlockingChanged: {
        if (isUnlocking) {
            unlockProgress = 0.0;
            unlockAnim.restart();
        } else {
            unlockAnim.stop();
            unlockProgress = 0.0;
        }
    }

    NumberAnimation {
        id: unlockAnim
        target: root
        property: "unlockProgress"
        from: 0.0
        to: 1.0
        duration: 650
        easing.type: Easing.Linear
    }

    readonly property var jpDays: ["日", "月", "火", "水", "木", "金", "土"]
    readonly property var enDays: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    readonly property var enMonths: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

    property var lit: []

    // Drain typed pills in FIFO insertion order when authentication fails
    Timer {
        id: errorDrainTimer
        interval: 55
        repeat: true
        onTriggered: {
            if (root.lit.length > 0) {
                let a = root.lit.slice();
                a.shift();
                root.lit = a;
            }
            if (root.lit.length === 0) {
                stop();
                root.drainingError = false;
            }
        }
    }

    onTypedChanged: {
        // Keep pills intact when buffer clears due to error so FIFO drain can animate them
        if (root.typed === 0 && (LockState.status === "error" || root.drainingError)) {
            return;
        }
        if (root.drainingError && root.typed > 0) {
            errorDrainTimer.stop();
            root.drainingError = false;
            root.lit = [];
        }
        let a = root.lit.slice();
        const target = Math.min(root.typed, root.capacity);
        while (a.length > target)
            a.pop();
        while (a.length < target) {
            const free = [];
            for (let i = 0; i < root.capacity; i++)
                if (a.indexOf(i) < 0)
                    free.push(i);
            a.push(free[Math.floor(Math.random() * free.length)]);
        }
        root.lit = a;
    }

    // Smooth 60fps CRT glitch animation on open
    property real glitchProgress: 0.0
    readonly property bool glitchActive: glitchProgress > 0.0 && glitchProgress < 1.0

    NumberAnimation {
        id: glitchAnim
        target: root
        property: "glitchProgress"
        from: 0.001
        to: 1.0
        duration: 240
        easing.type: Easing.OutCubic
    }

    focus: true
    Component.onCompleted: {
        forceActiveFocus();
        Qt.callLater(function() {
            appear.restart();
            glitchAnim.restart();
        });
    }

    // Keyboard input
    Keys.onPressed: event => {
        event.accepted = true;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            LockState.submit();
        } else if (event.key === Qt.Key_Backspace) {
            if (event.modifiers & Qt.ControlModifier)
                LockState.clear();
            else
                LockState.backspace();
        } else if (event.key === Qt.Key_Escape) {
            LockState.clear();
        } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            LockState.type(event.text);
        }
    }

    // System clock
    SystemClock {
        id: clock
        precision: SystemClock.Seconds
        enabled: LockState.locked
    }

    // Background: solid base, dimmed wallpaper, and technical grid
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    Image {
        id: wall
        anchors.fill: parent
        source: root.wallpaper !== "" ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize: Qt.size(960, 540)
        opacity: status === Image.Ready ? 0.42 : 0.0

        Behavior on opacity { NumberAnimation { duration: 180 } }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: wall.status === Image.Ready ? 0.45 : 0.0
    }

    Canvas {
        id: gridCanvas
        anchors.fill: parent
        antialiasing: false

        Connections {
            target: Theme
            function onTextChanged() { gridCanvas.requestPaint(); }
            function onBgChanged() { gridCanvas.requestPaint(); }
            function onAccentChanged() { gridCanvas.requestPaint(); }
        }

        Connections {
            target: root
            function onStateAccentChanged() { gridCanvas.requestPaint(); }
        }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            const step = 40;
            const major = 160;

            ctx.strokeStyle = root.uiGridColor.toString();
            ctx.lineWidth = 1;
            ctx.beginPath();
            for (let x = 0; x <= width; x += step) {
                ctx.moveTo(x + 0.5, 0);
                ctx.lineTo(x + 0.5, height);
            }
            for (let y = 0; y <= height; y += step) {
                ctx.moveTo(0, y + 0.5);
                ctx.lineTo(width, y + 0.5);
            }
            ctx.stroke();

            ctx.strokeStyle = Qt.rgba(root.stateAccent.r, root.stateAccent.g, root.stateAccent.b, 0.28).toString();
            ctx.beginPath();
            for (let x = major; x < width; x += major) {
                for (let y = major; y < height; y += major) {
                    ctx.moveTo(x - 4, y + 0.5);
                    ctx.lineTo(x + 5, y + 0.5);
                    ctx.moveTo(x + 0.5, y - 4);
                    ctx.lineTo(x + 0.5, y + 5);
                }
            }
            ctx.stroke();
        }
    }

    HalftonePattern {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: 240
        dotColor: root.stateAccent
        dotOpacity: 0.14
        spacing: 9
        dotRadius: 1.4
        fadeRight: true
    }

    // Main content
    Item {
        id: content
        anchors.fill: parent
        x: root.glitchActive ? Math.sin(root.glitchProgress * Math.PI * 6) * (1.0 - root.glitchProgress) * 9 : 0
        opacity: 0

        NumberAnimation {
            id: appear
            target: content
            property: "opacity"
            from: 0
            to: 1
            duration: 220
            easing.type: Easing.OutCubic
        }

        // Four corner registration marks
        Repeater {
            model: [
                { right: false, bottom: false },
                { right: true,  bottom: false },
                { right: false, bottom: true  },
                { right: true,  bottom: true  }
            ]

            delegate: Item {
                required property var modelData
                width: 22
                height: 22
                x: modelData.right ? (content.width - width - 22) : 22
                y: modelData.bottom ? (content.height - height - 22) : 22

                Rectangle {
                    width: parent.width
                    height: root.uiBorder
                    color: Theme.border
                    y: parent.modelData.bottom ? (parent.height - height) : 0
                }
                Rectangle {
                    width: root.uiBorder
                    height: parent.height
                    color: Theme.border
                    x: parent.modelData.right ? (parent.width - width) : 0
                }
            }
        }

        // Top metadata badges (left: host & output)
        Row {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: 28
            anchors.leftMargin: 38
            spacing: 8

            Item {
                implicitWidth: sysBadge.implicitWidth + 20
                implicitHeight: 24

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: root.stateAccentSoft
                    opacity: 0.75
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.text

                    Text {
                        id: sysBadge
                        anchors.centerIn: parent
                        text: "SYS // ARCH-NIRI"
                        color: Theme.contrastOn(parent.color)
                        font.family: Theme.codeTagFont
                        font.pixelSize: Theme.codeTagSize
                        font.bold: true
                        font.letterSpacing: Theme.trackingWide
                    }
                }
            }

            Item {
                implicitWidth: outBadge.implicitWidth + 20
                implicitHeight: 24

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.border
                    opacity: 0.85
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.card
                    clip: true

                    BarModuleHalftone {
                        dotColor: root.stateAccent
                        dotAlpha: 0.35
                        fadeRatio: 0.75
                    }

                    Text {
                        id: outBadge
                        anchors.centerIn: parent
                        text: (root.screenName !== "" ? root.screenName : "OUT-00").toUpperCase()
                        color: Theme.contrastOn(parent.color)
                        font.family: Theme.codeTagFont
                        font.pixelSize: Theme.codeTagSize
                        font.bold: true
                        font.letterSpacing: Theme.trackingWide
                    }
                }
            }
        }

        // Top-right telemetry: MET-01 weather chip + clean lock status
        Row {
            id: topRightRow
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 28
            anchors.rightMargin: 38
            spacing: 8

            // MET-01 weather chip
            Item {
                visible: Weather.loaded
                implicitWidth: weatherRow.implicitWidth + 20
                implicitHeight: 24

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: root.stateAccentSoft
                    opacity: 0.75
                }

                Rectangle {
                    id: weatherInner
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.card
                    clip: true

                    BarModuleHalftone {
                        dotColor: root.stateAccent
                        dotAlpha: 0.38
                        fadeRatio: 0.65
                    }

                    Row {
                        id: weatherRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: Weather.glyph || "󰖐"
                            color: root.stateAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "MET-01 // " + Math.round(Weather.temp) + "°C"
                                + (Weather.condition ? (" // " + Weather.condition.toUpperCase()) : "")
                            color: Theme.contrastOn(weatherInner.color)
                            font.family: Theme.codeTagFont
                            font.pixelSize: Theme.codeTagSize
                            font.bold: true
                            font.letterSpacing: Theme.trackingNormal
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // Clean lock state badge
            Item {
                implicitWidth: statusBadgeRow.implicitWidth + 20
                implicitHeight: 24

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: root.stateAccent
                    opacity: 0.85
                }

                Rectangle {
                    id: statusInner
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.card
                    clip: true

                    Row {
                        id: statusBadgeRow
                        anchors.centerIn: parent
                        spacing: 7

                        Rectangle {
                            width: 7
                            height: 7
                            anchors.verticalCenter: parent.verticalCenter
                            radius: root.uiRadius
                            color: root.isError
                                ? Theme.warn
                                : (root.isUnlocking ? Theme.accentSoft : (LockState.busy ? Theme.highlight : Theme.accent))
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isError
                                ? "警告 // ACCESS DENIED"
                                : (root.isUnlocking
                                    ? "認証完了 // ACCESS GRANTED"
                                    : (LockState.busy ? "認証処理中 // AUTH" : "端末待機中 // STANDBY"))
                            color: Theme.contrastOn(statusInner.color)
                            font.family: root.uiCjkFont
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: Theme.trackingWide
                        }
                    }
                }
            }
        }

        // Central lock card with StudioShutter-style vertical unfold
        Item {
            id: cardWrapper
            anchors.centerIn: parent
            width: 600
            height: mainCard.implicitHeight

            property real shutterProgress: 0.0

            transform: [
                Scale {
                    origin.x: cardWrapper.width / 2
                    origin.y: cardWrapper.height / 2
                    yScale: 0.93 + (0.07 * cardWrapper.shutterProgress)
                },
                Translate {
                    y: (1.0 - cardWrapper.shutterProgress) * 10
                }
            ]

            NumberAnimation {
                id: cardShutterAnim
                target: cardWrapper
                property: "shutterProgress"
                from: 0.0
                to: 1.0
                duration: 220
                easing.type: Easing.OutExpo
            }

            Component.onCompleted: Qt.callLater(function() { cardShutterAnim.restart(); })

            SequentialAnimation {
                id: shake
                NumberAnimation { target: cardWrapper; property: "anchors.horizontalCenterOffset"; to: -14; duration: 45 }
                NumberAnimation { target: cardWrapper; property: "anchors.horizontalCenterOffset"; to: 14; duration: 60 }
                NumberAnimation { target: cardWrapper; property: "anchors.horizontalCenterOffset"; to: -8; duration: 50 }
                NumberAnimation { target: cardWrapper; property: "anchors.horizontalCenterOffset"; to: 8; duration: 50 }
                NumberAnimation { target: cardWrapper; property: "anchors.horizontalCenterOffset"; to: 0; duration: 45 }
            }

            Connections {
                target: LockState
                function onFailed() {
                    shake.restart();
                    if (root.lit.length > 0) {
                        root.drainingError = true;
                        errorDrainTimer.restart();
                    }
                }
            }

            // Hard offset shadow
            Rectangle {
                x: root.uiShadow
                y: root.uiShadow
                width: mainCard.width
                height: mainCard.height
                radius: root.uiRadius
                color: root.stateAccent

                Behavior on color { ColorAnimation { duration: 140 } }
            }

            // Main card container
            Rectangle {
                id: mainCard
                width: parent.width
                implicitHeight: cardCol.implicitHeight + (root.uiBorder * 2)
                radius: root.uiRadius
                color: Theme.card
                border.width: root.uiBorder
                border.color: root.activeStroke
                clip: true

                Behavior on border.color { ColorAnimation { duration: 140 } }

                ColumnLayout {
                    id: cardCol
                    x: root.uiBorder
                    y: root.uiBorder
                    width: parent.width - (root.uiBorder * 2)
                    spacing: 0

                    // Top banner
                    Rectangle {
                        id: surfBg_1
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        radius: root.uiRadius
                        color: root.stateAccent
                        clip: true

                        Behavior on color { ColorAnimation { duration: 140 } }

                        HazardStripe {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: 136
                            stripeColor: Theme.contrastOn(surfBg_1.color)
                            stripeOpacity: 0.22
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                text: root.isError
                                    ? "LCK-01 // 警告 // ACCESS DENIED"
                                    : (root.isUnlocking
                                        ? "LCK-01 // 認証完了 // ACCESS GRANTED"
                                        : "LCK-01 // 認証 // SESSION LOCK")
                                color: Theme.contrastOn(surfBg_1.color)
                                font.family: root.uiCjkFont
                                font.pixelSize: 12
                                font.bold: true
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: Theme.trackingWide
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.isUnlocking ? "SEC-OK" : "SEC-01"
                                color: Theme.contrastOn(surfBg_1.color)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                font.letterSpacing: Theme.trackingWide
                            }
                        }
                    }

                    // 2. Bloque de Reloj y Fecha
                    // Trama de medio tono interna + columna vertical + sello hanko (se mantiene fijo)
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: clockCol.implicitHeight + 36

                        HalftonePattern {
                            anchors.fill: parent
                            dotColor: Theme.text
                            dotOpacity: 0.06
                            spacing: 7
                            dotRadius: 1.0
                        }

                        VerticalStamp {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isError ? "警告" : (LockState.busy ? "認証" : "端末待機")
                            textColor: root.isError ? Theme.warn : Theme.muted
                            barColor: root.stateAccent
                            fontSize: 10
                        }

                        HankoStamp {
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.top: parent.top
                            anchors.topMargin: 14
                            kanji: root.isError ? "拒否" : (LockState.busy ? "検証" : "極秘")
                            stampColor: root.stateAccent
                            stampSize: 32
                            stampRotation: -5
                        }

                        ColumnLayout {
                            id: clockCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 24
                            anchors.rightMargin: 24
                            spacing: 14

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: mainTime.implicitHeight

                                Row {
                                    id: mainTime
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12

                                    FlipDigit {
                                        value: Qt.formatDateTime(clock.date, "HH")
                                        implicitWidth: 146
                                        implicitHeight: 152
                                        fontFamily: Theme.displayFont
                                        fontSize: 124
                                        letterSpacing: 4
                                        textColor: Theme.text
                                        plaqueColor: Theme.bg
                                        seamColor: Theme.card
                                        showPlaque: true
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 16

                                        Rectangle { width: 10; height: 10; radius: root.uiRadius; color: root.stateAccent; Behavior on color { ColorAnimation { duration: 140 } } }
                                        Rectangle { width: 10; height: 10; radius: root.uiRadius; color: root.stateAccent; Behavior on color { ColorAnimation { duration: 140 } } }
                                    }

                                    FlipDigit {
                                        value: Qt.formatDateTime(clock.date, "mm")
                                        implicitWidth: 146
                                        implicitHeight: 152
                                        fontFamily: Theme.displayFont
                                        fontSize: 124
                                        letterSpacing: 4
                                        textColor: Theme.text
                                        plaqueColor: Theme.bg
                                        seamColor: Theme.card
                                        showPlaque: true
                                    }
                                }

                                Column {
                                    anchors.left: mainTime.right
                                    anchors.leftMargin: 14
                                    anchors.bottom: mainTime.bottom
                                    anchors.bottomMargin: 14
                                    spacing: 2

                                    Text {
                                        text: ":" + Qt.formatDateTime(clock.date, "ss")
                                        color: Theme.contrastOn(mainCard.color)
                                        font.family: Theme.displayFont
                                        font.pixelSize: 36
                                        font.letterSpacing: 2
                                        lineHeight: 0.9
                                    }

                                    Text {
                                        text: {
                                            const offsetMin = -clock.date.getTimezoneOffset();
                                            const sign = offsetMin >= 0 ? "+" : "-";
                                            const absMin = Math.abs(offsetMin);
                                            const h = Math.floor(absMin / 60);
                                            const m = absMin % 60;
                                            return m === 0 ? ("UTC" + sign + h) : ("UTC" + sign + h + ":" + String(m).padStart(2, "0"));
                                        }
                                        color: Theme.sub
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        font.letterSpacing: Theme.trackingWide
                                    }

                                    Text {
                                        text: {
                                            const m = new Date().toString().match(/\(([^)]+)\)/);
                                            return (m && m[1] ? m[1] : "LOCAL TIME").toUpperCase();
                                        }
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.bold: true
                                        font.letterSpacing: Theme.trackingNormal
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.uiBorder
                                color: Theme.border
                            }

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: {
                                        const d = clock.date;
                                        return d.getFullYear() + "年"
                                            + String(d.getMonth() + 1).padStart(2, "0") + "月"
                                            + String(d.getDate()).padStart(2, "0") + "日 ("
                                            + root.jpDays[d.getDay()] + ")";
                                    }
                                    color: Theme.sub
                                    font.family: root.uiCjkFont
                                    font.pixelSize: 13
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingWide
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: {
                                        const d = clock.date;
                                        return root.enDays[d.getDay()] + " // "
                                            + String(d.getDate()).padStart(2, "0") + " "
                                            + root.enMonths[d.getMonth()] + " "
                                            + d.getFullYear();
                                    }
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.letterSpacing: Theme.trackingWide
                                }
                            }
                        }
                    }

                    // Thick divider
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.uiBorder
                        color: Theme.border
                    }

                    // User identity and passkey / unlock progress box
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: authCol.implicitHeight + 36

                        ColumnLayout {
                            id: authCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 24
                            anchors.rightMargin: 24
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    implicitWidth: idTag.implicitWidth + 10
                                    implicitHeight: 20
                                    radius: root.uiRadius
                                    color: root.isError ? Theme.warn : (root.isUnlocking ? Theme.accent : Theme.accentSoft)

                                    Text {
                                        id: idTag
                                        anchors.centerIn: parent
                                        text: root.isUnlocking ? "OK" : "ID"
                                        color: Theme.contrastOn(parent.color)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                Text {
                                    text: "USER // " + LockState.displayName.toUpperCase()
                                    color: Theme.contrastOn(mainCard.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingWide
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: root.isUnlocking
                                        ? "[ " + String(Math.round(root.unlockProgress * 100)).padStart(3, "0") + "% ]"
                                        : "[ " + String(root.typed).padStart(2, "0") + " / " + root.capacity + " ]"
                                    color: Theme.contrastOn(mainCard.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: root.isUnlocking || root.typed > 0
                                }
                            }

                            // Dual-mode box: random passkey cells when typing, segmented bar when unlocking
                            Rectangle {
                                id: passBox
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.boxHeight
                                radius: root.uiRadius
                                color: Theme.bg
                                border.width: root.uiBorder
                                border.color: root.isError
                                    ? Theme.warn
                                    : (root.isUnlocking || root.typed > 0 || LockState.busy ? root.stateAccent : Theme.border)
                                clip: true

                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                // Mode A: Random passkey cells with neo-brutalist border
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 4
                                    visible: !root.isUnlocking

                                    Repeater {
                                        model: root.capacity

                                        Item {
                                            id: slot
                                            required property int index
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            readonly property bool filled: root.lit.indexOf(slot.index) >= 0

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 6
                                                height: 6
                                                radius: root.uiRadius
                                                color: Theme.muted
                                                opacity: slot.filled ? 0 : 0.45
                                            }

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: root.uiRadius
                                                color: root.stateAccent
                                                border.width: root.uiBorder
                                                border.color: Theme.text
                                                scale: slot.filled ? 1.0 : 0.0
                                                opacity: slot.filled ? 1.0 : 0.0

                                                Behavior on color { ColorAnimation { duration: 100 } }
                                                Behavior on scale {
                                                    NumberAnimation {
                                                        duration: 110
                                                        easing.type: Easing.OutBack
                                                    }
                                                }
                                                Behavior on opacity {
                                                    NumberAnimation { duration: 80 }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Mode B: Segmented unlock progress bar with matching border
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 4
                                    visible: root.isUnlocking

                                    Repeater {
                                        model: root.capacity

                                        Rectangle {
                                            required property int index
                                            readonly property bool activeBlock: index < root.litUnlockBlocks
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: root.uiRadius
                                            color: activeBlock ? Theme.accent : Theme.cardAlt
                                            border.width: root.uiBorder
                                            border.color: activeBlock ? Theme.text : Theme.border
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    Layout.fillWidth: true
                                    text: root.isUnlocking
                                        ? (root.unlockProgress < 0.55
                                            ? "LCK-01 // 環境復元中 // RESTORING SESSION..."
                                            : "LCK-01 // 起動完了 // WORKSPACE READY")
                                        : (LockState.busy
                                            ? "LCK-01 // 検証中 // VERIFYING..."
                                            : (root.isError
                                                ? "アクセス拒否 // " + LockState.message.toUpperCase()
                                                : "LCK-01 // 入力待機 // ENTER PASSKEY"))
                                    color: Theme.contrastOn(mainCard.color)
                                    font.family: root.uiCjkFont
                                    font.pixelSize: 11
                                    font.bold: root.isError || root.isUnlocking || LockState.busy
                                    font.letterSpacing: Theme.trackingWide
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: root.isUnlocking ? "[ OK ]" : "[ ↵ ENTER ]"
                                    color: Theme.contrastOn(mainCard.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: root.isUnlocking || root.typed > 0
                                    font.letterSpacing: Theme.trackingNormal
                                }
                            }
                        }
                    }
                }

                // Horizontal accent sweep overlay when unlocking
                Rectangle {
                    id: unlockSweepBar
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 3
                    width: 0
                    color: Theme.accentSoft
                    opacity: 0.0
                    visible: opacity > 0.01

                    Connections {
                        target: root
                        function onIsUnlockingChanged() {
                            if (root.isUnlocking) unlockSweepAnim.restart();
                        }
                    }

                    SequentialAnimation {
                        id: unlockSweepAnim
                        PropertyAction { target: unlockSweepBar; property: "width"; value: 0 }
                        PropertyAction { target: unlockSweepBar; property: "opacity"; value: 1.0 }
                        NumberAnimation {
                            target: unlockSweepBar
                            property: "width"
                            from: 0
                            to: mainCard.width
                            duration: 480
                            easing.type: Easing.OutExpo
                        }
                        NumberAnimation {
                            target: unlockSweepBar
                            property: "opacity"
                            from: 1.0
                            to: 0.0
                            duration: 160
                            easing.type: Easing.InCubic
                        }
                    }
                }
            }
        }

        // Top-right (below STANDBY): Fixed-size MED-01 media card with infinite marquee
        Item {
            id: mediaModule
            visible: root.mprisPlayer !== null
            anchors.top: topRightRow.bottom
            anchors.right: topRightRow.right
            anchors.topMargin: 8
            width: 296
            height: 50

            readonly property bool isPlaying: root.mprisPlayer !== null && root.mprisPlayer.isPlaying
            readonly property string trackTitleText: {
                if (!root.mprisPlayer) return "";
                const t = (root.mprisPlayer.trackTitle || "").trim();
                return t !== "" ? t.toUpperCase() : (root.mprisPlayer.identity || "MEDIA").toUpperCase();
            }
            readonly property string trackArtistText: {
                if (!root.mprisPlayer) return "";
                const a = (root.mprisPlayer.trackArtist || "").trim();
                return a !== "" ? ("MED-01 // " + a) : "MED-01 // PLAYING";
            }
            readonly property real textViewportW: 152
            readonly property real loopGap: 24

            TextMetrics {
                id: titleMetrics
                font.family: Theme.codeTagFont
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: Theme.trackingTight
                text: mediaModule.trackTitleText
            }

            TextMetrics {
                id: artistMetrics
                font.family: Theme.fontFamily
                font.pixelSize: 8
                text: mediaModule.trackArtistText
            }

            readonly property real rawTitleW: Math.ceil(titleMetrics.advanceWidth)
            readonly property real rawArtistW: Math.ceil(artistMetrics.advanceWidth)
            readonly property bool titleOverflow: rawTitleW > textViewportW
            readonly property bool artistOverflow: rawArtistW > textViewportW

            Rectangle {
                anchors.fill: parent
                radius: root.uiRadius
                color: "transparent"
                border.width: 1
                border.color: mediaModule.isPlaying ? root.stateAccent : Theme.border
                opacity: 0.85
            }

            Rectangle {
                id: mediaInner
                anchors.fill: parent
                anchors.margins: 3
                radius: root.uiRadius
                color: Theme.card
                clip: true

                readonly property color fgMain: Theme.contrastOn(color)
                readonly property color fgSub: Qt.rgba(fgMain.r, fgMain.g, fgMain.b, 0.72)

                BarModuleHalftone {
                    dotColor: root.stateAccent
                    dotAlpha: 0.34
                    fadeRatio: 0.55
                }

                RowLayout {
                    id: mediaRow
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 7

                    // 0px radius album art or fallback glyph
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: root.uiRadius
                        color: Theme.cardAlt
                        border.width: 1
                        border.color: Theme.border
                        clip: true

                        Image {
                            id: coverImg
                            anchors.fill: parent
                            source: (root.mprisPlayer && root.mprisPlayer.trackArtUrl) ? root.mprisPlayer.trackArtUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            visible: status === Image.Ready
                        }

                        Text {
                            visible: coverImg.status !== Image.Ready
                            anchors.centerIn: parent
                            text: "󰎈"
                            color: root.stateAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }
                    }

                    // Fixed-width track metadata with infinite marquee
                    ColumnLayout {
                        Layout.preferredWidth: mediaModule.textViewportW
                        Layout.maximumWidth: mediaModule.textViewportW
                        spacing: 2

                        // Title infinite marquee viewport
                        Item {
                            id: titleViewport
                            Layout.fillWidth: true
                            Layout.preferredHeight: 13
                            clip: true

                            property real scrollX: 0

                            function resetScroll() {
                                titleMarquee.stop();
                                scrollX = 0;
                                if (mediaModule.visible && mediaModule.isPlaying && mediaModule.titleOverflow)
                                    titleMarquee.restart();
                            }

                            Connections {
                                target: mediaModule
                                function onTrackTitleTextChanged() { titleViewport.resetScroll(); }
                                function onIsPlayingChanged() { titleViewport.resetScroll(); }
                                function onVisibleChanged() { titleViewport.resetScroll(); }
                            }

                            SequentialAnimation {
                                id: titleMarquee
                                running: mediaModule.visible && mediaModule.isPlaying && mediaModule.titleOverflow
                                loops: Animation.Infinite

                                PauseAnimation { duration: 1000 }
                                NumberAnimation {
                                    target: titleViewport
                                    property: "scrollX"
                                    from: 0
                                    to: -(mediaModule.rawTitleW + mediaModule.loopGap)
                                    duration: Math.max(2200, (mediaModule.rawTitleW + mediaModule.loopGap) * 26)
                                    easing.type: Easing.Linear
                                }
                                PropertyAction { target: titleViewport; property: "scrollX"; value: 0 }
                            }

                            Row {
                                x: titleViewport.scrollX
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: mediaModule.loopGap

                                Text {
                                    text: mediaModule.trackTitleText
                                    color: mediaInner.fgMain
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingTight
                                }

                                Text {
                                    visible: mediaModule.titleOverflow
                                    text: mediaModule.trackTitleText
                                    color: mediaInner.fgMain
                                    font.family: Theme.codeTagFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: Theme.trackingTight
                                }
                            }
                        }

                        // Artist infinite marquee viewport
                        Item {
                            id: artistViewport
                            Layout.fillWidth: true
                            Layout.preferredHeight: 11
                            clip: true

                            property real scrollX: 0

                            function resetScroll() {
                                artistMarquee.stop();
                                scrollX = 0;
                                if (mediaModule.visible && mediaModule.isPlaying && mediaModule.artistOverflow)
                                    artistMarquee.restart();
                            }

                            Connections {
                                target: mediaModule
                                function onTrackArtistTextChanged() { artistViewport.resetScroll(); }
                                function onIsPlayingChanged() { artistViewport.resetScroll(); }
                                function onVisibleChanged() { artistViewport.resetScroll(); }
                            }

                            SequentialAnimation {
                                id: artistMarquee
                                running: mediaModule.visible && mediaModule.isPlaying && mediaModule.artistOverflow
                                loops: Animation.Infinite

                                PauseAnimation { duration: 1200 }
                                NumberAnimation {
                                    target: artistViewport
                                    property: "scrollX"
                                    from: 0
                                    to: -(mediaModule.rawArtistW + mediaModule.loopGap)
                                    duration: Math.max(2400, (mediaModule.rawArtistW + mediaModule.loopGap) * 28)
                                    easing.type: Easing.Linear
                                }
                                PropertyAction { target: artistViewport; property: "scrollX"; value: 0 }
                            }

                            Row {
                                x: artistViewport.scrollX
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: mediaModule.loopGap

                                Text {
                                    text: mediaModule.trackArtistText
                                    color: mediaInner.fgSub
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                }

                                Text {
                                    visible: mediaModule.artistOverflow
                                    text: mediaModule.trackArtistText
                                    color: mediaInner.fgSub
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                }
                            }
                        }
                    }

                    // Tactile transport buttons
                    Row {
                        spacing: 3

                        Repeater {
                            model: [
                                { id: "prev", glyph: "󰒮" },
                                { id: "play", glyph: mediaModule.isPlaying ? "󰏤" : "󰐊" },
                                { id: "next", glyph: "󰒭" }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                width: 22
                                height: 22
                                radius: root.uiRadius
                                color: mBtnHover.containsMouse ? root.stateAccent : Theme.cardAlt
                                border.width: 1
                                border.color: mBtnHover.containsMouse ? root.stateAccent : Theme.border

                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                transform: Translate {
                                    y: mBtnHover.pressed ? 1 : (mBtnHover.containsMouse ? -1 : 0)
                                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.glyph
                                    color: Theme.contrastOn(parent.color)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }

                                MouseArea {
                                    id: mBtnHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!root.mprisPlayer) return;
                                        if (modelData.id === "prev" && root.mprisPlayer.canGoPrevious) root.mprisPlayer.previous();
                                        else if (modelData.id === "play" && root.mprisPlayer.canTogglePlaying) root.mprisPlayer.togglePlaying();
                                        else if (modelData.id === "next" && root.mprisPlayer.canGoNext) root.mprisPlayer.next();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom-center telemetry bar (unified double-frame + halftone)
        Row {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 28
            spacing: 10

            Item {
                implicitWidth: lockChipRow.implicitWidth + 24
                implicitHeight: 30

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: root.isError ? Theme.warn : (root.isUnlocking ? Theme.accent : Theme.border)
                    opacity: 0.85
                }

                Rectangle {
                    id: surfBg_2
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.card
                    clip: true

                    BarModuleHalftone {
                        dotColor: root.stateAccent
                        dotAlpha: 0.36
                        fadeRatio: 0.65
                    }

                    Row {
                        id: lockChipRow
                        anchors.centerIn: parent
                        spacing: 7

                        Text {
                            text: root.isUnlocking ? "" : ""
                            color: root.stateAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.isUnlocking
                                ? "解除中 // UNLOCKING"
                                : (LockState.busy ? "検証中 // BUSY" : "ロック中 // LOCKED")
                            color: Theme.contrastOn(surfBg_2.color)
                            font.family: root.uiCjkFont
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: Theme.trackingWide
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            Item {
                visible: CapsLock.active && !root.isUnlocking
                implicitWidth: capsRow.implicitWidth + 24
                implicitHeight: 30

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.warn
                }

                Rectangle {
                    id: surfBg_3
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.warn
                    clip: true

                    BarModuleHalftone {
                        dotColor: Theme.contrastOn(surfBg_3.color)
                        dotAlpha: 0.35
                        fadeRatio: 0.65
                    }

                    Row {
                        id: capsRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "󰪛"
                            color: Theme.contrastOn(surfBg_3.color)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "KBD-01 // CAPS ON"
                            color: Theme.contrastOn(surfBg_3.color)
                            font.family: Theme.codeTagFont
                            font.pixelSize: Theme.codeTagSize
                            font.bold: true
                            font.letterSpacing: Theme.trackingWide
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            Item {
                id: batChipWrap
                readonly property var bat: UPower.displayDevice
                readonly property int pct: bat ? Math.round(bat.percentage * 100) : 0
                readonly property bool charging: bat && bat.state === UPowerDeviceState.Charging
                readonly property bool crit: pct <= 15 && !charging
                readonly property bool low: pct <= 30 && !charging
                readonly property int litBlocks: Math.max(0, Math.min(5, Math.ceil(pct / 20)))

                visible: bat && bat.isPresent && bat.isLaptopBattery
                implicitWidth: batRow.implicitWidth + 24
                implicitHeight: 30

                Rectangle {
                    anchors.fill: parent
                    radius: root.uiRadius
                    color: "transparent"
                    border.width: 1
                    border.color: batChipWrap.crit ? Theme.warn : (batChipWrap.low ? Theme.accentWarn2 : Theme.border)
                    opacity: 0.85
                }

                Rectangle {
                    id: batChip
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: root.uiRadius
                    color: Theme.card
                    clip: true

                    BarModuleHalftone {
                        dotColor: batChipWrap.crit ? Theme.warn : (batChipWrap.low ? Theme.accentWarn2 : root.stateAccent)
                        dotAlpha: 0.35
                        fadeRatio: 0.65
                    }

                    Row {
                        id: batRow
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: batChipWrap.charging ? "" : "PWR"
                            color: Theme.contrastOn(batChip.color)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Row {
                            spacing: 3
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                                model: 5
                                Rectangle {
                                    required property int index
                                    width: 7
                                    height: 11
                                    radius: root.uiRadius
                                    color: index < batChipWrap.litBlocks
                                        ? (batChipWrap.crit ? Theme.warn : (batChipWrap.low ? Theme.accentWarn2 : Theme.accentSoft))
                                        : Theme.cardAlt
                                }
                            }
                        }

                        Text {
                            text: batChipWrap.pct + "%"
                            color: Theme.contrastOn(batChip.color)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }
        }

        // Bottom-right: Two-click confirmed power controls (SUSPEND / REBOOT / POWEROFF)
        Row {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.bottomMargin: 28
            anchors.rightMargin: 38
            spacing: 6

            Repeater {
                model: [
                    { id: "suspend",  glyph: "󰤄", label: "SLP" },
                    { id: "reboot",   glyph: "󰜉", label: "RBT" },
                    { id: "poweroff", glyph: "󰐥", label: "OFF" }
                ]

                delegate: Item {
                    id: pwrBtn
                    required property var modelData
                    readonly property bool armed: root.armedPowerAction === modelData.id
                    readonly property bool hot: armed || pwrHover.containsMouse
                    readonly property color btnAccent: armed ? Theme.warn : root.stateAccent

                    implicitWidth: pwrBtnRow.implicitWidth + 18
                    implicitHeight: 30

                    Behavior on implicitWidth {
                        NumberAnimation { duration: Theme.animFast; easing.type: Theme.easeOut }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: root.uiRadius
                        color: "transparent"
                        border.width: 1
                        border.color: pwrBtn.btnAccent
                        opacity: pwrBtn.hot ? 1.0 : 0.65

                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                    }

                    Rectangle {
                        id: pwrInner
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: root.uiRadius
                        color: pwrBtn.hot ? pwrBtn.btnAccent : Theme.card
                        clip: true

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        BarModuleHalftone {
                            dotColor: pwrBtn.hot ? Theme.contrastOn(pwrInner.color) : pwrBtn.btnAccent
                            dotAlpha: pwrBtn.hot ? 0.42 : 0.34
                            fadeRatio: 0.75
                        }

                        Row {
                            id: pwrBtnRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text: pwrBtn.modelData.glyph
                                color: pwrBtn.hot ? Theme.contrastOn(pwrInner.color) : (pwrBtn.modelData.id === "poweroff" ? Theme.warn : Theme.contrastOn(pwrInner.color))
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: pwrBtn.armed ? "CONFIRM?" : pwrBtn.modelData.label
                                color: Theme.contrastOn(pwrInner.color)
                                font.family: Theme.codeTagFont
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: Theme.trackingTight
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    // Hover scale, tactile offset, and hard shadow for power actions
                    z: pwrHover.containsMouse ? 4 : (pwrBtn.armed ? 2 : 0)
                    scale: pwrHover.pressed ? 0.97 : (pwrHover.containsMouse ? 1.04 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                    transform: Translate {
                        id: pwrTactileTx
                        x: pwrHover.pressed ? 1 : (pwrHover.containsMouse ? -1 : 0)
                        y: pwrHover.pressed ? 1 : (pwrHover.containsMouse ? -1 : 0)
                        Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
                        Behavior on y { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        z: -1
                        x: 1 - pwrTactileTx.x
                        y: 1 - pwrTactileTx.y
                        width: parent.width
                        height: parent.height
                        radius: root.uiRadius
                        color: (pwrBtn.armed || pwrHover.containsMouse)
                            ? (pwrBtn.modelData.id === "poweroff" ? Theme.warn : Theme.accent)
                            : Theme.border
                        opacity: (pwrBtn.armed || pwrHover.containsMouse) ? 0.80 : 0.45
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    }

                    MouseArea {
                        id: pwrHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.triggerPowerAction(pwrBtn.modelData.id)
                    }
                }
            }
        }
    }

    // GPU-accelerated CRT glitch bands (0% CPU at idle)
    Item {
        id: glitchOverlay
        anchors.fill: parent
        z: 99
        visible: root.glitchActive
        opacity: 1.0 - root.glitchProgress

        Rectangle {
            y: parent.height * (0.14 + root.glitchProgress * 0.08)
            x: parent.width * (0.04 * Math.sin(root.glitchProgress * 18))
            width: parent.width
            height: 3
            color: Theme.accent
            opacity: 0.45
        }

        Rectangle {
            y: parent.height * (0.36 - root.glitchProgress * 0.06)
            x: parent.width * (0.12 - 0.05 * Math.cos(root.glitchProgress * 15))
            width: parent.width * 0.76
            height: 8
            color: Theme.text
            opacity: 0.20
        }

        Rectangle {
            y: parent.height * (0.52 + root.glitchProgress * 0.11)
            x: 0
            width: parent.width
            height: 2
            color: Theme.accent
            opacity: 0.65
        }

        Rectangle {
            y: parent.height * (0.68 - root.glitchProgress * 0.09)
            x: parent.width * (0.22 + 0.06 * Math.sin(root.glitchProgress * 21))
            width: parent.width * 0.60
            height: 6
            color: Theme.bg
            opacity: 0.78
        }

        Rectangle {
            y: parent.height * (0.84 - root.glitchProgress * 0.05)
            x: parent.width * 0.05
            width: parent.width * 0.88
            height: 3
            color: Theme.text
            opacity: 0.26
        }
    }
}
