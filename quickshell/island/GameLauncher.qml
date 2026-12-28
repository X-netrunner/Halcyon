// ---- game launcher (hgl). `hgl run` calls gamestart when the game starts and gameend once everything is put back (also when the
// game crashed or hgl itself was killed: the watchdog does it). Lean = the island rests while the game runs: the stats / net
// feeds stop, the desktop widgets are hidden (their timers stop with them), the visualizer and animations are off. Only the pill stays.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string hgl: ""              // path of the hgl binary
    property string gameId: ""           // the running game ("" = none)
    property string gameName: ""
    property double gameSince: 0         // unix seconds
    property bool lean: false
    property double leanAt: 0            // when lean last changed: a feed that exits right after being paused is not a broken feed
    signal gameBegan()
    signal gameOver()

    function setLean(on) {
        if (lean === on) return
        leanAt = Date.now()
        lean = on
    }
    function gameStarted(id, name, since, lean) {
        gameId = id
        gameName = name
        gameSince = since > 0 ? since : Date.now() / 1000
        setLean(lean === true)
        gameBegan()
    }
    function gameEnded() {
        gameId = ""
        gameName = ""
        setLean(false)
        gameOver()
    }
    function gameLaunch(id) {
        if (gameId !== "") {
            Quickshell.execDetached(["notify-send", "-a", "Halcyon", "-i", "applications-games", gameName + " is already running", "Stop it first (the pill, or >games stop)"])
            return
        }
        // its own process group and a scope-less detach: the game must not die with the shell
        // its output (and any error before the game starts) goes to a file the Game Center reads to say what is happening
        Quickshell.execDetached(["sh", "-c", "unset VK_DRIVER_FILES VK_ICD_FILENAMES __EGL_VENDOR_LIBRARY_FILENAMES; exec \"$1\" run \"$2\" >\"$3\" 2>&1", "sh", root.hgl, id, Quickshell.env("XDG_RUNTIME_DIR") + "/hgl-launch.out"])
    }
    // the island restarted while a game runs (a reload, a crash): hgl knows
    Process {
        running: true
        command: ["sh", "-c", "[ -x \"$1\" ] && \"$1\" status", "sh", root.hgl]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var j = JSON.parse(text)
                    if (j.running === true && root.gameId === "") root.gameStarted(j.id, j.name, j.since, j.lean === true)
                } catch (e) {}
            }
        }
    }
}
