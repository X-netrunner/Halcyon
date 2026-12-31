import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "Binds.js" as Binds

// Every shortcut, gesture and command, in two layouts like Settings: a tree (same look as the SUPER+TAB tree, the default) or
// pages (a menu of groups on the left, one group at a time on the right). Only the tree is offered.
// Tree: every shortcut as a tree (same look as the SUPER+TAB tree): the root splits into branches
// (Apps, Windows, ...), each branch has its leaves, a leaf is a keycap row.
//   Type to search.   Click a shortcut to change it: pick the modifiers, press the key, Enter (or Save).
//   "Your shortcuts" holds the ones you added (key combination -> command).   Esc closes (or cancels an edit).
// Open: SUPER+/, `>cheatsheet` in the launcher, Settings > Shortcuts.
// Changes are saved by shell.qml (binds.json + binds.lua) and applied with a Hyprland reload.
Scope {
    id: root
    property var pal
    property bool stars: true             // constellations in this box (Settings > Constellations)
    property int flyCount: 0              // moving stars drifting in this box (0 = none): set by shell.qml from Resource use
    property int flyLoop: 150000          // ms for one slow pass of them
    property string sysmode: ""
    property var starData: null
    property bool profileStars: true
    property bool open: false
    // the window stays a moment after it closes, so its fade-out plays (it used to vanish at once)
    property bool linger: false
    Connections { target: root; function onOpenChanged() { if (!root.open) { root.linger = true; lingerT.restart() } } }
    Timer { id: lingerT; interval: (root.pal ? root.pal.dMed : 300) + 80; onTriggered: root.linger = false }
    property bool consoleOpen: false
    property string style: "tree"        // only the tree is offered
    readonly property bool pagesMode: style === "pages"
    property string page: ""              // pages layout: the group id on show ("" = the first)
    readonly property real lx: pagesMode ? 0 : 62     // where a row starts (the tree needs room for its branch)
    property bool hasSysmode: false       // sysmode is installed: the shortcuts that need it are listed (Binds.js: needs "sysmode")

    // owned by shell.qml
    property var keyMap: ({})          // id -> keys you chose ("none" = switched off)
    property var customs: []           // [{ label, keys, cmd }]
    signal rebind(string id, string keys)                                // keys "" = back to the default
    signal customSaved(int index, string label, string keys, string cmd) // index -1 = new
    property var undoer: null
    signal customRemoved(int index)

    function show() { open = true }
    function hide() { open = false }
    function toggle() { open = !open }

    // ---------------------------------------------------------------- editing state (one leaf at a time)
    property string editId: ""         // "" none | a bind id | "custom:<n>" | "custom:new"
    property var editMods: ({})
    property string editKey: ""
    property string editLabel: ""
    property string editCmd: ""
    property string editError: ""
    property bool pickOpen: false      // the "pick an app" list under the command box is open
    property string autoLabel: ""      // the name filled in by picking an app (replaced when you pick another one)
    property bool capturing: false
    property int focusReq: 0           // bumped to ask the window to put the cursor back in the search box
    property bool typing: false        // true while keys are being typed: the starfield rests

    function startEdit(rec) {
        var p = Binds.parse(rec.keys === "none" ? rec.def : rec.keys)
        // text first, id last: the text boxes fill themselves from these when the editor appears
        editLabel = rec.custom >= 0 ? rec.label : ""
        editCmd = rec.custom >= 0 ? rec.cmd : ""
        editMods = rec.id === "custom:new" ? ({ SUPER: true }) : p.mods
        editKey = rec.id === "custom:new" ? "" : p.key
        editError = ""
        capturing = false
        pickOpen = false
        autoLabel = ""
        editId = rec.id
    }
    function cancelEdit() { editId = ""; capturing = false; editError = ""; pickOpen = false; focusReq++ }
    // an app chosen in the list fills the command (and the name, unless you typed your own)
    function useApp(app) {
        editCmd = app.cmd
        if (editLabel.trim() === "" || editLabel === autoLabel) { editLabel = app.name; autoLabel = app.name }
        pickOpen = false
        editError = ""
    }
    function toggleMod(m) {
        var o = {}
        for (var k in editMods) o[k] = editMods[k]
        if (o[m]) delete o[m]; else o[m] = true
        editMods = o
        editError = ""
    }
    function saveEdit() {
        if (editKey === "") { editError = "Press the key first"; return }
        var hasMod = false
        for (var k in editMods) if (editMods[k]) hasMod = true
        if (!hasMod && !Binds.mayBeAlone(editKey)) { editError = "Add a modifier (Super, Ctrl, Alt or Shift), or that key would stop working everywhere"; return }
        var keys = Binds.build(editMods, editKey)
        var clash = Binds.conflict(keys, editId, keyMap, customs)
        if (clash !== "") { editError = "Already used by: " + clash; return }
        if (editId.indexOf("custom:") === 0) {
            if (editCmd.trim() === "") { editError = "Type the command to run"; return }
            var idx = editId === "custom:new" ? -1 : parseInt(editId.substring(7))
            customSaved(idx, editLabel.trim() !== "" ? editLabel.trim() : editCmd.trim(), keys, editCmd.trim())
        } else {
            // same as the default -> just forget the override
            var def = ""
            for (var g = 0; g < Binds.groups.length; g++)
                for (var i = 0; i < Binds.groups[g].items.length; i++)
                    if (Binds.groups[g].items[i].id === editId) def = Binds.groups[g].items[i].keys
            rebind(editId, Binds.norm(keys) === Binds.norm(def) ? "" : keys)
        }
        cancelEdit()
    }

    // ---------------------------------------------------------------- the tree data (rebuilt when the search or a shortcut changes)
    property string query: ""
    // the new style's pages: taller rows on a soft fill, and a long page in two columns on a wide window (it was one tight list)
    readonly property bool roomy: pal.zen && pagesMode
    property real cardW: 0
    readonly property int colCount: pagesMode ? (roomy && cardW >= 1000 ? 2 : 1) : (cardW > 0 ? (cardW >= 1180 ? 3 : (cardW >= 780 ? 2 : 1)) : 2)

    function visibleGroups() {
        var q = query.toLowerCase().trim()
        var out = [], sig = ""
        for (var g = 0; g < Binds.groups.length; g++) {
            var grp = Binds.groups[g]
            var items = []
            for (var i = 0; i < grp.items.length; i++) {
                var it = grp.items[i]
                if (it.needs === "sysmode" && !hasSysmode) continue
                var keys = Binds.effectiveKeys(it, keyMap)
                var hay = (it.label + " " + keys + " " + Binds.parts(keys).join(" ") + " " + grp.title).toLowerCase()
                if (q !== "" && hay.indexOf(q) < 0) continue
                items.push({ id: it.id || "", label: it.label, kind: it.kind || "bind", keys: keys, def: it.keys,
                             editable: !!it.id, custom: -1, cmd: "", changed: !!it.id && keyMap[it.id] !== undefined })
                sig += (it.id || "") + "|" + it.label + "|" + keys + "|" + (it.kind || "") + "|" + (!!it.id && keyMap[it.id] !== undefined) + ";"
            }
            if (items.length > 0) { out.push({ id: grp.id, title: grp.title, items: items, custom: false }); sig += "#" + grp.id + ";" }
        }
        var cit = []
        for (var c = 0; c < customs.length; c++) {
            var cu = customs[c]
            var chay = (cu.label + " " + cu.cmd + " " + cu.keys + " " + Binds.parts(cu.keys).join(" ")).toLowerCase()
            if (q !== "" && chay.indexOf(q) < 0) continue
            cit.push({ id: "custom:" + c, label: cu.label, kind: "bind", keys: cu.keys, def: cu.keys, editable: true, custom: c, cmd: cu.cmd, changed: false })
            sig += "c" + c + "|" + cu.label + "|" + cu.keys + "|" + cu.cmd + ";"
        }
        if (q === "" || cit.length > 0) { out.push({ id: "custom", title: "Your shortcuts", items: cit, custom: true }); sig += "#custom;" }
        out.sig = sig
        return out
    }
    readonly property var _gc: ({ sig: "", out: [] })    // last result, mutated in place (never re-assigned)
    readonly property var groupsNow: {
        var a = query; var b = keyMap; var c = customs; var d = hasSysmode
        var r = visibleGroups()
        if (r.sig === _gc.sig) return _gc.out
        _gc.sig = r.sig; _gc.out = r
        return r
    }
    // pages layout: the page picked in the menu, or every group that matches while a search is typed
    readonly property string curPage: {
        for (var i = 0; i < groupsNow.length; i++) if (groupsNow[i].id === page) return page
        return groupsNow.length > 0 ? groupsNow[0].id : ""
    }
    readonly property var columns: {
        if (pagesMode) {
            var one = []
            for (var q = 0; q < groupsNow.length; q++) if (query.trim() !== "" || groupsNow[q].id === curPage) one.push(groupsNow[q])
            if (colCount < 2) return [one]
            if (one.length === 1) {
                // one page: its rows split in two halves side by side (the second half keeps the "add your own" row)
                var g0 = one[0], half = Math.ceil(g0.items.length / 2)
                if (g0.items.length < 6) return [one]
                return [[{ id: g0.id, title: g0.title, items: g0.items.slice(0, half), custom: false }],
                        [{ id: g0.id, title: g0.title, items: g0.items.slice(half), custom: g0.custom }]]
            }
            var pc = [[], []], ph = [0, 0]
            for (var k = 0; k < one.length; k++) { var b = ph[0] <= ph[1] ? 0 : 1; pc[b].push(one[k]); ph[b] += one[k].items.length + 2 }
            return pc
        }
        var n = colCount || 2, cols = [], hs = []
        for (var i = 0; i < n; i++) { cols.push([]); hs.push(0) }
        for (var g = 0; g < groupsNow.length; g++) {
            var best = 0
            for (var j = 1; j < n; j++) if (hs[j] < hs[best]) best = j
            if (cols[best]) {
                cols[best].push(groupsNow[g])
                hs[best] += groupsNow[g].items.length + 2 + (groupsNow[g].custom ? 1 : 0)
            }
        }
        return cols
    }
    readonly property int shownCount: { var n = 0; for (var g = 0; g < groupsNow.length; g++) n += groupsNow[g].items.length; return n }
    readonly property bool oneGroup: pagesMode && query.trim() === ""      // the menu already names the group: no title row
    // columns that actually hold a group: the tree lines are drawn for those only (a search with few hits = one line,
    // nothing found = no line at all)
    readonly property int usedCols: {
        var n = 0
        for (var i = 0; i < columns.length; i++) if (columns[i].length > 0) n = i + 1
        return n
    }

    onOpenChanged: {
        if (open) { query = ""; editId = ""; capturing = false }
    }

    // ---------------------------------------------------------------- small pieces
    // a keycap: one key of a shortcut
    component Cap: Rectangle {
        id: cap
        property var pal
        property string label: ""
        property color tint: cap.pal.accent
        property bool dim: false
        implicitWidth: Math.max(22, capText.implicitWidth + 14)
        implicitHeight: 22
        radius: 6
        color: Qt.alpha(tint, dim ? 0.06 : 0.14)
        border.width: 1
        border.color: Qt.alpha(tint, dim ? 0.18 : 0.38)
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: capText
            anchors.centerIn: parent
            text: cap.label
            color: cap.dim ? cap.pal.muted : cap.pal.text
            font.family: cap.pal.uiFont
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }

    // single-line text box
    component Field: Rectangle {
        id: fld
        property var pal
        property alias text: inp.text
        property string placeholder: ""
        signal accepted()
        signal escaped()
        implicitHeight: 30
        radius: 10
        color: fld.pal.zen ? fld.pal.field : Qt.alpha(fld.pal.bg, 0.55)
        border.width: fld.pal.zen && !inp.activeFocus ? 0 : 1
        border.color: inp.activeFocus ? fld.pal.lineFocus : fld.pal.line
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
            visible: inp.text === "" && !inp.activeFocus
            text: fld.placeholder
            color: fld.pal.muted; font.family: fld.pal.uiFont; font.pixelSize: fld.pal.tBody
        }
        TextInput { font.hintingPreference: Font.PreferNoHinting;
            id: inp
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            color: fld.pal.text
            selectionColor: Qt.alpha(fld.pal.accent, 0.4)
            selectedTextColor: fld.pal.text
            font.family: fld.pal.uiFont; font.pixelSize: fld.pal.tBody
            clip: true
            onAccepted: fld.accepted()
            Keys.onEscapePressed: fld.escaped()
        }
    }

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "island-keys"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: (root.open && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Item {
            id: fade
            anchors.fill: parent
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            focus: root.open
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) { if (root.editId !== "") root.cancelEdit(); else root.hide(); e.accepted = true }
                else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && root.editId !== "" && !root.capturing) { root.saveEdit(); e.accepted = true }
            }
            Timer { id: typingT; interval: 220; onTriggered: root.typing = false }

            Rectangle { anchors.fill: parent; color: Qt.alpha(root.pal.bg, 0.55) }
            MouseArea { anchors.fill: parent; onClicked: root.hide() }

            Glass {
                id: card
                UndoBar { pal: root.pal; pending: root.undoer; z: 50; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; width: 320 }
                pal: root.pal
                anchors.centerIn: parent
                width: Math.min(parent.width - 80, 1360)
                height: parent.height - 80
                // the root scope can not see `card` (it lives in a LazyLoader): the column count reads this instead
                onWidthChanged: root.cardW = width
                Component.onCompleted: root.cardW = width
                radius: root.pal.rXl
                opacityBody: root.pal.glassSolid - 0.02
                border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
                scale: root.open ? 1 : 0.96
                Behavior on scale { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                MouseArea { anchors.fill: parent }   // swallow clicks

                Backdrop { visible: root.open && root.stars; anchors.fill: parent; anchors.margins: 12; pal: root.pal; mode: root.sysmode; avatarStars: root.starData; profileStars: root.profileStars; dots: 14; artStrength: 0.6; artFit: 0.85; paused: root.typing }
                BarStars { anchors.fill: parent; anchors.margins: 12; pal: root.pal; count: root.flyCount; loopMs: root.flyLoop; sizeScale: 1.3; active: root.open; visible: root.open && root.flyCount > 0 }

                // ---------------- header: just the title and the close
                RowLayout {
                    id: head
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                    spacing: 14
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: !root.pal.zen; text: String.fromCodePoint(0xF030C); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: 22 }
                    BoxTitle { pal: root.pal; size: 20; title: "Shortcuts" }
                    RoundBtn { pal: root.pal; glyph: "✕"; size: 32; onClicked: root.hide() }
                }

                // ---------------- the bottom bar: the search and the view switch (the title bar stays clean)
                RowLayout {
                    id: foot
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24 }
                    spacing: 12
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 560
                        implicitHeight: 38
                        radius: 19
                        color: "transparent"
                        SearchExpand {
                            id: searchFx
                            pal: root.pal
                            input: search
                            color: root.pal.zen ? root.pal.field : Qt.alpha(root.pal.bg, 0.55)
                            border.width: root.pal.zen && !search.activeFocus ? 0 : 1
                            border.color: search.activeFocus ? root.pal.lineFocus : root.pal.line
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            text: String.fromCodePoint(0xF0349)
                            color: root.pal.muted; font.family: root.pal.font; font.pixelSize: 15
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            anchors.left: parent.left; anchors.leftMargin: 38; anchors.verticalCenter: parent.verticalCenter
                            visible: search.text === ""
                            opacity: searchFx.t
                            text: "Search shortcuts"
                            color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                        }
                        TextInput { font.hintingPreference: Font.PreferNoHinting;
                            id: search
                            opacity: searchFx.t
                            anchors.fill: parent; anchors.leftMargin: 38; anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.pal.text
                            selectionColor: Qt.alpha(root.pal.accent, 0.4)
                            font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                            clip: true
                            Component.onCompleted: forceActiveFocus()
                            // one filter + rebuild after a short pause instead of one per key
                            onTextChanged: { root.typing = true; typingT.restart(); qDebounce.restart() }
                            Timer { id: qDebounce; interval: 130; onTriggered: root.query = search.text }
                            Timer { running: root.open; interval: 80; onTriggered: search.forceActiveFocus() }
                            Connections { target: root; function onFocusReqChanged() { search.forceActiveFocus() } }
                            Keys.onEscapePressed: { if (root.editId !== "") root.cancelEdit(); else root.hide() }
                            Keys.onReturnPressed: { if (root.editId !== "") root.saveEdit() }
                            Keys.onEnterPressed: { if (root.editId !== "") root.saveEdit() }
                        }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: !root.pal.zen
                        text: root.shownCount + " shown  ·  click one to change it"
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
                    }
                    Item { Layout.fillWidth: true }
                }

                // ---------------- pages layout: the menu of groups
                RoundMask { id: menuMask; width: menu.width; height: menu.height; topRadius: root.pal.rMd; bottomRadius: root.pal.rMd }
                Flickable {
                    id: menu
                    visible: root.pagesMode
                    anchors { left: parent.left; top: head.bottom; bottom: foot.top; margins: 24; topMargin: 20; bottomMargin: 16 }
                    width: 210
                    contentWidth: width
                    contentHeight: menuCol.height
                    clip: true
                    layer.enabled: true         // curved edges: the content is cut by menuMask (RoundMask.qml), not by a straight line
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: menuMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                    RubberBand { pal: root.pal }
                    Column {
                        id: menuCol
                        width: menu.width
                        spacing: 4
                        Repeater {
                            model: root.pagesMode ? root.groupsNow : []
                            delegate: Rectangle {
                                id: mi
                                required property var modelData
                                readonly property bool cur: root.query.trim() === "" && mi.modelData.id === root.curPage
                                width: menuCol.width
                                height: 36
                                radius: 12
                                color: mi.cur ? (mma.pressed ? Qt.alpha(root.pal.accent, 0.24) : Qt.alpha(root.pal.accent, 0.16)) : (mma.pressed ? root.pal.surfaceHi : (mma.containsMouse ? Qt.alpha(root.pal.surfaceHi, 0.8) : "transparent"))
                                border.width: mi.cur ? 1 : 0
                                border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.45)
                                Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                                    text: mi.modelData.title
                                    color: mi.cur ? root.pal.text : root.pal.muted
                                    font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                                    font.weight: mi.cur ? Font.Medium : Font.Normal
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                                    text: mi.modelData.items.length
                                    color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
                                }
                                MouseArea {
                                    id: mma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.cancelEdit(); search.text = ""; root.query = ""; root.page = mi.modelData.id; scroll.contentY = 0 }
                                }
                            }
                        }
                    }
                }

                // ---------------- the tree (tree layout) / the list of the page (pages layout)
                RoundMask { id: scrollMask; width: scroll.width; height: scroll.height; topRadius: root.pal.rMd; bottomRadius: root.pal.rMd }
                Flickable {
                    id: scroll
                    anchors { left: root.pagesMode ? menu.right : parent.left; right: parent.right; top: head.bottom; bottom: foot.top; margins: 24; topMargin: 20; bottomMargin: 16; leftMargin: root.pagesMode ? 22 : 26 }
                    contentWidth: width
                    contentHeight: tree.height + 12
                    clip: true
                    layer.enabled: true         // curved edges: the content is cut by scrollMask (RoundMask.qml), not by a straight line
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: scrollMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                    RubberBand { pal: root.pal }

                    Item {
                        id: tree
                        width: scroll.width
                        readonly property real gap: 28
                        // pages: as many columns as the page really fills (a short page is one full-width column, not half the window and a blank half)
                        readonly property int nCols: root.pagesMode ? Math.max(1, root.usedCols) : root.colCount
                        readonly property real colW: (width - (nCols - 1) * gap) / nCols
                        readonly property real barY: 72
                        readonly property real colsY: root.pagesMode ? 0 : 98
                        property real colsH: 0
                        height: colsY + colsH + 8

                        // lowest hanging point of every column, to size the whole tree
                        function measure() {
                            var h = 0
                            for (var i = 0; i < colRep.count; i++) {
                                var c = colRep.itemAt(i)
                                if (c) h = Math.max(h, c.height)
                            }
                            colsH = h
                        }

                        // time for the pulses that run down the branches
                        property real tt: 0
                        NumberAnimation on tt { from: 0; to: 1; duration: 3600; loops: Animation.Infinite; running: false && root.open }

                        // ---- root node
                        Rectangle {
                            id: rootNode
                            visible: !root.pagesMode
                            width: rootRow.implicitWidth + 36
                            height: 42
                            radius: 21
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 0
                            color: Qt.alpha(root.pal.accent, 0.16)
                            border.width: 1
                            border.color: Qt.alpha(root.pal.accent, 0.55)
                            Row {
                                id: rootRow
                                anchors.centerIn: parent
                                spacing: 10
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(0xF030C); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "Halcyon"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tTitle; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: Binds.countAll(root.customs, root.hasSysmode) + " things you can do"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; anchors.verticalCenter: parent.verticalCenter }
                            }
                        }

                        // ---- branches from the root to every column: one stem, one bar, one drop per column
                        Rectangle { visible: !root.pagesMode && root.usedCols > 0; x: tree.width / 2; y: rootNode.height; width: 1; height: tree.barY - rootNode.height; color: Qt.alpha(root.pal.accent, 0.45) }
                        Rectangle {
                            visible: !root.pagesMode && root.usedCols > 0
                            readonly property real firstX: 10
                            readonly property real lastX: (Math.max(1, root.usedCols) - 1) * (tree.colW + tree.gap) + 10
                            x: Math.min(firstX, tree.width / 2)
                            y: tree.barY
                            width: Math.max(1, Math.max(lastX, tree.width / 2) - x)
                            height: 1
                            color: Qt.alpha(root.pal.accent, 0.45)
                        }
                        Repeater {
                            model: root.pagesMode ? 0 : root.usedCols
                            delegate: Item {
                                required property int index
                                readonly property real cx: index * (tree.colW + tree.gap) + 10
                                Rectangle { x: parent.cx; y: tree.barY; width: 1; height: tree.colsY - tree.barY; color: Qt.alpha(root.pal.accent, 0.45) }
                                Rectangle { x: parent.cx - 3; y: tree.barY - 3; width: 7; height: 7; radius: 3.5; color: root.pal.accent; opacity: 0.8 }
                                // pulse travelling down the drop
                                Rectangle {
                                    visible: root.pal.motion > 0.3
                                    x: parent.cx - 2
                                    y: tree.barY + (tree.colsY - tree.barY) * ((tree.tt + index * 0.23) % 1)
                                    width: 5; height: 5; radius: 2.5
                                    color: root.pal.accent
                                    opacity: Math.sin(((tree.tt + index * 0.23) % 1) * Math.PI) * 0.9
                                }
                            }
                        }

                        // ---- the columns of branches
                        Repeater {
                            id: colRep
                            model: root.columns
                            delegate: Column {
                                id: col
                                required property var modelData
                                required property int index
                                x: index * (tree.colW + tree.gap)
                                y: tree.colsY
                                width: tree.colW
                                spacing: 0
                                onHeightChanged: tree.measure()
                                Component.onCompleted: tree.measure()

                                Repeater {
                                    model: col.modelData
                                    delegate: Item {
                                        id: grp
                                        required property var modelData
                                        required property int index
                                        readonly property bool lastGroup: grp.index === col.modelData.length - 1
                                        width: col.width
                                        height: grpHead.height + leaves.height + 16

                                        // the column's trunk: runs down through every group
                                        Rectangle {
                                            visible: !root.pagesMode
                                            x: 10; y: 0; width: 1
                                            height: grp.lastGroup ? grpHead.height / 2 : grp.height
                                            color: Qt.alpha(root.pal.accent, 0.45)
                                        }

                                        // group node + title
                                        Item {
                                            id: grpHead
                                            visible: !root.oneGroup
                                            width: parent.width
                                            height: root.oneGroup ? 0 : 34
                                            Rectangle {
                                                visible: !root.pagesMode
                                                x: 3; anchors.verticalCenter: parent.verticalCenter
                                                width: 15; height: 15; radius: 7.5
                                                color: Qt.alpha(root.pal.accent, 0.25)
                                                border.width: 1.5
                                                border.color: root.pal.accent
                                                Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: root.pal.accent }
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                x: root.pagesMode ? 4 : 28; anchors.verticalCenter: parent.verticalCenter
                                                text: (root.pal.calm ? grp.modelData.title : grp.modelData.title.toUpperCase())
                                                color: root.pal.accent
                                                font.family: root.pal.uiFont
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                font.letterSpacing: root.pal.calm ? 0.2 : (1.4)
                                            }
                                        }

                                        // leaves
                                        Column {
                                            id: leaves
                                            y: grpHead.height
                                            width: parent.width
                                            spacing: 0

                                            Repeater {
                                                id: leafRep
                                                model: grp.modelData.items
                                                delegate: Item {
                                                    id: leaf
                                                    required property var modelData
                                                    required property int index
                                                    readonly property bool lastLeaf: leaf.index === grp.modelData.items.length - 1 && !grp.modelData.custom
                                                    readonly property bool editing: root.editId === leaf.modelData.id && leaf.modelData.id !== ""
                                                    readonly property bool isCustom: leaf.modelData.custom >= 0
                                                    readonly property bool isBind: leaf.modelData.kind === "bind"
                                                    readonly property bool off: leaf.modelData.keys === "none"
                                                    width: leaves.width
                                                    height: (root.roomy ? 48 : 32) + (leaf.editing ? editor.height + 8 : 0)

                                                    // sub-trunk + elbow
                                                    Rectangle { visible: !root.pagesMode; x: 34; y: 0; width: 1; height: leaf.lastLeaf ? 16 : leaf.height; color: Qt.alpha(root.pal.accent, 0.28) }
                                                    Rectangle { visible: !root.pagesMode; x: 34; y: 16; width: 16; height: 1; color: Qt.alpha(root.pal.accent, 0.28) }
                                                    Rectangle {
                                                        visible: !root.pagesMode
                                                        x: 50; y: 16 - 3; width: 6; height: 6; radius: 3
                                                        color: leaf.modelData.changed || leaf.isCustom ? root.pal.accent2 : Qt.alpha(root.pal.accent, 0.6)
                                                    }

                                                    // row: label on the left, keycaps on the right
                                                    Rectangle {
                                                        id: rowBg
                                                        x: root.lx; y: root.roomy ? 3 : 1
                                                        width: leaf.width - root.lx
                                                        height: root.roomy ? 42 : 30
                                                        radius: root.roomy ? root.pal.rMd : 9
                                                        color: leaf.editing ? Qt.alpha(root.pal.accent, 0.12)
                                                             : (ma.pressed && leaf.modelData.editable ? (root.roomy ? root.pal.wash3 : root.pal.surfaceHi)
                                                             : (ma.containsMouse && leaf.modelData.editable ? (root.roomy ? root.pal.fillHover : Qt.alpha(root.pal.surfaceHi, 0.8)) : (root.roomy ? root.pal.group : "transparent")))
                                                        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

                                                        Row {
                                                            id: keyRow
                                                            anchors.right: parent.right
                                                            anchors.rightMargin: root.roomy ? 14 : 8
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            spacing: 4
                                                            Repeater {
                                                                model: leaf.off ? ["off"] : (leaf.isBind ? Binds.parts(leaf.modelData.keys) : [leaf.modelData.keys])
                                                                delegate: Cap {
                                                                    required property string modelData
                                                                    pal: root.pal
                                                                    label: modelData
                                                                    dim: leaf.off || !leaf.isBind
                                                                    tint: leaf.modelData.kind === "cli" ? root.pal.accent2 : root.pal.accent
                                                                }
                                                            }
                                                        }
                                                        RowLayout {
                                                            anchors.left: parent.left; anchors.leftMargin: root.roomy ? 16 : 8
                                                            anchors.right: keyRow.left; anchors.rightMargin: 12
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            spacing: 8
                                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                Layout.fillWidth: !leaf.isCustom
                                                                text: leaf.modelData.label
                                                                elide: Text.ElideRight
                                                                color: leaf.off ? root.pal.muted : root.pal.text
                                                                font.family: root.pal.uiFont
                                                                font.pixelSize: root.roomy ? root.pal.tBody + 1 : root.pal.tBody
                                                            }
                                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                visible: leaf.isCustom
                                                                Layout.fillWidth: true
                                                                text: leaf.modelData.cmd
                                                                elide: Text.ElideRight
                                                                color: root.pal.muted
                                                                font.family: root.pal.mono
                                                                font.pixelSize: 12
                                                            }
                                                        }
                                                        MouseArea {
                                                            id: ma
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            enabled: leaf.modelData.editable
                                                            cursorShape: leaf.modelData.editable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                            onClicked: { if (leaf.editing) root.cancelEdit(); else root.startEdit(leaf.modelData) }
                                                        }
                                                    }

                                                    // ---- inline editor
                                                    Loader {
                                                        id: editor
                                                        active: leaf.editing         // built only for the row being edited (it was ~200 hidden editors, app list included)
                                                        visible: active
                                                        x: root.lx; y: root.roomy ? 50 : 36
                                                        width: leaf.width - root.lx
                                                        sourceComponent: Rectangle {
                                                            width: editor.width
                                                            height: edCol.implicitHeight + 24
                                                            radius: 12
                                                            color: root.pal.box(Qt.alpha(root.pal.surface, 0.95))
                                                            border.width: root.pal.bw
                                                            border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)

                                                            ColumnLayout {
                                                                id: edCol
                                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                                                spacing: 8

                                                                Field {
                                                                    id: edLabelF
                                                                    pal: root.pal
                                                                    visible: leaf.isCustom
                                                                    Layout.fillWidth: true
                                                                    placeholder: "Name (optional), e.g. Screen recorder"
                                                                    Component.onCompleted: text = root.editLabel
                                                                    onTextChanged: root.editLabel = text
                                                                    onAccepted: root.saveEdit()
                                                                    onEscaped: root.cancelEdit()
                                                                }
                                                                Field {
                                                                    id: edCmdF
                                                                    pal: root.pal
                                                                    visible: leaf.isCustom
                                                                    Layout.fillWidth: true
                                                                    placeholder: "Command to run, e.g. firefox --private-window"
                                                                    Component.onCompleted: text = root.editCmd
                                                                    onTextChanged: root.editCmd = text
                                                                    onAccepted: root.saveEdit()
                                                                    onEscaped: root.cancelEdit()
                                                                }
                                                                // the boxes follow what picking an app fills in
                                                                Connections {
                                                                    target: root
                                                                    function onEditCmdChanged() { if (edCmdF.text !== root.editCmd) edCmdF.text = root.editCmd }
                                                                    function onEditLabelChanged() { if (edLabelF.text !== root.editLabel) edLabelF.text = root.editLabel }
                                                                }
                                                                Chip {
                                                                    visible: leaf.isCustom
                                                                    Layout.alignment: Qt.AlignLeft
                                                                    pal: root.pal
                                                                    implicitHeight: 28
                                                                    label: root.pickOpen ? "Hide the app list" : "Pick an app instead of typing"
                                                                    on: root.pickOpen
                                                                    onClicked: root.pickOpen = !root.pickOpen
                                                                }
                                                                AppPicker {
                                                                    visible: leaf.isCustom && root.pickOpen
                                                                    Layout.fillWidth: true
                                                                    pal: root.pal
                                                                    placeholder: "Search apps"
                                                                    onPicked: app => root.useApp(app)
                                                                }

                                                                // modifiers + the key
                                                                Flow {
                                                                    Layout.fillWidth: true
                                                                    spacing: 6
                                                                    Repeater {
                                                                        model: [ { m: "SUPER", t: "Super" }, { m: "CTRL", t: "Ctrl" }, { m: "ALT", t: "Alt" }, { m: "SHIFT", t: "Shift" } ]
                                                                        delegate: Chip {
                                                                            required property var modelData
                                                                            pal: root.pal
                                                                            implicitHeight: 30
                                                                            label: modelData.t
                                                                            on: !!root.editMods[modelData.m]
                                                                            onClicked: root.toggleMod(modelData.m)
                                                                        }
                                                                    }
                                                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "+"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 15; height: 30; verticalAlignment: Text.AlignVCenter }
                                                                    // press-a-key box: click, then press the key
                                                                    Rectangle {
                                                                        id: capBox
                                                                        width: 170; height: 30; radius: 15
                                                                        color: root.capturing ? Qt.alpha(root.pal.accent, 0.2) : (capMa.containsMouse ? root.pal.surfaceHi : Qt.alpha(root.pal.surfaceHi, 0.9))
                                                                        transform: PressShrink { pal: root.pal; area: capMa }
                                                                        border.width: root.pal.zen && !(root.capturing) ? 0 : 1
                                                                        border.color: root.capturing || capMa.containsMouse ? root.pal.accent : root.pal.line
                                                                        Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                                                        focus: root.capturing
                                                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                            anchors.centerIn: parent
                                                                            text: root.capturing ? "press a key…" : (root.editKey !== "" ? Binds.parts(root.editKey).join("") : "click, then press a key")
                                                                            color: root.capturing || root.editKey === "" ? root.pal.muted : root.pal.text
                                                                            font.family: root.pal.uiFont
                                                                            font.pixelSize: root.pal.tBody
                                                                            font.weight: root.editKey !== "" && !root.capturing ? Font.Medium : Font.Normal
                                                                        }
                                                                        MouseArea {
                                                                            id: capMa
                                                                            anchors.fill: parent
                                                                            hoverEnabled: true
                                                                            cursorShape: Qt.PointingHandCursor
                                                                            onClicked: { root.capturing = true; root.editError = ""; capBox.forceActiveFocus() }
                                                                        }
                                                                        Keys.onPressed: e => {
                                                                            if (!root.capturing) return
                                                                            if (e.key === Qt.Key_Escape) { root.capturing = false; e.accepted = true; return }
                                                                            if (Binds.isModifierKey(e.key)) { e.accepted = true; return }
                                                                            var name = Binds.qtKey(e.key, e.modifiers)
                                                                            e.accepted = true
                                                                            if (name === "") { root.editError = "That key can not be used"; return }
                                                                            root.editKey = name
                                                                            // modifiers held while pressing it are taken over too
                                                                            var held = Binds.qtMods(e.modifiers)
                                                                            var any = false
                                                                            for (var k in held) any = true
                                                                            if (any) root.editMods = held
                                                                            root.capturing = false
                                                                            root.editError = ""
                                                                            root.focusReq++
                                                                        }
                                                                    }
                                                                }

                                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                    visible: root.editError !== ""
                                                                    Layout.fillWidth: true
                                                                    text: root.editError
                                                                    wrapMode: Text.WordWrap
                                                                    color: root.pal.bad
                                                                    font.family: root.pal.uiFont
                                                                    font.pixelSize: root.pal.tCap
                                                                }
                                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                    Layout.fillWidth: true
                                                                    visible: root.editError === ""
                                                                    text: "Will be: " + (root.editKey !== "" ? Binds.parts(Binds.build(root.editMods, root.editKey)).join(" + ") : "…") + (leaf.isCustom || root.editId === "custom:new" ? "" : "     (default: " + Binds.parts(leaf.modelData.def).join(" + ") + ")")
                                                                    color: root.pal.muted
                                                                    font.family: root.pal.uiFont
                                                                    font.pixelSize: root.pal.tCap
                                                                }

                                                                ActionRow {
                                                                    Layout.fillWidth: true
                                                                    gap: 6
                                                                    pal: root.pal
                                                                    controls: [
                                                                        Chip { pal: root.pal; implicitHeight: 30; label: "Save  (Enter)"; primary: true; onClicked: root.saveEdit() },
                                                                        Chip {
                                                                            property bool offered: !leaf.isCustom && root.editId !== "custom:new"
                                                                            pal: root.pal; implicitHeight: 30; label: "Default"
                                                                            onClicked: { root.rebind(root.editId, ""); root.cancelEdit() }
                                                                        },
                                                                        Chip {
                                                                            property bool offered: !leaf.isCustom && root.editId !== "custom:new"
                                                                            pal: root.pal; implicitHeight: 30; label: "Turn off"
                                                                            onClicked: { root.rebind(root.editId, "none"); root.cancelEdit() }
                                                                        },
                                                                        Chip {
                                                                            property bool offered: leaf.isCustom
                                                                            pal: root.pal; implicitHeight: 30; label: "Delete"
                                                                            onClicked: { var i = leaf.modelData.custom; root.cancelEdit(); root.customRemoved(i) }
                                                                        },
                                                                        Chip { pal: root.pal; implicitHeight: 30; label: "Cancel"; onClicked: root.cancelEdit() }
                                                                    ]
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // "+ add a shortcut" (only in "Your shortcuts")
                                            Item {
                                                id: addLeaf
                                                visible: grp.modelData.custom
                                                width: leaves.width
                                                height: grp.modelData.custom ? (addEditing ? 32 + addEditor.height + 8 : 32) : 0
                                                readonly property bool addEditing: root.editId === "custom:new"
                                                Rectangle { visible: !root.pagesMode; x: 34; y: 0; width: 1; height: 16; color: Qt.alpha(root.pal.accent, 0.28) }
                                                Rectangle { visible: !root.pagesMode; x: 34; y: 16; width: 16; height: 1; color: Qt.alpha(root.pal.accent, 0.28) }
                                                Rectangle { visible: !root.pagesMode; x: 50; y: 13; width: 6; height: 6; radius: 3; color: "transparent"; border.width: 1; border.color: root.pal.accent }
                                                Rectangle {
                                                    x: root.lx; y: 1; width: leaves.width - root.lx; height: 30; radius: 9
                                                    color: addMa.pressed ? root.pal.surfaceHi : (addMa.containsMouse || addLeaf.addEditing ? Qt.alpha(root.pal.surfaceHi, 0.8) : "transparent")
                                                    Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                        anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                                        text: "+  Add a shortcut"
                                                        color: root.pal.accent
                                                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                                                    }
                                                    MouseArea {
                                                        id: addMa
                                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: { if (addLeaf.addEditing) root.cancelEdit(); else root.startEdit({ id: "custom:new", label: "", keys: "", def: "", cmd: "", custom: -1 }) }
                                                    }
                                                }
                                                // the editor for a new shortcut reuses the same look as the leaf editor
                                                Loader {
                                                    id: addEditor
                                                    active: addLeaf.addEditing
                                                    visible: active
                                                    x: root.lx; y: 36
                                                    width: leaves.width - root.lx
                                                    sourceComponent: Rectangle {
                                                        width: addEditor.width
                                                        height: newCol.implicitHeight + 24
                                                        radius: 12
                                                        color: root.pal.box(Qt.alpha(root.pal.surface, 0.95))
                                                        border.width: root.pal.bw
                                                        border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
                                                        ColumnLayout {
                                                            id: newCol
                                                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                                            spacing: 8
                                                            Field {
                                                                id: newLabelF
                                                                pal: root.pal
                                                                Layout.fillWidth: true
                                                                placeholder: "Name (optional), e.g. Screen recorder"
                                                                Component.onCompleted: text = root.editLabel
                                                                onTextChanged: root.editLabel = text
                                                                onAccepted: root.saveEdit()
                                                                onEscaped: root.cancelEdit()
                                                            }
                                                            Field {
                                                                id: newCmdF
                                                                pal: root.pal
                                                                Layout.fillWidth: true
                                                                placeholder: "Command to run, e.g. firefox --private-window"
                                                                Component.onCompleted: text = root.editCmd
                                                                onTextChanged: root.editCmd = text
                                                                onAccepted: root.saveEdit()
                                                                onEscaped: root.cancelEdit()
                                                            }
                                                            // the boxes follow what picking an app fills in
                                                            Connections {
                                                                target: root
                                                                function onEditCmdChanged() { if (newCmdF.text !== root.editCmd) newCmdF.text = root.editCmd }
                                                                function onEditLabelChanged() { if (newLabelF.text !== root.editLabel) newLabelF.text = root.editLabel }
                                                            }
                                                            Chip {
                                                                Layout.alignment: Qt.AlignLeft
                                                                pal: root.pal
                                                                implicitHeight: 28
                                                                label: root.pickOpen ? "Hide the app list" : "Pick an app instead of typing"
                                                                on: root.pickOpen
                                                                onClicked: root.pickOpen = !root.pickOpen
                                                            }
                                                            AppPicker {
                                                                visible: root.pickOpen
                                                                Layout.fillWidth: true
                                                                pal: root.pal
                                                                placeholder: "Search apps"
                                                                onPicked: app => root.useApp(app)
                                                            }
                                                            Flow {
                                                                Layout.fillWidth: true
                                                                spacing: 6
                                                                Repeater {
                                                                    model: [ { m: "SUPER", t: "Super" }, { m: "CTRL", t: "Ctrl" }, { m: "ALT", t: "Alt" }, { m: "SHIFT", t: "Shift" } ]
                                                                    delegate: Chip {
                                                                        required property var modelData
                                                                        pal: root.pal; implicitHeight: 30
                                                                        label: modelData.t
                                                                        on: !!root.editMods[modelData.m]
                                                                        onClicked: root.toggleMod(modelData.m)
                                                                    }
                                                                }
                                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "+"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 15; height: 30; verticalAlignment: Text.AlignVCenter }
                                                                Rectangle {
                                                                    id: capBox2
                                                                    width: 170; height: 30; radius: 15
                                                                    color: root.capturing ? Qt.alpha(root.pal.accent, 0.2) : (capMa2.containsMouse ? root.pal.surfaceHi : Qt.alpha(root.pal.surfaceHi, 0.9))
                                                                    transform: PressShrink { pal: root.pal; area: capMa2 }
                                                                    border.width: root.pal.zen && !(root.capturing) ? 0 : 1
                                                                    border.color: root.capturing || capMa2.containsMouse ? root.pal.accent : root.pal.line
                                                                    Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                                                    focus: root.capturing
                                                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                        anchors.centerIn: parent
                                                                        text: root.capturing ? "press a key…" : (root.editKey !== "" ? Binds.parts(root.editKey).join("") : "click, then press a key")
                                                                        color: root.capturing || root.editKey === "" ? root.pal.muted : root.pal.text
                                                                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                                                                        font.weight: root.editKey !== "" && !root.capturing ? Font.Medium : Font.Normal
                                                                    }
                                                                    MouseArea { id: capMa2; anchors.fill: parent; anchors.margins: -1; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.capturing = true; root.editError = ""; capBox2.forceActiveFocus() } }
                                                                    Keys.onPressed: e => {
                                                                        if (!root.capturing) return
                                                                        if (e.key === Qt.Key_Escape) { root.capturing = false; e.accepted = true; return }
                                                                        if (Binds.isModifierKey(e.key)) { e.accepted = true; return }
                                                                        var name = Binds.qtKey(e.key, e.modifiers)
                                                                        e.accepted = true
                                                                        if (name === "") { root.editError = "That key can not be used"; return }
                                                                        root.editKey = name
                                                                        var held = Binds.qtMods(e.modifiers)
                                                                        var any = false
                                                                        for (var k in held) any = true
                                                                        if (any) root.editMods = held
                                                                        root.capturing = false
                                                                        root.editError = ""
                                                                        root.focusReq++
                                                                    }
                                                                }
                                                            }
                                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                                Layout.fillWidth: true
                                                                text: root.editError !== "" ? root.editError : "Will be: " + (root.editKey !== "" ? Binds.parts(Binds.build(root.editMods, root.editKey)).join(" + ") : "…")
                                                                wrapMode: Text.WordWrap
                                                                color: root.editError !== "" ? root.pal.bad : root.pal.muted
                                                                font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
                                                            }
                                                            ActionRow {
                                                                Layout.fillWidth: true
                                                                gap: 6
                                                                pal: root.pal
                                                                controls: [
                                                                    Chip { pal: root.pal; implicitHeight: 30; label: "Save  (Enter)"; primary: true; onClicked: root.saveEdit() },
                                                                    Chip { pal: root.pal; implicitHeight: 30; label: "Cancel"; onClicked: root.cancelEdit() }
                                                                ]
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
}
