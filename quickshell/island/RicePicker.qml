import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Add a rice / Switch rice / Delete a rice (Settings > System > Switch rice). It lives INSIDE Halcyon: a chooser or terminal window
// would open underneath Settings, which is an overlay layer. There is no file browser in here: picking files is the file manager's job.
//
//   found    the Hyprland configs and downloaded installers (a folder with an install.sh) scripts/rice-switch.sh scan finds on this
//            computer. Click one to name it. "Open rices folder" opens ~/.config/hypr-rices in your file manager: drop a rice folder
//            there (or download one to ~/Downloads), then "Search again".
//   name     one line: what to call it. Enter adds it (rice-switch.sh add NAME FILE). An install.sh runs in a terminal where YOU answer
//            what it asks (nothing is answered for you) and what it changes in your home folder is recorded for Switch back / Delete.
//   confirm  opened with start: "use" (switch to a rice) or "back" (back to Halcyon): what will happen, then Switch and log out /
//            Switch, stay logged in / Cancel / Delete (rice-switch.sh remove ID --yes, after a second click).
//   done     what rice-switch.sh said, when you chose to stay logged in.
//
// Use:  RicePicker { anchors.fill: parent; pal: pal; open: ...; onClosed: ...; onAdded: name => ... }
Item {
    id: root

    property var pal
    property bool open: false
    property string mode: "found"            // found | name | confirm | done
    property string start: "add"             // add | use | back : what Settings asked for
    property string targetId: ""             // use: the rice to switch to
    property string targetName: ""
    property string report: ""               // done: what the script printed
    property var found: []                   // [{ path, name, short }]
    property bool scanning: false
    property string chosen: ""               // the file picked
    property string suggested: ""
    property string message: ""              // what rice-switch.sh said when adding failed
    property bool busy: false
    property bool delAsk: false              // Delete was clicked once: the second click does it
    signal closed()
    signal added(string name)

    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/rice-switch.sh"
    readonly property string home: Quickshell.env("HOME")

    opacity: open ? 1 : 0
    layer.enabled: opacity > 0.01 && opacity < 0.99      // fades as one, not piece by piece
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

    function pretty(path) { return String(path).indexOf(home) === 0 ? "~" + String(path).substring(home.length) : path }
    // the folder name says more than "hypr" or ".config" (the same rule as rice-switch.sh suggest_name)
    function suggest(path) {
        var skip = { hypr: 1, hyprland: 1, ".config": 1, config: 1, conf: 1, home: 1, src: 1, git: 1, ".local": 1, share: 1, etc: 1, root: 1, downloads: 1, documents: 1, support: 1 }
        var parts = String(path).split("/")
        parts.pop()
        while (parts.length > 1) {
            var n = parts[parts.length - 1]
            if (parts.join("/") === home) break
            if (skip[n.toLowerCase()]) { parts.pop(); continue }
            return n.replace(/^\.+/, "").replace(/-(main|master)$/, "")
        }
        return "rice"
    }
    function reset() {
        chosen = ""; message = ""; busy = false; delAsk = false; report = ""; found = []; scan.running = false
        if (start === "add") { mode = "found"; scan.running = true; scanning = true }
        else { mode = "confirm"; scanning = false }
    }
    function switchNow(logout) {
        if (busy || removing) return
        busy = true; message = ""
        var c = ["env", "RICE_QUIET=1", "bash", root.script, start === "back" ? "back" : "use"]
        if (start === "use") c.push(targetId)
        c.push("--yes")
        if (!logout) c.push("--no-logout")
        actProc.command = c
        actProc.running = true
    }
    property bool removing: false
    Pending { id: pend }
    function removeNow() {
        if (busy || removing || targetId === "") return
        if (!delAsk) { delAsk = true; return }
        var id = targetId
        delAsk = false
        removing = true
        pend.ask(id, "Deleting " + id, function () {
            root.busy = true; root.message = ""
            rmProc.command = ["env", "RICE_QUIET=1", "bash", root.script, "remove", id, "--yes"]
            rmProc.running = true
        }, function () { root.removing = false })
    }
    function choose(path) { chosen = path; suggested = suggest(path); nameIn.text = suggested; message = ""; mode = "name"; Qt.callLater(function () { nameIn.forceActiveFocus(); nameIn.selectAll() }) }
    function back() {
        if (mode === "name") { mode = "found"; message = "" }
        else closed()
    }
    function openFolder() { folderProc.running = false; folderProc.running = true }
    function add() {
        var n = nameIn.text.trim()
        if (n === "" || busy || removing) return
        busy = true; message = ""
        addProc.command = ["env", "RICE_QUIET=1", "bash", root.script, "add", n, root.chosen]
        addProc.running = true
    }

    onOpenChanged: {
        if (open) { if (!removing) reset(); Qt.callLater(function () { keys.forceActiveFocus() }) }
        else scan.running = false
    }

    Process {
        id: scan
        command: ["bash", root.script, "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                var out = []
                text.split("\n").forEach(function (l) {
                    var f = l.split("\t")
                    if (f.length >= 3 && f[0] !== "") out.push({ path: f[0], name: f[1], short: f[2] })
                })
                root.found = out
                root.scanning = false
            }
        }
    }
    Process {
        id: folderProc
        command: ["bash", root.script, "folder"]
    }
    Process {
        id: actProc
        stdout: StdioCollector { onStreamFinished: root.report = text.trim() }
        onExited: code => {
            root.busy = false
            if (code === 0) root.mode = "done"
            else root.message = root.report !== "" ? root.report.split("\n").pop() : "Could not switch rice. Check the configuration and try again."
        }
    }
    Process {
        id: rmProc
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                root.message = lines.length ? lines[lines.length - 1] : ""
            }
        }
        onExited: code => {
            root.busy = false
            if (code === 0) { root.added(""); root.closed() }
            else if (root.message === "") root.message = "Could not delete the rice. Try again."
            root.removing = false
        }
    }
    Process {
        id: addProc
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                root.message = lines.length ? lines[lines.length - 1] : ""
            }
        }
        onExited: code => {
            root.busy = false
            if (code === 0) { root.added(nameIn.text.trim()); root.closed() }
            else if (root.message === "") root.message = "Could not add the rice. Check the source and try again."
        }
    }

    // dim Settings behind; a click outside the card goes back one step
    Rectangle { anchors.fill: parent; color: Qt.alpha(root.pal.bg, 0.55) }
    MouseArea { anchors.fill: parent; onClicked: root.back() }

    FocusScope {
        id: keys
        anchors.fill: parent
        focus: root.open
        Keys.onEscapePressed: root.back()

        Rectangle {
            id: card
            visible: root.mode === "found" || root.mode === "name"
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, root.mode === "name" ? 540 : 760)
            height: root.mode === "name" ? Math.min(parent.height - 80, 250) : Math.min(parent.height - 80, 520)
            radius: root.pal.rXl
            color: Qt.alpha(root.pal.bg, 0.98)
            border.width: root.pal.bw
            border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
            scale: root.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
            Behavior on height { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
            MouseArea { anchors.fill: parent }       // clicks on the card itself do not go back

            // ------------------------------------------------------------ found
            ColumnLayout {
                visible: root.mode === "found"
                anchors.fill: parent
                anchors.margins: 22
                spacing: 12
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    text: "Add a rice"
                    color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tTitle + 1; font.weight: Font.Medium }
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: root.scanning ? "Looking through your folders for Hyprland configs …"
                        : root.found.length > 0 ? "Found on this computer. Click the one you want to keep as a rice. A downloaded rice with an install.sh runs it in a terminal: you answer its questions."
                        : "Nothing found. Open the rices folder in your file manager, drop the rice there (or download it to Downloads), then Search again."
                    color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    RubberBand { pal: root.pal }
                    model: root.found
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        width: list.width
                        height: 52
                        radius: root.pal.rSm
                        color: rowMa.containsMouse ? Qt.alpha(root.pal.accent, 0.16) : root.pal.surface
                        Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                        Column {
                            anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                width: parent.width; elide: Text.ElideRight; text: row.modelData.name
                                color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody + 1; font.weight: Font.Medium }
                            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                width: parent.width; elide: Text.ElideMiddle; text: row.modelData.short
                                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
                        }
                        PressTint { pal: root.pal; area: rowMa; hover: false }
                        MouseArea { id: rowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.choose(row.modelData.path) }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ActionChip { pal: root.pal; label: "Open rices folder"; onClicked: root.openFolder() }
                    ActionChip { pal: root.pal; label: "Search again"; busy: scan.running; enabled: !busy; onClicked: root.reset() }
                    Item { Layout.fillWidth: true }
                    ActionChip { pal: root.pal; label: "Close"; onClicked: root.closed() }
                }
            }

            // ------------------------------------------------------------ name
            ColumnLayout {
                visible: root.mode === "name"
                anchors.fill: parent
                anchors.margins: 22
                spacing: 12
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    text: "Name this rice"
                    color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tTitle + 1; font.weight: Font.Medium }
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    Layout.fillWidth: true; elide: Text.ElideMiddle; text: root.pretty(root.chosen)
                    color: root.pal.muted; font.family: root.pal.mono; font.pixelSize: root.pal.tCap + 1 }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: root.pal.rSm
                    color: root.pal.surface
                    border.width: 1
                    border.color: nameIn.activeFocus ? root.pal.accent : root.pal.lineSoft
                    TextInput {
                        id: nameIn
                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
                        maximumLength: 60
                        color: root.pal.text
                        selectionColor: Qt.alpha(root.pal.accent, 0.5)
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tBody + 1
                        Keys.onReturnPressed: root.add()
                        Keys.onEnterPressed: root.add()
                        Keys.onEscapePressed: root.back()
                    }
                }
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: root.message
                    color: root.pal.bad; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ActionChip { pal: root.pal; primary: true; label: root.busy ? "Adding …" : "Add this rice"; busy: addProc.running; enabled: !busy; onClicked: root.add() }
                    ActionChip { pal: root.pal; label: "Back"; onClicked: root.back() }
                    Item { Layout.fillWidth: true }
                    Hint { pal: root.pal; text: "A config is kept with its modules. An install.sh runs in a terminal and asks you"; color: root.pal.mutedHi; fontFamily: root.pal.uiFont; pixelSize: root.pal.tCap }
                }
            }
        }
    }

    // ---------------------------------------------------------------- confirm / done (inside the same card position)
    Rectangle {
        id: act
        visible: root.mode === "confirm" || root.mode === "done"
        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 540)
        height: Math.min(parent.height - 80, root.mode === "done" ? 330 : 340)
        radius: root.pal.rXl
        color: Qt.alpha(root.pal.bg, 0.98)
        border.width: root.pal.bw
        border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 12
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                Layout.fillWidth: true; elide: Text.ElideRight
                text: root.mode === "done" ? "Done" : root.start === "back" ? "Back to Halcyon" : "Switch to " + root.targetName
                color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tTitle + 1; font.weight: Font.Medium }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                visible: root.mode === "confirm"
                text: root.start === "back"
                    ? "Halcyon becomes the rice again. Everything the other rice's installer changed (files it added, files it replaced) is undone, and it stays in the list so you can switch back to it. Delete there removes it for good. Save your work: you are logged out."
                    : "Halcyon is not removed. Your current config is backed up first. Then you are logged out; at the login screen both \"Halcyon\" and \"Hyprland\" start this rice. Switch back from Settings, or with use-halcyon. Save your work first."
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.mode === "done"
                clip: true
                RubberBand { pal: root.pal }
                contentHeight: rep.implicitHeight
                Text { id: rep; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    width: parent.width; wrapMode: Text.WordWrap; text: root.report
                    color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
            }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: root.message
                color: root.pal.bad; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                visible: root.mode === "confirm" && root.delAsk
                text: "Delete removes this rice completely: its saved copy and everything its installer added to your home folder (files it replaced get their old content back). Packages it installed are listed and offered for removal in a terminal. System files are only listed."
                color: root.pal.bad; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
            Item { Layout.fillHeight: true; visible: root.mode === "confirm" }
            UndoBar { Layout.fillWidth: true; pal: root.pal; pending: pend }
            RowLayout {
                visible: !pend.active
                Layout.fillWidth: true
                spacing: 10
                ActionChip { visible: root.mode === "confirm"; pal: root.pal; primary: true; label: root.busy ? "Working …" : "Switch and log out"; busy: actProc.running; enabled: !busy; onClicked: root.switchNow(true) }
                ActionChip { visible: root.mode === "confirm"; pal: root.pal; label: "Switch, stay logged in"; onClicked: root.switchNow(false) }
                ActionChip { visible: root.mode === "confirm" && root.start === "use" && (root.targetId.indexOf("own-") === 0 || root.targetId.indexOf("backup-") === 0); pal: root.pal; label: root.busy ? "Deleting …" : root.delAsk ? "Yes, delete it" : "Delete rice"; busy: rmProc.running; enabled: !busy; onClicked: root.removeNow() }
                Item { Layout.fillWidth: true }
                ActionChip { pal: root.pal; label: root.mode === "done" ? "Close" : "Cancel"; onClicked: root.closed() }
            }
        }
    }
}
