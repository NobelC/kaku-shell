import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../services"
import "."

PanelWindow {
    id: dockWindow

    anchors {
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: isShown ? dockRegion : emptyRegion

    WlrLayershell.namespace: "quickshell-ribbon"

    Region { id: emptyRegion }
    Region { id: dockRegion; item: dockBody }

    readonly property int dockHeight: 44
    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 3
    readonly property int horizontalPadding: 14
    readonly property int bodyWidth: Math.max(84, iconsRow.implicitWidth + horizontalPadding * 2)
    readonly property int totalWidth: bodyWidth + shadowSize

    implicitHeight: dockHeight + 6
    visible: true

    property bool isShown: false

    Timer {
        id: hideTimer
        interval: 1400
        onTriggered: {
            if (!hoverArea.containsMouse) {
                dockWindow.isShown = false;
            }
        }
    }

    Connections {
        target: Niri

        function onOverviewOpenChanged() {
            if (Niri.overviewOpen) {
                hideTimer.stop();
                dockWindow.isShown = false;
            }
        }

        function onLauncherOpenChanged() {
            if (Niri.launcherOpen) {
                hideTimer.stop();
                dockWindow.isShown = false;
            }
        }

        function onRibbonActivity() {
            if (Niri.launcherOpen || Niri.suppressDock || Niri.overviewOpen || Privacy.active) {
                dockWindow.isShown = false;
                return;
            }

            if (Niri.activeRibbonWindows.length > 0) {
                dockWindow.isShown = true;
                hideTimer.restart();
            } else {
                dockWindow.isShown = false;
            }
        }

        function onActiveRibbonWindowsChanged() {
            if (Niri.activeRibbonWindows.length === 0) {
                dockWindow.isShown = false;
            }
        }
    }

    Connections {
        target: Privacy
        function onActiveChanged() {
            if (Privacy.active) {
                hideTimer.stop();
                dockWindow.isShown = false;
            }
        }
    }

    Item {
        id: dockContainer
        width: dockWindow.totalWidth
        height: dockWindow.dockHeight
        anchors.horizontalCenter: parent.horizontalCenter

        y: dockWindow.isShown ? (parent.height - height) : parent.height

        Behavior on y {
            NumberAnimation {
                id: slideAnim
                duration: Theme.animMedium
                easing.type: Theme.easeOut
            }
        }

        Behavior on width {
            NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeSmooth }
        }

        function syncRibbonSeam() {
            if (dockWindow.isShown || y < (parent.height - 0.5)) {
                Niri.activeRibbonScreen = (dockWindow.screen && dockWindow.screen.name) ? dockWindow.screen.name : "";
                Niri.activeRibbonX = dockContainer.x + Theme.borderWidth;
                Niri.activeRibbonWidth = Math.max(0, dockWindow.bodyWidth - (Theme.borderWidth * 2));
            } else {
                Niri.activeRibbonWidth = 0;
                Niri.activeRibbonScreen = "";
            }
        }

        onXChanged: syncRibbonSeam()
        onYChanged: syncRibbonSeam()
        onWidthChanged: syncRibbonSeam()

        // Hard offset shadow (lado derecho)
        Rectangle {
            x: dockWindow.shadowSize
            y: dockWindow.shadowSize
            width: dockWindow.bodyWidth
            height: dockWindow.dockHeight - dockWindow.shadowSize
            radius: Theme.radius
            color: Theme.accent
        }

        // Main dock container (extruido desde el borde inferior)
        Rectangle {
            id: dockBody
            x: 0
            y: 0
            width: dockWindow.bodyWidth
            height: dockWindow.dockHeight
            radius: Theme.radius
            color: Theme.card

            // Top border matching ScreenFrame
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Theme.borderWidth
                color: Theme.text

                Behavior on color { ColorAnimation { duration: Theme.animMedium } }
            }

            // Left border matching ScreenFrame
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Theme.borderWidth
                color: Theme.text

                Behavior on color { ColorAnimation { duration: Theme.animMedium } }
            }

            // Right border matching ScreenFrame
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: Theme.borderWidth
                color: Theme.text

                Behavior on color { ColorAnimation { duration: Theme.animMedium } }
            }
        }

        Row {
            id: iconsRow
            anchors.centerIn: dockBody
            anchors.verticalCenterOffset: 1
            spacing: 8

            Repeater {
                model: Niri.activeRibbonWindows

                delegate: Item {
                    id: appTile
                    required property var modelData
                    readonly property bool isFocused: modelData.is_focused
                    readonly property bool isActive: isFocused || tileMouse.containsMouse
                    readonly property color activeColor: Theme.accent

                    width: 28
                    height: 28

                    // Outer 1px frame shown when focused or hovered
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius
                        color: "transparent"
                        border.width: 1
                        border.color: appTile.activeColor
                        opacity: appTile.isActive ? 1.0 : 0.0

                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                    }

                    // Inner fill separated by a 3px gap
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Theme.radius
                        color: appTile.isActive ? appTile.activeColor : Theme.card
                        border.width: appTile.isActive ? 0 : 1
                        border.color: Theme.border

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: AppGlyphs.resolve(appTile.modelData.app_id, appTile.modelData.title)
                        color: appTile.isActive ? Theme.contrastOn(Theme.bg) : Theme.sub
                        font.family: Theme.fontFamily
                        font.pixelSize: 14

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        enabled: dockWindow.isShown
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Niri.focusWindow(appTile.modelData.id)
                    }
                }
            }
        }

        MouseArea {
            id: hoverArea
            anchors.fill: dockBody
            enabled: dockWindow.isShown && !Niri.launcherOpen && !Niri.suppressDock && !Niri.overviewOpen && !Privacy.active
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onExited: hideTimer.restart()
        }
    }
}
