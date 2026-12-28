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
    signal changed()

    readonly property string dir: Quickshell.env("HOME") + "/.config/island"
    readonly property string apps: Quickshell.env("HOME") + "/.config/Halcyon/scripts/apps.sh"
    readonly property var editor: ({ id: "my-commands", name: "Edit my commands", desc: "Add your own commands, hide ones you never use, add search words",
        glyph: 0xF03EB, kw: "custom commands customise customize add hide alias", cat: "system",
        run: "mkdir -p ~/.config/island; f=~/.config/island/commands.json; [ -e \"$f\" ] || printf '%s\\n' '{' '  \"add\": [ { \"name\": \"Example: open my projects\", \"run\": \"xdg-open ~/Projects\", \"words\": \"work code\" } ],' '  \"hide\": [],' '  \"words\": {}' '}' > \"$f\"; exec ${EDITOR:-nano} \"$f\"",
        terminal: true })

    function run(c) {
        Quickshell.execDetached(c.terminal
            ? ["bash", apps, "term-exec", "bash", "-c", "eval \"$1\" || read -rp 'It failed. Press Enter to close. '", "_", c.run]
            : ["bash", "-c", c.run])
    }

    function load(text) {
        var out = [editor], hide = {}, extra = {}
        try {
            var j = text.trim() ? JSON.parse(text) : {}
            var add = j.add || []
            for (var i = 0; i < add.length; i++) {
                var a = add[i]
                if (!a || !a.name || !a.run) continue
                out.push({ id: "my:" + a.name, name: String(a.name), desc: String(a.run), glyph: 0xF018D, kw: String(a.words || ""),
                           cat: "tools", run: String(a.run), terminal: a.terminal === true, confirm: a.confirm === true })
            }
            var h = j.hide || []
            for (var k = 0; k < h.length; k++) if (h[k] !== "my-commands") hide[h[k]] = true
            extra = j.words || {}
        } catch (e) {
            out[0] = Object.assign({}, editor, { name: "Edit my commands (the file has a mistake)", desc: String(e) })
        }
        list = out; hidden = hide; words = extra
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
