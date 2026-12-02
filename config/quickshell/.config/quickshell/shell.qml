import QtQuick
import Quickshell
import Quickshell.Io
import "services"
import "widgets"
import "widgets/ribbon"
import "widgets/osd"
import "widgets/fx"
import "widgets/launcher"
import "widgets/lock"
import "widgets/wallpaper"
import "widgets/network"
import "widgets/bluetooth"
import "widgets/audio"
import "widgets/battery"
import "widgets/media"
import "widgets/clock"
import "widgets/notifications"
import "widgets/displays"
import "widgets/menus"
import "widgets/capture"

ShellRoot {
    id: root

    // Keep the last open drawer alive briefly to complete its close animation
    property string keptMenu: ""

    Connections {
        target: Niri
        function onActiveBarMenuChanged() {
            if (Niri.activeBarMenu !== "") {
                unloadTimer.stop();
                root.keptMenu = Niri.activeBarMenu;
            } else {
                unloadTimer.restart();
            }
        }
    }

    Timer {
        id: unloadTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (Niri.activeBarMenu === "") root.keptMenu = "";
        }
    }

    function menuActive(name) {
        return Niri.activeBarMenu === name || root.keptMenu === name;
    }

    // Per-screen top bars and perimeter screen frames
    Variants {
        model: Quickshell.screens

        delegate: Bar {
            required property var modelData
            screen: modelData
        }
    }

    // Persistent lightweight overlays
    RibbonDock {}
    Osd {}
    NotificationPopups {}
    CaptureFlash {}
    BasketWeaveOverlay {}

    // On-demand bar drawers
    LazyLoader { active: root.menuActive("dashboard");     DashboardMenu {} }
    LazyLoader { active: root.menuActive("media");         MediaMenu {} }
    LazyLoader { active: root.menuActive("performance");   PerformanceMenu {} }
    LazyLoader { active: root.menuActive("clipboard");     ClipboardMenu {} }
    LazyLoader { active: root.menuActive("wifi");          WifiMenu {} }
    LazyLoader { active: root.menuActive("bluetooth");     BluetoothMenu {} }
    LazyLoader { active: root.menuActive("audio");         AudioMenu {} }
    LazyLoader { active: root.menuActive("battery");       BatteryMenu {} }
    LazyLoader { active: root.menuActive("notifications"); NotificationMenu {} }
    LazyLoader { active: root.menuActive("displays");      DisplayMenu {} }
    LazyLoader { active: root.menuActive("capture");       CaptureMenu {} }

    // Global modal overlays
    Launcher {}
    WallpaperPicker {}

    LazyLoader {
        active: LockState.locked
        LockScreen {}
    }

    LazyLoader {
        active: Displays.studioOpen
        DisplayStudio {}
    }

    // Centralized IPC handlers for lazy-loaded drawers
    IpcHandler {
        target: "media"
        function toggle(): void { Niri.toggleBarMenu("media"); }
    }
    IpcHandler {
        target: "performance"
        function toggle(): void { Niri.toggleBarMenu("performance"); }
    }
    IpcHandler {
        target: "clipboard"
        function toggle(): void { Niri.toggleBarMenu("clipboard"); }
    }

    // Topmost perimeter frame rendered above all overlays
    Variants {
        model: Quickshell.screens

        delegate: ScreenFrame {
            required property var modelData
            screen: modelData
        }
    }
}
