// ---- compact workspaces: you are on workspace 3, nothing is on 1 or 2 -> the windows of 3 move to workspace 1.
// Looked at a moment after things settle; not while a special workspace, the tree, Gaming mode or the first seconds of the session.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: root

    property bool on: true               // the Compact workspaces setting
    property bool gaming: false
    property bool overviewOpen: false
    property string special: ""          // the open special workspace ("" = none)
    property double startedAt: 0         // when the session started (ms)
    function schedule() { compactT.restart() }

    Timer { id: compactT; interval: 800; onTriggered: root.check() }
    function check() {
        if (!on || gaming || overviewOpen || special !== "" || (Date.now() - startedAt) < 6000) return
        if (!compactProc.running) compactProc.running = true
    }
    Process {
        id: compactProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.on || root.special !== "") return
                var f = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
                var cl = []
                try { cl = JSON.parse(text) } catch (e) { return }

                // Group mapped window addresses by normal numeric workspace (> 0)
                var wsMap = {}
                for (var i = 0; i < cl.length; i++) {
                    var c = cl[i]
                    if (!c.mapped) continue
                    var w = c.workspace ? Number(c.workspace.id) : 0
                    if (!(w > 0)) continue                  // special (negative) or no id (a window mid-move): not ours to renumber
                    if (!wsMap[w]) wsMap[w] = []
                    wsMap[w].push(c.address)
                }

                // Sorted list of occupied numeric workspaces
                var occupied = Object.keys(wsMap).map(Number).sort(function (a, b) { return a - b })
                if (occupied.length === 0) return

                var cmds = []
                var changed = false
                var newFocused = f

                for (var k = 0; k < occupied.length; k++) {
                    var curWs = occupied[k]
                    var targetWs = k + 1
                    if (curWs !== targetWs) {
                        changed = true
                        var addrs = wsMap[curWs] || []
                        for (var j = 0; j < addrs.length; j++) {
                            cmds.push("dispatch hl.dsp.window.move({ workspace = " + targetWs + ", window = \"address:" + addrs[j] + "\" })")
                        }
                        if (f === curWs) newFocused = targetWs
                    }
                }

                if (!changed) return

                if (newFocused !== f && newFocused > 0) {
                    cmds.push("dispatch hl.dsp.focus({ workspace = " + newFocused + " })")
                }

                Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")])
            }
        }
    }
}
