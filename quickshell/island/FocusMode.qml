// ---- Focus mode (scripts/focus.sh): an advanced do-not-disturb for studying / work. A timer (optionally Pomodoro), Do not
// disturb + Caffeine while it runs, and the apps in the block list are closed when they open. The helper process owns the
// session; this only shows it and sends commands. The countdown is computed here from the end time, so nothing is polled per second.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var opt: ({})
    function refresh() { if (!focusProc.running) focusProc.running = true }
    function reloadConf() { focusConfProc.running = true }

    property var focusState: ({ on: false })
    property double focusNow: Date.now() / 1000
    readonly property int focusLeft: !focusState.on ? 0 : (focusState.paused ? focusState.left : Math.max(0, Math.round(focusState.end - focusNow)))
    // Focus work phase (not a Pomodoro break, not paused) with "Quiet visuals during Focus" on: the visualizer feeds and a video wallpaper rest
    readonly property bool focusQuiet: root.opt.focusQuiet === true && focusState.on === true && focusState.paused !== true && focusState.phase !== "break"
    readonly property string focusText: {
        var s = focusLeft, m = Math.floor(s / 60), r = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r
    }
    readonly property string focusScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/focus.sh"
    function focusRun(args) {
        Quickshell.execDetached(["bash", focusScript].concat(args))
        focusKick.restart()
    }
    property var focusConf: ({ LENGTH: 25, POMODORO: false, apps: [] })
    function focusSet(mins, pomo) {
        var c = JSON.parse(JSON.stringify(focusConf))
        c.LENGTH = mins; c.POMODORO = pomo
        focusConf = c                                   // show it at once
        Quickshell.execDetached(["bash", "-c", "bash \"$0\" set LENGTH " + mins + " && bash \"$0\" set POMODORO " + (pomo ? 1 : 0), focusScript])
    }
    Process {
        id: focusConfProc
        command: ["bash", root.focusScript, "conf"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { root.focusConf = JSON.parse(text) } catch (e) {} } }
    }
    function focusToggle() { focusRun(focusState.on ? ["stop"] : ["start"]) }
    Timer { id: focusKick; interval: 700; onTriggered: if (!focusProc.running) focusProc.running = true }
    Timer {
        // ticks only while a session runs; when the phase is over it asks the helper what comes next (break / done)
        interval: 1000; running: root.focusState.on; repeat: true
        onTriggered: {
            root.focusNow = Date.now() / 1000
            if (root.focusState.on && !root.focusState.paused && root.focusNow >= root.focusState.end + 0.5 && !focusProc.running) focusProc.running = true
        }
    }
    Process {
        id: focusProc
        command: ["bash", root.focusScript, "status"]
        stdout: StdioCollector { onStreamFinished: { try { root.focusState = JSON.parse(text); root.focusNow = Date.now() / 1000 } catch (e) {} } }
    }
}
