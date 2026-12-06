import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../services"
import "./arch"
import "./workspaces"
import "./media"
import "./clock"
import "./battery"
import "./network"
import "./bluetooth"
import "./audio"
import "./notifications"
import "./nightlight"
import "./displays"
import "./capture"
import "./packages"

PanelWindow {
    id: barWindow

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-bar"

    readonly property string screenName: screen ? screen.name : ""
    readonly property bool drawerOnThisScreen: Niri.activeBarMenu !== ""
        && Niri.activeBarDrawerWidth > 0
        && (Niri.activeBarDrawerScreen === "" || Niri.activeBarDrawerScreen === screenName)

    readonly property bool barEnabled: {
        const _p = Displays.primary;
        const _o = Displays.outputs;
        const _c = Displays.count;
        return Displays.shouldShowBar(screenName);
    }

    visible: barEnabled
    exclusiveZone: (barEnabled && !Niri.overviewOpen) ? Theme.barHeight : 0

    // Trigger bottom accent sweep whenever dynamic wallpaper accent changes
    Connections {
        target: Theme
        function onAccentChanged() {
            accentSweepAnim.restart();
        }
    }

    Item {
        id: barSlideContainer
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        y: Niri.overviewOpen ? -height : 0
        opacity: Niri.overviewOpen ? 0.0 : 1.0
        visible: opacity > 0.01

        Behavior on y {
            NumberAnimation {
                duration: Theme.animSlow
                easing.type: Niri.overviewOpen ? Theme.easeIn : Theme.easeSmooth
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.animMedium }
        }

        // Solid bar background, top accent hairline, and segmented bottom border
        Rectangle {
            id: barBg
            anchors.fill: parent
            color: Theme.bg

            Behavior on color {
                ColorAnimation { duration: Theme.animMedium }
            }

            // Continuous bottom border kept always visible to prevent left-edge flicker
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Theme.borderWidth
                color: Theme.text

                Behavior on color { ColorAnimation { duration: Theme.animMedium } }
            }

            // Bottom accent sweep overlay on wallpaper/theme change
            Rectangle {
                id: accentSweepBar
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: Theme.borderWidth
                width: 0
                color: Theme.accent
                opacity: 0.0
                visible: opacity > 0.01

                SequentialAnimation {
                    id: accentSweepAnim
                    PropertyAction { target: accentSweepBar; property: "width"; value: 0 }
                    PropertyAction { target: accentSweepBar; property: "opacity"; value: 1.0 }
                    NumberAnimation {
                        target: accentSweepBar
                        property: "width"
                        from: 0
                        to: barBg.width
                        duration: 280
                        easing.type: Easing.OutExpo
                    }
                    NumberAnimation {
                        target: accentSweepBar
                        property: "opacity"
                        from: 1.0
                        to: 0.0
                        duration: 140
                        easing.type: Easing.InCubic
                    }
                }
            }

            // Seam cutout matching active drawer opening
            Rectangle {
                x: Math.max(0, Niri.activeBarDrawerX)
                anchors.bottom: parent.bottom
                width: barWindow.drawerOnThisScreen ? Math.max(0, Niri.activeBarDrawerWidth) : 0
                height: Theme.borderWidth
                color: Theme.bg
                visible: width > 0

                Behavior on color { ColorAnimation { duration: Theme.animMedium } }
            }
        }

        // Left modules: launcher icon, workspaces, now playing
        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
            spacing: 8

            ArchIcon {}

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 14
                color: Theme.border
                opacity: 0.75
            }

            Workspaces { screenName: barWindow.screenName }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 14
                color: Theme.border
                opacity: 0.75
            }

            NowPlaying {}
        }

        // Center-left utility group: UTL badge, capture, night light, external displays
        RowLayout {
            anchors.right: clockWidget.left
            anchors.rightMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
            spacing: 4

            PackagesIcon {}
            CaptureIcon {}
            NightLight {}
            DisplayIcon {}
        }

        // Center module: clock and separate Pomodoro mini-module
        Clock {
            id: clockWidget
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -1
        }

        // Separate Pomodoro pill placed to the right with a small gap
        PomodoroPill {
            id: pomodoroPill
            anchors.left: clockWidget.right
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
        }

        // Right modules: notifications | connectivity & power
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
            spacing: 4

            NotificationIcon {}

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 14
                Layout.leftMargin: 2
                Layout.rightMargin: 2
                color: Theme.border
                opacity: 0.75
            }

            Bluetooth {}
            Audio {}
            Battery {}
            Network {}
        }
    }
}
