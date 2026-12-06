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
import "widgets/nightlight"
import "widgets/packages"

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
    LazyLoader { active: root.menuActive("media");         MediaMenu {} }
    LazyLoader { active: root.menuActive("performance");   PerformanceMenu {} }
    LazyLoader { active: root.menuActive("clipboard");     ClipboardMenu {} }

    // Global modal overlays
    // Lazy-loaded LauncherStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Launcher.studioAlive
        LauncherStudio {}
    }
    // Lazy-loaded WallpaperStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Wallpaper.studioAlive
        WallpaperStudio {}
    }

    LazyLoader {
        active: LockState.locked
        LockScreen {}
    }

    LazyLoader {
        active: Displays.studioAlive
        DisplayStudio {}
    }

    // Added lazy-loaded CaptureStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Capture.studioAlive
        CaptureStudio {}
    }

    // Added lazy-loaded ClockStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: ClockService.studioAlive
        ClockStudio {}
    }

    // Added lazy-loaded DashboardStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: SystemStats.studioAlive
        DashboardStudio {}
    }

    // Added lazy-loaded NotificationStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Notifications.studioAlive
        NotificationStudio {}
    }

    // Added lazy-loaded BluetoothStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Bluetooth.studioAlive
        BluetoothStudio {}
    }

    // Added lazy-loaded AudioStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Audio.studioAlive
        AudioStudio {}
    }

    // Added lazy-loaded BatteryStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Battery.studioAlive
        BatteryStudio {}
    }

    // Added lazy-loaded NetworkStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Network.studioAlive
        NetworkStudio {}
    }

    // Lazy-loaded NightLightStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: NightLight.studioAlive
        NightLightStudio {}
    }

    // Lazy-loaded PackagesStudio overlay (0 idle cost when closed)
    LazyLoader {
        active: Packages.studioAlive
        PackagesStudio {}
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
