import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: frameWindow

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: emptyRegion

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-screen-frame"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property string screenName: screen ? screen.name : ""
    readonly property bool frameEnabled: {
        const _p = Displays.primary;
        const _o = Displays.outputs;
        const _c = Displays.count;
        return Displays.shouldShowBar(screenName);
    }

    readonly property real topJoinY: Math.max(0, Theme.barHeight - Theme.borderWidth)
    readonly property bool osdOnThisScreen: Niri.activeOsdWidth > 0
        && (Niri.activeOsdScreen === "" || Niri.activeOsdScreen === screenName)
    readonly property bool ribbonOnThisScreen: Niri.activeRibbonWidth > 0
        && (Niri.activeRibbonScreen === "" || Niri.activeRibbonScreen === screenName)
    readonly property bool bottomCutActive: osdOnThisScreen || ribbonOnThisScreen
    // Fallback to 0 to avoid assigning undefined to real on initial load
    readonly property real bottomCutLeft: osdOnThisScreen
        ? Math.max(0, (width - (Niri.activeOsdWidth || 0)) / 2)
        : Math.max(0, Niri.activeRibbonX || 0)
    readonly property real bottomCutWidth: osdOnThisScreen
        ? (Niri.activeOsdWidth || 0)
        : (Niri.activeRibbonWidth || 0)

    visible: frameEnabled && frameContainer.opacity > 0.01

    Region { id: emptyRegion }

    Item {
        id: frameContainer
        anchors.fill: parent
        opacity: Niri.overviewOpen ? 0.0 : 1.0

        Behavior on opacity {
            NumberAnimation { duration: Theme.animMedium }
        }

        // Left screen edge aligned with bar bottom border
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.topMargin: frameWindow.topJoinY
            anchors.bottom: parent.bottom
            width: Theme.borderWidth
            color: Theme.text

            Behavior on color { ColorAnimation { duration: Theme.animMedium } }
        }

        // Right screen edge aligned with bar bottom border
        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: frameWindow.topJoinY
            anchors.bottom: parent.bottom
            width: Theme.borderWidth
            color: Theme.text

            Behavior on color { ColorAnimation { duration: Theme.animMedium } }
        }

        // Continuous bottom border when OSD is hidden
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.borderWidth
            color: Theme.text
            visible: !frameWindow.bottomCutActive

            Behavior on color { ColorAnimation { duration: Theme.animMedium } }
        }

        // Left bottom border segment when OSD emerges from the frame
        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: frameWindow.bottomCutLeft
            height: Theme.borderWidth
            color: Theme.text
            visible: frameWindow.bottomCutActive
        }

        // Right bottom border segment when OSD emerges from the frame
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: frameWindow.bottomCutLeft + frameWindow.bottomCutWidth
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.borderWidth
            color: Theme.text
            visible: frameWindow.bottomCutActive
        }
    }
}
