import QtQuick
import Quickshell
import "../../services"
import "../common"

Item {
    id: root
    implicitWidth: wsRow.implicitWidth
    implicitHeight: 24

    property string screenName: ""
    readonly property int minWorkspaces: 2

    readonly property var screenWorkspaces: {
        const all = Niri.workspaces || [];
        if (!root.screenName) return all;
        const filtered = all.filter(w => w.output === root.screenName);
        filtered.sort((a, b) => a.idx - b.idx);
        return filtered;
    }

    Row {
        id: wsRow
        height: 24
        spacing: 4

        Repeater {
            model: Math.max(root.screenWorkspaces.length, root.minWorkspaces)

            delegate: Item {
                id: block
                required property int index
                readonly property var wsData: index < root.screenWorkspaces.length ? root.screenWorkspaces[index] : null
                readonly property int wsIdx: wsData ? wsData.idx : (index + 1)
                readonly property bool isActive: wsData ? wsData.is_active : false
                readonly property bool hasWindows: wsData ? (wsData.active_window_id !== null) : false

                anchors.verticalCenter: parent.verticalCenter
                width: isActive ? 36 : 18
                height: isActive ? 16 : 18

                Behavior on width {
                    NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeSmooth }
                }
                Behavior on height {
                    NumberAnimation { duration: Theme.animMedium; easing.type: Theme.easeSmooth }
                }

                // Tactile micro-lift on hover and press
                transform: Translate {
                    y: wsHover.pressed ? 1 : (wsHover.containsMouse ? -1 : 0)
                    Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
                }

                // Outer 1px frame shown only when active or occupied (and subtly on hover)
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: "transparent"
                    border.width: 1
                    // Use light accentSoft only on focused workspace; match card tone when occupied
                    border.color: block.isActive ? Theme.wsActiveFrame : Theme.wsOccupiedFrame
                    opacity: (block.isActive || block.hasWindows) ? 1.0 : (wsHover.containsMouse ? 0.55 : 0.0)

                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.animMedium } }
                }

                // Inner box: halftone fill when active/occupied, single-border square when empty
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: Theme.radius
                    // Match light accentSoft fill on focused workspace
                    color: block.isActive
                        ? Theme.wsActiveFill
                        : (block.hasWindows ? Theme.wsOccupiedFill : (wsHover.containsMouse ? Theme.wsOccupiedFill : "transparent"))
                    border.width: (block.isActive || block.hasWindows) ? 0 : Theme.borderWidth
                    border.color: Theme.wsEmptyBorder
                    clip: true

                    Behavior on color { ColorAnimation { duration: Theme.animMedium } }

                    BarModuleHalftone {
                        visible: block.isActive || block.hasWindows
                        dotColor: block.isActive ? Theme.contrastOn(Theme.wsActiveFill) : Theme.wsOccupiedDot
                        dotAlpha: block.isActive ? 0.46 : 0.38
                        fadeRatio: 0.85
                    }
                }

                MouseArea {
                    id: wsHover
                    anchors.fill: parent
                    anchors.topMargin: -3
                    anchors.bottomMargin: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Switch workspaces with mouse wheel over the bar indicator
                    onWheel: wheel => {
                        if (wheel.angleDelta.y > 0) {
                            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace-up"]);
                        } else if (wheel.angleDelta.y < 0) {
                            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace-down"]);
                        }
                    }
                    onClicked: {
                        if (root.screenName !== "") {
                            Quickshell.execDetached([
                                "bash", "-c",
                                "niri msg action focus-monitor \"$1\" && niri msg action focus-workspace \"$2\"",
                                "bash", root.screenName, String(block.wsIdx)
                            ]);
                        } else {
                            Niri.focusWorkspace(block.wsIdx);
                        }
                    }
                }
            }
        }
    }
}
