// ---- shortcuts: changed / added in the cheatsheet. binds.json is ours, binds.lua is what hyprland/keybinds.lua reads;
// a Hyprland reload applies it (batched, so changing several in a row reloads once)
import QtQuick
import Quickshell
import Quickshell.Io
import "Binds.js" as Binds

Scope {
    id: root

    property string stateDir: ""
    property var keyMap: ({})
    property var customBinds: []
    readonly property alias reloadTimer: bindsReload
    signal reload()                      // Hyprland should read binds.lua again

    function saveBinds() {
        var json = JSON.stringify({ keys: keyMap, custom: customBinds })
        var lua = Binds.toLua(keyMap, customBinds)
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/binds.json\" && printf '%s' \"$3\" > \"$1/binds.lua\"", "sh", stateDir, json, lua])
        bindsReload.restart()
    }
    Timer { id: bindsReload; interval: 900; onTriggered: root.reload() }
    function setBind(id, keys) {
        var m = {}
        for (var k in keyMap) m[k] = keyMap[k]
        if (keys === "") delete m[id]; else m[id] = keys
        keyMap = m
        saveBinds()
    }
    function saveCustomBind(i, label, keys, cmd) {
        var l = customBinds.slice()
        var rec = { label: label, keys: keys, cmd: cmd }
        if (i >= 0 && i < l.length) l[i] = rec; else l.push(rec)
        customBinds = l
        saveBinds()
    }
    property Pending undoer: Pending {}
    function removeCustomBind(i) {
        if (i < 0 || i >= customBinds.length) return
        var l = customBinds.slice(), item = l.splice(i, 1)[0]
        customBinds = l
        saveBinds()
        undoer.ask("bind", "Shortcut deleted", function () {}, function () {
            var c = customBinds.slice(); c.splice(i, 0, item); customBinds = c; saveBinds()
        })
    }
    Process {
        running: true
        command: ["sh", "-c", "cat \"$HOME/.local/state/island/binds.json\" 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var b = JSON.parse(text)
                    root.keyMap = b.keys || {}
                    root.customBinds = b.custom || []
                } catch (e) {}
            }
        }
    }
}
