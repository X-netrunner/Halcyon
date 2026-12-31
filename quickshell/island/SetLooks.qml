import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Settings custom leaf "looks" (Settings > Appearance > Saved themes): remember how the desktop looks (wallpaper, widgets, colours,
// bar and panel styles, effects) under a name and put it back with one click. The work is done by scripts/halcyon-looks.py (also
// `halcyon look ...` in a terminal); this page lists the looks (`list --json`) and starts the script. `root` is the Settings scope.
// Saving and applying go through the shell's fxRun, which first writes any settings change that is still waiting, so a look never
// remembers (or overwrites) older values than the ones on screen.
ColumnLayout {
    id: lk
    property var root                  // the Settings scope (it hands itself in)
    width: parent ? parent.width : 0
    spacing: 12
    Pending { id: pend }
    UndoBar { Layout.fillWidth: true; pal: lk.pal; pending: pend }

    readonly property var shell: root ? root.env : null
    readonly property var pal: root ? root.pal : null
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-looks.py"
    property var looks: []
    Leaving { id: gone; pal: lk.pal; ms: lk.pal.dMed }
    function removeLook(id) { gone.run(id, function () { lk.dropLook(id) }) }
    function dropLook(id) {
        pend.flush()
        var old = looks
        looks = looks.filter(function (l) { return l.id !== id })      // the card goes now, the files in 5 s
        pend.ask(id, "Look deleted", function () { lk.runPlain(["look", "delete", id]) }, function () { lk.looks = old })
    }
    property string current: ""
    property bool hasUndo: false
    property var partList: [["wallpaper", "Wallpaper"], ["widgets", "Widgets"], ["colours", "Colours"], ["bar", "Bar & panels"], ["effects", "Effects"]]
    property var picked: ({ wallpaper: true, widgets: true, colours: true, bar: true, effects: true })
    property string msg: ""
    property string confirmDelete: ""        // the id whose Delete asks "Sure?"
    property bool saveOpen: false             // the save form folds away until it is wanted
    property bool importOpen: false           // so does "add a look from a file"
    property string menuFor: ""               // the id whose ... menu (Update, Export, Delete) is open
    readonly property string partsArg: { var a = []; for (var i = 0; i < partList.length; i++) if (picked[partList[i][0]]) a.push(partList[i][0]); return a.join(",") }
    readonly property bool canSave: nameIn.text.trim() !== "" && partsArg !== ""

    function refresh() { listProc.running = false; listProc.running = true }
    Component.onCompleted: refresh()
    Timer { id: later; interval: 1400; onTriggered: lk.refresh() }       // the script needs a moment: the list is read again after it
    function run(args) {
        if (shell && shell.fxRun) shell.fxRun(args)
        else Quickshell.execDetached(["python3", script].concat(args))
        later.restart()
    }
    function runPlain(args) { Quickshell.execDetached(["python3", script].concat(args)); later.restart() }

    function nameOf(id) { for (var i = 0; i < looks.length; i++) if (looks[i].id === id) return looks[i].name; return id }
    function partsText(arr) {
        var out = []
        for (var i = 0; i < partList.length; i++) if (arr.indexOf(partList[i][0]) >= 0) out.push(partList[i][1])
        return out.length === partList.length ? "Everything" : out.join(" · ")
    }
    function saveNew() {
        if (!canSave) return
        var n = nameIn.text.trim()
        run(["look", "save", n, "--parts", partsArg, "--no-reload"])
        msg = "Saved \u201c" + n + "\u201d"
        nameIn.text = ""
    }

    Process {
        id: listProc
        command: ["python3", lk.script, "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    lk.looks = (d.looks || []).filter(function (l) { return l.id !== pend.key })
                    lk.current = d.current || ""
                    lk.hasUndo = !!d.hasUndo
                } catch (e) { /* keep the list that is shown */ }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: "Your saved looks. Wear one with a tap."
        color: lk.pal.muted; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; wrapMode: Text.WordWrap
    }

    // ---- the saved looks first: one Apply, and a ... menu for the rest
    Text {
        visible: lk.looks.length === 0
        Layout.fillWidth: true
        text: "No saved looks yet. Dress the desktop the way you like it, then press Save this look."
        color: lk.pal.muted; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; wrapMode: Text.WordWrap
    }
    Repeater {
        model: lk.looks
        delegate: Rectangle {
            id: card
            required property var modelData
            readonly property bool isOn: lk.current === modelData.id
            readonly property bool menuOpen: lk.menuFor === modelData.id
            Layout.fillWidth: true
            implicitHeight: gone.key === modelData.id ? 0 : cardCol.implicitHeight + 24
            opacity: gone.key === modelData.id ? 0 : 1
            clip: gone.key === modelData.id
            Behavior on opacity { NumberAnimation { duration: 140 } }
            radius: 16
            color: lk.pal.zen ? lk.pal.fill : Qt.alpha(lk.pal.bg, 0.45)
            border.width: isOn ? 1 : 0
            border.color: Qt.alpha(lk.pal.accent, 0.7)
            Behavior on implicitHeight { NumberAnimation { duration: lk.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: lk.pal.curve } }
            ColumnLayout {
                id: cardCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        Layout.preferredWidth: 96; Layout.preferredHeight: 56
                        radius: card.radius - cardCol.anchors.margins; clip: true
                        color: Qt.alpha(lk.pal.accent, 0.12)
                        Image {
                            anchors.fill: parent
                            visible: card.modelData.wallpaper !== ""
                            source: card.modelData.wallpaper !== "" ? "file://" + card.modelData.wallpaper : ""
                            sourceSize: Qt.size(192, 112)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: card.modelData.name + (card.isOn ? "   \u00b7   on now" : "")
                            color: card.isOn ? lk.pal.accent : lk.pal.text
                            font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; font.weight: Font.Medium; elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: lk.partsText(card.modelData.parts)
                            color: lk.pal.muted; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody - 1; elide: Text.ElideRight
                        }
                    }
                    Chip { pal: lk.pal; label: "Apply"; primary: true; onClicked: { lk.confirmDelete = ""; lk.run(["look", "apply", card.modelData.id]); lk.msg = "Applying \u201c" + card.modelData.name + "\u201d" } }
                    Chip { pal: lk.pal; label: "\u22ef"; on: card.menuOpen; tip: "More"; tipAlign: "right"; padX: 14; onClicked: { lk.confirmDelete = ""; lk.menuFor = card.menuOpen ? "" : card.modelData.id } }
                }
                SetFold {
        pal: lk.pal
                    open: card.menuOpen
                    ActionRow {
                        Layout.fillWidth: true
                        gap: 8
                        pal: lk.pal
                        controls: [
                            Chip { pal: lk.pal; label: "Update"; tip: "Save the way it looks now over this look"; onClicked: { lk.run(["look", "save", card.modelData.name, "--parts", card.modelData.parts.join(","), "--no-reload"]); lk.msg = "Updated \u201c" + card.modelData.name + "\u201d"; lk.menuFor = "" } },
                            Chip { pal: lk.pal; label: "Export"; tip: "Writes " + card.modelData.id + ".halcyon-look.tar.gz in your home folder"; onClicked: { lk.runPlain(["look", "export", card.modelData.id]); lk.msg = "Exported to ~/" + card.modelData.id + ".halcyon-look.tar.gz"; lk.menuFor = "" } },
                            Chip {
                                pal: lk.pal
                                danger: true
                                label: "Delete"
                                onClicked: {
                                    lk.menuFor = ""; lk.removeLook(card.modelData.id)
                                }
                            }
                        ]
                    }
                }
            }
        }
    }

    // ---- what is not needed every day stays folded: saving a new look, adding one from a file
    ActionRow {
        Layout.fillWidth: true
        gap: 8
        pal: lk.pal
        controls: [
            Chip { pal: lk.pal; label: "Save this look"; on: lk.saveOpen; onClicked: { lk.saveOpen = !lk.saveOpen; if (lk.saveOpen) lk.importOpen = false } },
            Chip { pal: lk.pal; label: "Add from a file"; on: lk.importOpen; onClicked: { lk.importOpen = !lk.importOpen; if (lk.importOpen) lk.saveOpen = false } },
            Chip { pal: lk.pal; label: "Undo last change"; property bool offered: lk.hasUndo; onClicked: { lk.run(["look", "undo"]); lk.msg = "Went back" } }
        ]
    }
    Text {
        Layout.fillWidth: true
        text: lk.msg
        color: lk.pal.accent; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; elide: Text.ElideRight
    }

    SetFold {
        pal: lk.pal
        open: lk.saveOpen
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 40
            radius: 12
            color: lk.pal.zen ? lk.pal.field : Qt.alpha(lk.pal.bg, 0.55)
            border.width: nameIn.activeFocus ? 1 : 0
            border.color: lk.pal.accent
            TextInput {
                id: nameIn
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                maximumLength: 40
                color: lk.pal.text
                selectionColor: Qt.alpha(lk.pal.accent, 0.4)
                font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody
                font.hintingPreference: Font.PreferNoHinting
                Keys.onReturnPressed: lk.saveNew()
                Text { anchors.verticalCenter: parent.verticalCenter; visible: nameIn.text === ""; text: "Name this look (Forest night, Work, Minimal ...)"; color: lk.pal.muted; font: nameIn.font }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            SDrop {
                Layout.preferredWidth: 240
                Layout.alignment: Qt.AlignTop
                pal: lk.pal
                multi: true
                items: { var o = []; for (var i = 0; i < lk.partList.length; i++) o.push({ t: lk.partList[i][1], on: !!lk.picked[lk.partList[i][0]] }); return o }
                summary: { var n = 0; for (var i = 0; i < lk.partList.length; i++) if (lk.picked[lk.partList[i][0]]) n++; return n === lk.partList.length ? "Remember everything" : "Remember " + n + " of " + lk.partList.length }
                onPicked: i => { var p = {}; for (var k in lk.picked) p[k] = lk.picked[k]; var key = lk.partList[i][0]; p[key] = !p[key]; lk.picked = p }
            }
            Item { Layout.fillWidth: true }
            Chip { Layout.alignment: Qt.AlignTop; pal: lk.pal; label: "Save"; primary: true; opacity: lk.canSave ? 1 : 0.45; onClicked: lk.saveNew() }
        }
    }

    SetFold {
        pal: lk.pal
        open: lk.importOpen
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 12
                color: lk.pal.zen ? lk.pal.field : Qt.alpha(lk.pal.bg, 0.55)
                border.width: impIn.activeFocus ? lk.pal.focusRing : 0
                border.color: lk.pal.lineFocus
                TextInput {
                    id: impIn
                    anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true; selectByMouse: true
                    color: lk.pal.text
                    font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody
                    font.hintingPreference: Font.PreferNoHinting
                    Keys.onReturnPressed: importNow()
                    function importNow() { var p = text.trim(); if (p === "") return; lk.runPlain(["look", "import", p.replace(/^~/, Quickshell.env("HOME"))]); lk.msg = "Added the look from that file"; text = ""; lk.importOpen = false }
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: impIn.text === ""; text: "A look from a file (~/Forest.halcyon-look.tar.gz)"; color: lk.pal.muted; font: impIn.font }
                }
            }
            Chip { pal: lk.pal; label: "Add"; primary: true; onClicked: impIn.importNow() }
        }
    }
}
