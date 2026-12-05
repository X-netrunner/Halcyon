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

    readonly property var shell: root ? root.env : null
    readonly property var pal: root ? root.pal : null
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-looks.py"
    property var looks: []
    property string current: ""
    property bool hasUndo: false
    property var partList: [["wallpaper", "Wallpaper"], ["widgets", "Widgets"], ["colours", "Colours"], ["bar", "Bar & panels"], ["effects", "Effects"]]
    property var picked: ({ wallpaper: true, widgets: true, colours: true, bar: true, effects: true })
    property string msg: ""
    property string confirmDelete: ""        // the id whose Delete asks "Sure?"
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
                    lk.looks = d.looks || []
                    lk.current = d.current || ""
                    lk.hasUndo = !!d.hasUndo
                } catch (e) { /* keep the list that is shown */ }
            }
        }
    }

    // ---- save what it looks like now
    Text {
        Layout.fillWidth: true
        text: "Save how your desktop looks now, and bring it back whenever you like."
        color: lk.pal.muted; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; wrapMode: Text.WordWrap
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 38
        radius: height / 2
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
    Flow {
        Layout.fillWidth: true
        spacing: 8
        Text { text: "Remember"; color: lk.pal.muted; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; height: 36; verticalAlignment: Text.AlignVCenter }
        Repeater {
            model: lk.partList
            delegate: Chip {
                required property var modelData
                pal: lk.pal
                label: modelData[1]
                on: !!lk.picked[modelData[0]]
                onClicked: { var p = {}; for (var k in lk.picked) p[k] = lk.picked[k]; p[modelData[0]] = !p[modelData[0]]; lk.picked = p }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Text { Layout.fillWidth: true; text: lk.msg; color: lk.pal.accent; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; elide: Text.ElideRight }
        Chip { pal: lk.pal; label: "Undo last change"; visible: lk.hasUndo; onClicked: { lk.run(["look", "undo"]); lk.msg = "Went back" } }
        Chip { pal: lk.pal; label: "Save this look"; primary: true; opacity: lk.canSave ? 1 : 0.45; onClicked: lk.saveNew() }
    }

    // ---- the saved looks
    Text {
        visible: lk.looks.length === 0
        Layout.fillWidth: true
        text: "No saved looks yet. Dress the desktop the way you like it, name it above and press Save."
        color: lk.pal.muted; font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody; wrapMode: Text.WordWrap
    }
    Repeater {
        model: lk.looks
        delegate: Rectangle {
            id: card
            required property var modelData
            readonly property bool isOn: lk.current === modelData.id
            Layout.fillWidth: true
            implicitHeight: row.implicitHeight + 24
            radius: 14
            color: lk.pal.zen ? lk.pal.fill : Qt.alpha(lk.pal.bg, 0.45)
            border.width: isOn ? 1 : 0
            border.color: Qt.alpha(lk.pal.accent, 0.7)
            RowLayout {
                id: row
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                spacing: 12
                Rectangle {
                    Layout.preferredWidth: 96; Layout.preferredHeight: 56
                    radius: 10; clip: true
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
                Flow {
                    Layout.maximumWidth: 330
                    spacing: 6
                    layoutDirection: Qt.RightToLeft
                    Chip { pal: lk.pal; label: "Apply"; primary: true; onClicked: { lk.confirmDelete = ""; lk.run(["look", "apply", card.modelData.id]); lk.msg = "Applying \u201c" + card.modelData.name + "\u201d" } }
                    Chip { pal: lk.pal; label: "Update"; tip: "Save the way it looks now over this look"; onClicked: { lk.run(["look", "save", card.modelData.name, "--parts", card.modelData.parts.join(","), "--no-reload"]); lk.msg = "Updated \u201c" + card.modelData.name + "\u201d" } }
                    Chip { pal: lk.pal; label: "Export"; tip: "Writes " + card.modelData.id + ".halcyon-look.tar.gz in your home folder"; onClicked: { lk.runPlain(["look", "export", card.modelData.id]); lk.msg = "Exported to ~/" + card.modelData.id + ".halcyon-look.tar.gz" } }
                    Chip {
                        pal: lk.pal
                        danger: true
                        label: lk.confirmDelete === card.modelData.id ? "Sure?" : "Delete"
                        onClicked: {
                            if (lk.confirmDelete === card.modelData.id) { lk.confirmDelete = ""; lk.runPlain(["look", "delete", card.modelData.id]); lk.msg = "Deleted" }
                            else lk.confirmDelete = card.modelData.id
                        }
                    }
                }
            }
        }
    }

    // ---- a look from a friend
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 38
            radius: height / 2
            color: lk.pal.zen ? lk.pal.field : Qt.alpha(lk.pal.bg, 0.55)
            TextInput {
                id: impIn
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                color: lk.pal.text
                font.family: lk.pal.uiFont; font.pixelSize: lk.pal.tBody
                font.hintingPreference: Font.PreferNoHinting
                Keys.onReturnPressed: importNow()
                function importNow() { var p = text.trim(); if (p === "") return; lk.runPlain(["look", "import", p.replace(/^~/, Quickshell.env("HOME"))]); lk.msg = "Added the look from that file"; text = "" }
                Text { anchors.verticalCenter: parent.verticalCenter; visible: impIn.text === ""; text: "Add a look from a file (~/Forest.halcyon-look.tar.gz)"; color: lk.pal.muted; font: impIn.font }
            }
        }
        Chip { pal: lk.pal; label: "Add"; onClicked: impIn.importNow() }
    }
}
