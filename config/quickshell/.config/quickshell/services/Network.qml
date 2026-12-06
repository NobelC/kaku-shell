pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking

Singleton {
    id: root


    // Added NetworkStudio overlay state and helpers
    property bool studioOpen: false
    property bool studioAlive: false
    // Cached last radar snapshot for instant window reopen
    property var radarCacheNetworks: []
    property var radarCacheSaved: []
    property int radarCacheCount24: 0
    property int radarCacheCount5: 0
    property int radarCacheCount6: 0
    property int radarCacheOpenCount: 0
    property string radarCacheIface: "--"
    property string radarCacheDriver: "--"
    property string radarCacheMac: "--:--:--:--:--:--"
    property string radarCacheIp: "--"
    property string radarCacheGw: "--"
    property string radarCacheTxPwr: "--"

    function openStudio() {
        Niri.closeBarMenu();
        unloadGuard.stop();
        root.studioAlive = true;
        root.studioOpen = true;
    }

    function closeStudio() {
        root.studioOpen = false;
        unloadGuard.restart();
    }

    function finishClose() {
        unloadGuard.stop();
        if (!root.studioOpen) {
            root.studioAlive = false;
        }
    }

    // Fallback timer to unload studio if close animation is interrupted
    Timer {
        id: unloadGuard
        interval: 280
        repeat: false
        onTriggered: {
            if (!root.studioOpen) root.studioAlive = false;
        }
    }

    function toggleStudio() {
        if (root.studioOpen) {
            root.closeStudio();
        } else {
            root.openStudio();
        }
    }
    // Network state
    readonly property bool wifiEnabled: Networking.wifiEnabled !== false

    readonly property var activeDevice: {
        const devs = Networking.devices.values;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].connected) return devs[i];
        }
        return null;
    }

    readonly property string connectionType: {
        if (!activeDevice) return "none";
        if (activeDevice.type === DeviceType.Wifi) return "wifi";
        return "ethernet";
    }

    readonly property var activeWifiNet: {
        if (connectionType !== "wifi" || !activeDevice) return null;
        const nets = activeDevice.networks.values;
        for (let i = 0; i < nets.length; i++) {
            if (nets[i].connected) return nets[i];
        }
        return null;
    }

    readonly property string ssid: activeWifiNet ? activeWifiNet.name : ""
    readonly property int signal: activeWifiNet ? Math.round(activeWifiNet.signalStrength * 100) : 0

    // Actions
    function toggleWifi() {
        if (Networking.wifiEnabled !== undefined) {
            Networking.wifiEnabled = !Networking.wifiEnabled;
        } else {
            Quickshell.execDetached(["nmcli", "radio", "wifi", wifiEnabled ? "off" : "on"]);
        }
    }

    function openManager() {
        Quickshell.execDetached(["ghostty", "--class=tui.popup", "-e", "nmtui"]);
    }
}
