pragma Singleton
import QtQuick
import Quickshell

// Centralized clock overlay state and background Pomodoro engine
Singleton {
    id: root

    property bool studioOpen: false
    property bool studioAlive: false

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

    // Pomodoro state (persists when ClockStudio is closed)
    property string pomoMode: "focus" // "focus" | "short" | "long"
    property int pomoDurationSec: 25 * 60
    property int pomoRemainingSec: 25 * 60
    property bool pomoRunning: false
    property int pomoCompleted: 0

    function setPomoPreset(mode, minutes) {
        root.pomoRunning = false;
        root.pomoMode = mode;
        root.pomoDurationSec = minutes * 60;
        root.pomoRemainingSec = minutes * 60;
    }

    function togglePomo() {
        if (root.pomoRemainingSec <= 0) {
            root.pomoRemainingSec = root.pomoDurationSec;
        }
        root.pomoRunning = !root.pomoRunning;
    }

    function resetPomo() {
        root.pomoRunning = false;
        root.pomoRemainingSec = root.pomoDurationSec;
    }

    function skipPomoPhase() {
        root.pomoRunning = false;
        if (root.pomoMode === "focus") {
            root.setPomoPreset("short", 5);
        } else {
            root.setPomoPreset("focus", 25);
        }
    }

    function formatMinSec(sec) {
        const s = Math.max(0, Math.floor(sec));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    Timer {
        id: pomoTimer
        interval: 1000
        repeat: true
        running: root.pomoRunning
        onTriggered: {
            if (root.pomoRemainingSec > 1) {
                root.pomoRemainingSec -= 1;
            } else {
                root.pomoRemainingSec = 0;
                root.pomoRunning = false;
                if (root.pomoMode === "focus") {
                    root.pomoCompleted += 1;
                }
                Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/complete.oga"]);
                Quickshell.execDetached([
                    "notify-send",
                    "-a", "CLK-01",
                    root.pomoMode === "focus" ? "Pomodoro Complete" : "Break Complete",
                    root.pomoMode === "focus"
                        ? ("Focus block finished (" + root.pomoCompleted + " done). Take a break.")
                        : "Break finished. Ready for next focus block."
                ]);
            }
        }
    }

}
