import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: drawerWindow

    required property string menuName
    required property real contentHeight
    property real panelWidth: 340
    property real rightOffset: 12
    property bool centered: false
    property bool anchorToIcon: false
    property bool flushHeader: false

    property bool _ready: false
    Component.onCompleted: _ready = true

    readonly property bool isOpen: _ready && Niri.activeBarMenu === menuName
    readonly property int shadowSize: Theme.shadowOffset !== undefined ? Theme.shadowOffset : 6
    readonly property real effectiveWidth: width > 0 ? Math.min(panelWidth, Math.max(240, width - shadowSize - 16)) : panelWidth
    readonly property real topPad: flushHeader ? 0 : 14
    readonly property real totalInnerPad: flushHeader ? (14 + Theme.borderWidth) : ((14 + Theme.borderWidth) * 2)
    readonly property real targetHeight: height > 0 ? Math.min(contentHeight + totalInnerPad, Math.max(120, height - shadowSize - 8)) : (contentHeight + totalInnerPad)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Keep drawer window clear of left and right outer screen frame borders
    margins {
        top: drawerWindow.flushHeader ? (Theme.barHeight - Theme.borderWidth) : Theme.barHeight
        left: Theme.borderWidth
        right: Theme.borderWidth
    }

    color: "transparent"
    visible: isOpen || drawerContainer.height > 0.5
    exclusionMode: ExclusionMode.Ignore
    mask: isOpen ? null : emptyRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bar-drawer"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    default property alias body: innerContent.data

    onIsOpenChanged: {
        if (isOpen) {
            keyScope.forceActiveFocus();
        }
    }

    Region { id: emptyRegion }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        enabled: drawerWindow.isOpen || drawerContainer.height > 0.5
        focus: drawerWindow.isOpen

        Keys.onEscapePressed: event => {
            if (!drawerWindow.isOpen) return;
            Niri.closeBarMenu();
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            enabled: drawerWindow.isOpen
            onClicked: Niri.closeBarMenu()
        }

        Item {
            id: drawerContainer
            readonly property bool useAnchor: drawerWindow.anchorToIcon && Niri.activeBarAnchorX >= 0
            readonly property real sidePad: Theme.borderWidth + drawerWindow.shadowSize + 4
            readonly property bool useCenter: drawerWindow.centered || (drawerWindow.anchorToIcon && Niri.activeBarAnchorX < 0)
            readonly property real screenW: drawerWindow.width > 0
                ? drawerWindow.width
                : (drawerWindow.screen ? drawerWindow.screen.width : 1920)
            readonly property real anchoredLeft: Math.max(sidePad,
                Math.min(screenW - drawerWindow.effectiveWidth - sidePad, Niri.activeBarAnchorX - (drawerWindow.effectiveWidth / 2))
            )

            anchors.top: parent.top
            anchors.left: useAnchor ? parent.left : undefined
            anchors.leftMargin: useAnchor ? anchoredLeft : 0
            anchors.right: (!useCenter && !useAnchor) ? parent.right : undefined
            anchors.rightMargin: (!useCenter && !useAnchor) ? Math.max(sidePad, drawerWindow.rightOffset) : 0
            anchors.horizontalCenter: useCenter ? parent.horizontalCenter : undefined            //We avoid recalculation every time a new element appears in the expandable panels
            property bool _animatingOpenClose: false

            Connections {
                target: drawerWindow
                function onIsOpenChanged() {
                    drawerContainer._animatingOpenClose = true;
                    animResetTimer.restart();
                }
            }

            Timer {
                id: animResetTimer
                interval: 230
                onTriggered: drawerContainer._animatingOpenClose = false
            }

            width: drawerWindow.effectiveWidth + drawerWindow.shadowSize
            height: (drawerWindow.isOpen && drawerWindow.width > 0) ? (drawerWindow.targetHeight + drawerWindow.shadowSize) : 0
            visible: height > 0.5 && drawerWindow.width > 0
            clip: true

            Behavior on height {
                enabled: drawerContainer._animatingOpenClose
                NumberAnimation {
                    duration: drawerWindow.isOpen ? 220 : 160
                    easing.type: drawerWindow.isOpen ? Easing.OutExpo : Easing.InCubic
                }
            }
            // Update seam gap on state and horizontal geometry changes instead of every height tick
            function syncSeamGap() {
                if (drawerWindow.isOpen) {
                    const fullW = drawerWindow.screen
                        ? Math.max(0, drawerWindow.screen.width - (Theme.borderWidth * 2))
                        : drawerWindow.width;
                    if (fullW < drawerContainer.width) return;
                    const resolvedX = useCenter
                        ? Math.round((fullW - drawerContainer.width) / 2)
                        : (useAnchor ? anchoredLeft : Math.max(0, fullW - drawerContainer.width - Math.max(sidePad, drawerWindow.rightOffset)));
                    Niri.activeBarDrawerScreen = (drawerWindow.screen && drawerWindow.screen.name) ? drawerWindow.screen.name : "";
                    Niri.activeBarDrawerX = Theme.borderWidth + Math.max(0, resolvedX) + Theme.borderWidth;
                    Niri.activeBarDrawerWidth = Math.max(0, drawerWindow.effectiveWidth - (Theme.borderWidth * 2));
                } else if (!drawerWindow.isOpen && Niri.activeBarMenu === "") {
                    Niri.activeBarDrawerWidth = 0;
                    Niri.activeBarDrawerScreen = (drawerWindow.screen && drawerWindow.screen.name) ? drawerWindow.screen.name : "";
                }
            }

            onXChanged: syncSeamGap()
            onWidthChanged: syncSeamGap()
            Connections {
                target: drawerWindow
                function onIsOpenChanged() {
                    drawerContainer.syncSeamGap();
                }
            }

            // Hard offset shadow
            Rectangle {
                x: drawerWindow.shadowSize
                y: drawerWindow.shadowSize
                width: drawerWindow.effectiveWidth
                height: Math.max(0, drawerContainer.height - drawerWindow.shadowSize)
                radius: Theme.radius
                color: Theme.wallpaperText
            }

            // Drawer surface without top border so it merges with the bar
            Rectangle {
                id: drawerBody
                x: 0
                y: 0
                width: drawerWindow.effectiveWidth
                height: Math.max(0, drawerContainer.height - drawerWindow.shadowSize)
                radius: Theme.radius
                color: Theme.bg

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Theme.borderWidth
                    color: Theme.text
                    Behavior on color { ColorAnimation { duration: Theme.animMedium } }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Theme.borderWidth
                    color: Theme.text
                    Behavior on color { ColorAnimation { duration: Theme.animMedium } }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Theme.borderWidth
                    color: Theme.text
                    Behavior on color { ColorAnimation { duration: Theme.animMedium } }
                }
            }

            MouseArea {
                anchors.fill: drawerBody
            }

            Item {
                id: innerContent
                visible: drawerContainer.visible
                anchors {
                    bottom: drawerBody.bottom
                    left: drawerBody.left
                    right: drawerBody.right
                    bottomMargin: 14 + Theme.borderWidth
                    leftMargin: drawerWindow.flushHeader ? Theme.borderWidth : (14 + Theme.borderWidth)
                    rightMargin: drawerWindow.flushHeader ? Theme.borderWidth : (14 + Theme.borderWidth)
                }
                height: drawerWindow.contentHeight
            }
        }
    }
}
