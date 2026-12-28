// The Num Lock key's state (scripts/numlock.sh). The key's LED is read straight from sysfs (no process); a keyboard without a
// Num Lock LED is asked through `numlock.sh status` instead. Watched only while something shows it.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool wanted: false          // something on screen shows Num Lock
    property bool resting: false         // lean mode: stop polling
    property bool on: false
    property double guard: 0             // ignore readings until this time (ms), right after a click
    property string numLockLed: ""          // /sys/class/leds/...::numlock/brightness ("" = none, or not looked for yet)
    property bool numLockProbed: false
    function toggleNumLock() {
        on = !on
        guard = Date.now() + 1500
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/numlock.sh", "toggle"])
        numLockCheck.restart()
    }
    function pollNumLock() {
        if (numLockLed !== "") numLedFile.reload()
        else if (numLockProbed && !numLockProc.running) numLockProc.running = true
    }
    Timer { id: numLockCheck; interval: 900; onTriggered: root.pollNumLock() }
    Timer { interval: 1000; running: root.wanted && !root.resting; repeat: true; triggeredOnStart: true; onTriggered: root.pollNumLock() }
    Process {
        id: numLedProbe
        running: root.wanted && !root.numLockProbed
        command: ["bash", "-c", "for f in /sys/class/leds/*::numlock/brightness; do [ -r \"$f\" ] && { echo \"$f\"; break; }; done"]
        stdout: SplitParser { onRead: d => { if (d.trim() !== "") root.numLockLed = d.trim() } }
        onExited: root.numLockProbed = true
    }
    FileView {
        id: numLedFile
        path: root.numLockLed
        onLoaded: { if (Date.now() > root.guard) root.on = text().trim() !== "0" }
    }
    Process {
        id: numLockProc
        command: ["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/numlock.sh", "status"]
        stdout: StdioCollector { onStreamFinished: { if (Date.now() > root.guard) root.on = text.trim() === "on" } }
    }
}
