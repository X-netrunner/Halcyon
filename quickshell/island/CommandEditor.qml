import QtQuick
import Quickshell
import Quickshell.Wayland

// "Edit my commands" as a window: add, change, delete, hide and add search words. Every change saves itself.
Scope {
    id: w
    property var pal
    property var builtins: []
    property bool open: false
    function show() { Quickshell.execDetached(["mkdir", "-p", mc.dir]); open = true }
    function hide() { open = false; editing = -2 }
    function toggle() { if (open) hide(); else show() }
    MyCommands { id: mc; open: w.open }
    readonly property var store: mc

    property int tab: 0         // 0 yours, 1 built-in
    property int editing: -2    // -2 closed, -1 new, else index in "add"
    property bool term: false
    property bool ask: false
    readonly property var mineList: store.raw.add || []

    Pending { id: pend }
    Leaving { id: gone; pal: w.pal }
    function remove(i) { gone.run(i, function () { w.drop(i) }) }
    function drop(i) {
        var d = store.copy(), item = d.add.splice(i, 1)[0]
        store.save(d); editing = -2
        pend.ask("cmd", "Command deleted", function () {},
            function () { var c = w.store.copy(); c.add = c.add || []; c.add.splice(i, 0, item); w.store.save(c) })
    }
    function quote(a) { return "'" + String(a).replace(/'/g, "'\\''") + "'" }
    component Field: Rectangle {
        property alias text: ti.text
        property alias input: ti
        property string hint: ""
        signal done()
        signal cancel()
        width: parent.width; height: 36; radius: 14
        color: w.pal.fill
        border.width: ti.activeFocus ? 1 : 0; border.color: w.pal.accent
        TextInput {
            id: ti
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            verticalAlignment: TextInput.AlignVCenter; clip: true
            color: w.pal.text; font.family: w.pal.uiFont; font.pixelSize: w.pal.tBody
            onAccepted: parent.done()
            Keys.onEscapePressed: parent.cancel()
        }
        Text { anchors.fill: ti; verticalAlignment: Text.AlignVCenter; visible: ti.text === ""; text: parent.hint; color: w.pal.muted; font: ti.font }
    }
    component Label: Text { color: w.pal.text; font.family: w.pal.uiFont; font.pixelSize: w.pal.tBody; elide: Text.ElideRight }

    // the same window the Version Center uses, always as an overlay so tiling cannot stretch it
    LazyLoader {
        active: w.open
        Host {
            namespace: "island-commands"
            title: "My commands"
            keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle { anchors.fill: parent; color: Qt.alpha(w.pal.bg, 0.5); MouseArea { anchors.fill: parent } }

        Rectangle {
            id: card
            UndoBar { pal: w.pal; pending: pend; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; width: 320; z: 50 }
            anchors.centerIn: parent
            width: Math.min(460, parent.width - 40)
            height: Math.min(500, parent.height - 80)
            radius: 28               // 14 px padding + 14 px inner radius
            color: w.pal.bg
            function edit(i) {
                var c = i >= 0 ? w.mineList[i] : {}
                runF.text = c.run || ""; nameF.text = c.name || ""; wordF.text = c.words || ""
                w.term = c.terminal === true; w.ask = c.confirm === true
                w.editing = i; w.
                runF.input.forceActiveFocus()
            }
            function commit() {
                var run = runF.text.trim()
                if (!run) return
                var d = w.store.copy(), c = { name: nameF.text.trim() || run.split(" ")[0], run: run, words: wordF.text.trim(), terminal: w.term, confirm: w.ask }
                d.add = d.add || []
                if (w.editing >= 0) d.add[w.editing] = c; else d.add.push(c)
                w.store.save(d); w.editing = -2
            }
            readonly property var appHits: {
                var q = runF.text.trim().toLowerCase()
                if (q.length < 2 || !runF.input.activeFocus) return []
                return DesktopEntries.applications.values.filter(function (e) { return e.name.toLowerCase().indexOf(q) >= 0 }).slice(0, 4)
            }
            focus: true
            Keys.onEscapePressed: w.hide()

        Column {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 8
            Label { visible: w.store.broken; width: parent.width; wrapMode: Text.Wrap; color: w.pal.bad; text: "commands.json has a mistake, so nothing will be saved over it." }
            Chip { visible: w.store.broken; pal: w.pal; label: "Open the file"; onClicked: w.store.openFile() }
            Row {
                spacing: 8
                Chip { pal: w.pal; label: "Yours"; on: w.tab === 0; onClicked: w.tab = 0 }
                Chip { pal: w.pal; label: "Built-in"; on: w.tab === 1; onClicked: { w.tab = 1; w.editing = -2 } }
            Chip { pal: w.pal; label: "Extra tools"; on: w.tab === 2; onClicked: { w.tab = 2; w.editing = -2 } }
                Chip { pal: w.pal; label: "Close"; onClicked: w.hide() }
                Chip { visible: w.tab === 0 && !w.store.broken; pal: w.pal; primary: true; label: "New"; onClicked: card.edit(-1) }
            }
            // the form opens in place
            Column {
                visible: w.editing > -2 && w.tab === 0
                width: parent.width; spacing: 8
                Field { id: runF; onDone: card.commit(); onCancel: w.editing = -2; hint: "App name or command" }
                Repeater {
                    model: card.appHits
                    delegate: Chip {
                        required property var modelData
                        pal: w.pal; label: modelData.name
                        onClicked: { nameF.text = modelData.name; runF.text = modelData.command.map(w.quote).join(" "); nameF.input.forceActiveFocus() }
                    }
                }
                Field { id: nameF; onDone: card.commit(); onCancel: w.editing = -2; hint: "Name (optional)" }
                Field { id: wordF; onDone: card.commit(); onCancel: w.editing = -2; hint: "Extra search words (optional)" }
                Row {
                    spacing: 8
                    Chip { pal: w.pal; label: "Run in terminal"; on: w.term; onClicked: w.term = !w.term }
                    Chip { pal: w.pal; label: "Ask before running"; on: w.ask; onClicked: w.ask = !w.ask }
                    Chip { pal: w.pal; label: "Cancel"; onClicked: w.editing = -2 }
                    Chip { pal: w.pal; primary: true; label: "Save"; onClicked: card.commit() }
                }
            }
            Field { id: findF; visible: w.tab > 0; hint: "Find a built-in command" }
        }

        ListView {
            anchors { left: head.left; right: head.right; top: head.bottom; bottom: parent.bottom; topMargin: 12; bottomMargin: 14 }
            clip: true; spacing: 6
            boundsBehavior: Flickable.DragAndOvershootBounds
            RubberBand { pal: w.pal }
            model: w.tab === 0 ? w.mineList : w.builtins.filter(function (c) {
                return (w.tab === 1 || c.id.indexOf("tool-") === 0) && c.name.toLowerCase().indexOf(findF.text.toLowerCase()) >= 0 })
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool own: w.tab === 0
                property real open: gone.key === index && own ? 0 : 1
                Behavior on open { enabled: w.pal.motion > 0.05; NumberAnimation { duration: 160; easing.type: Easing.InOutCubic } }
                width: ListView.view.width; height: 52 * open; radius: card.radius - head.anchors.margins; opacity: open; clip: open < 1
                color: w.pal.fill
                Label { x: 14; y: own ? 8 : 4; width: parent.width - 220; text: row.modelData.name }
                Label { visible: row.own; x: 14; y: 28; width: parent.width - 220; color: w.pal.muted; font.pixelSize: 12; text: row.modelData.run || "" }
                Rectangle {
                    anchors.fill: wordsIn
                    anchors.margins: -4
                    visible: wordsIn.visible && wordsIn.activeFocus
                    radius: w.pal.rSm - 4
                    color: "transparent"
                    border.width: w.pal.focusRing
                    border.color: w.pal.lineFocus
                }
                TextInput {
                    id: wordsIn
                    visible: !row.own
                    x: 14; y: 30; width: parent.width - 90; clip: true
                    color: w.pal.muted; font.family: w.pal.uiFont; font.pixelSize: 12
                    text: row.own ? "" : (w.store.words[row.modelData.id] || "")
                    onEditingFinished: w.store.setWords(row.modelData.id, text)
                    Text { visible: parent.text === "" && !parent.activeFocus; text: "Add search words"; color: w.pal.muted; font: parent.font }
                }
                // 8 px in from the row, radius 14 - 8
                Row {
                    id: rowActs
                    visible: row.own && !w.store.broken
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Chip { pal: w.pal; radius: row.radius - rowActs.anchors.rightMargin; label: "Edit"; onClicked: card.edit(row.index) }
                    Chip { pal: w.pal; radius: row.radius - rowActs.anchors.rightMargin; danger: true; label: "Delete"; onClicked: w.remove(row.index) }
                }
                Toggle {
                    visible: !row.own
                    anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
                    pal: w.pal
                    on: !row.own && w.store.shown(row.modelData.id)
                    onToggled: w.store.setShown(row.modelData.id, !on)
                }
            }
        }

        }
    }
}
}
