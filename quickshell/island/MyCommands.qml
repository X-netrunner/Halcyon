// The user's own launcher commands: ~/.config/island/commands.json
//   { "add":   [ { "name": "Work setup", "run": "code ~/work & firefox", "words": "job", "terminal": false, "confirm": false } ],
//     "hide":  [ "suspend" ],                  // built-in command ids to remove from the launcher
//     "words": { "startupview": "boot" } }     // extra search words for built-in commands
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool open: false            // the launcher is showing: read the file again
    property var list: [editor]
    property var hidden: ({})
    property var words: ({})
    property var picked: ({})         // ids the user switched on ("show" in the file)
    // the only built-ins that are on until the user picks more
    readonly property var essential: ["settings", "security", "wallgallery", "clipboard", "screenshot", "wifi", "bluetooth",
        "install", "calc", "power", "lock", "suspend", "logout", "reboot", "shutdown"]
    function shown(id) {
        if (id === "my-commands" || String(id).indexOf("my:") === 0) return true
        return hidden[id] !== true && (picked[id] === true || essential.indexOf(id) >= 0)
    }
    signal changed()
    property var raw: ({})          // the file as parsed; unknown keys are kept
    property bool broken: false

    readonly property string dir: Quickshell.env("HOME") + "/.config/island"
    readonly property string apps: Quickshell.env("HOME") + "/.config/Halcyon/scripts/apps.sh"
    readonly property var editor: ({ id: "my-commands", name: "Edit my commands", desc: "Add your own commands, hide ones you never use, add search words",
        glyph: 0xF03EB, kw: "custom commands customise customize add hide alias", cat: "system",
        run: "" })                // empty: the shell opens CommandEditor

    function copy() { return JSON.parse(JSON.stringify(raw)) }
    function save(d) {
        if (broken) return
        var t = JSON.stringify(d, null, 2) + "\n"
        file.setText(t)
        load(t)
    }
    function setShown(id, shown) {
        if (id === "my-commands") return
        var d = copy(); d.hide = (d.hide || []).filter(function (h) { return h !== id })
        d.show = (d.show || []).filter(function (h) { return h !== id })
        if (!shown) d.hide.push(id); else d.show.push(id)
        save(d)
    }
    function setWords(id, t) {
        if (t === (words[id] || "")) return
        var d = copy(); d.words = d.words || {}
        if (t.trim()) d.words[id] = t.trim(); else delete d.words[id]
        save(d)
    }
    function openFile() { run({ terminal: true, run: "${EDITOR:-nano} ~/.config/island/commands.json" }) }
    function run(c) {
        Quickshell.execDetached(c.terminal
            ? ["bash", apps, "term-exec", "bash", "-c", "eval \"$1\" || read -rp 'Command failed. Check the output above and try again. Press Enter to close. '", "_", c.run]
            : ["bash", "-c", c.run])
    }

    function load(text) {
        var out = [editor], hide = {}, extra = {}, on = {}
        try {
            var j = text.trim() ? JSON.parse(text) : {}
            raw = j; broken = false
            var add = j.add || []
            for (var i = 0; i < add.length; i++) {
                var a = add[i]
                if (!a || !a.name || !a.run) continue
                out.push({ id: "my:" + a.name, name: String(a.name), desc: String(a.run), glyph: 0xF018D, kw: String(a.words || ""),
                           cat: "tools", run: String(a.run), terminal: a.terminal === true, confirm: a.confirm === true })
            }
            var h = j.hide || []
            for (var k = 0; k < h.length; k++) if (h[k] !== "my-commands") hide[h[k]] = true
            var sh = j.show || []
            for (var m = 0; m < sh.length; m++) on[sh[m]] = true
            extra = j.words || {}
        } catch (e) {
            broken = true
            out[0] = Object.assign({}, editor, { name: "Edit my commands (the file has a mistake)", desc: String(e) })
        }
        list = out; picked = on; hidden = hide; words = extra
        changed()
    }

    onOpenChanged: if (open) file.reload()
    FileView {
        id: file
        path: root.dir + "/commands.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.load(text())
        onLoadFailed: root.load("")
    }
}
