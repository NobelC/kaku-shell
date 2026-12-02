import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../services"

PanelWindow {
    id: root

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Keep inner bounds aligned with the top bar and outer frame
    margins {
        top: Theme.barHeight
        bottom: Theme.borderWidth
        left: Theme.borderWidth
        right: Theme.borderWidth
    }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-spawnfx"

    visible: SpawnFX.active

    Connections {
        target: SpawnFX
        function onOpenSeqChanged() {
            root.startOpen();
        }
    }

    function startOpen() {
        // No dim or fade transition active
    }

    Item {
        id: content
        anchors.fill: parent
        visible: SpawnFX.active
    }
}
