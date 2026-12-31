import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "WidgetData.js" as WD

// Place your widgets right on the desktop (halcyon desktop-edit, or "Place them on the desktop" in the builders).
// The screen dims a little and every widget gets a handle: drag = move (it snaps to the middle and the edges), the dot in the corner
// or the mouse wheel = resize, a click picks it (Ctrl + click: add or take out one; Shift + click: everything between the last one and this one; or a box dragged on empty space; they move together),
// Delete takes the picked ones away (Ctrl + Z brings them back), "Style and look" opens it in the Widget builder, ✕ takes one away. "Add" puts a new one on.
// Esc or Done leaves. Everything is saved as you go.
// The switch in the toolbar picks WHICH screen you place them on: the desktop, or the lock screen (its own list of widgets, opt.lockDeskWidgets). On the
// lock screen the clock and the password box are drawn as outlines, so you leave room for them; every widget is offered (the private ones are marked).
// The gear in the toolbar opens the view options (one small menu, nothing else on screen): a grid (size 20 / 40 / 80 / 120 px, optionally snapping to it), the
// screen's centre lines (they light up when the picked widget is centred), rule-of-thirds lines, the safe area, and the measuring: the gap
// in px to the screen edge or the next widget on every side of the picked widget, plus its size and place. Your choices are remembered.
PanelWindow {
    id: win
    property var pal
    property var env
    property var opt: ({})
    property bool open: false
    property real topInset: 24
    property real roomLeft: 0                  // room a rail keeps on the other edges (the widgets sit beside it, as on the desktop)
    property real roomRight: 0
    property real roomBottom: 0
    property string target: "desktop"          // "desktop" or "lock": which list you are placing (shell.qml deskEditTarget)
    readonly property bool lockT: target === "lock"
    signal commit(var data)
    signal done()
    signal targetPicked(string t)
    signal optToggled(string key, var value)       // a helper switch (grid, centre ...) changed: shell.qml saves it
    signal openWidget(string uid)

    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "island-desktopedit"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property bool adding: false
    property bool viewOpen: false              // the gear menu (grid, snap, guides, how-to)
    property string sel: ""                    // the widget picked last (the Widget builder button opens it, the measuring is of it)
    property var sels: []                      // everything picked: Ctrl+click toggles one, Shift+click picks the range from the anchor, a box dragged on empty space picks the ones inside, Ctrl+A picks all
    property string anchor: ""                 // the widget the last plain / Ctrl click was on: Shift+click picks everything between it and the one clicked (like a file manager)
    function clearSel() { sels = []; sel = ""; anchor = "" }
    function setOnly(uid) { sels = uid === "" ? [] : [uid]; sel = uid; anchor = uid }
    function selectMany(ids, add) {
        var s = add ? sels.slice() : []
        for (var i = 0; i < ids.length; i++) if (s.indexOf(ids[i]) < 0) s.push(ids[i])
        sels = s; sel = s.length ? s[s.length - 1] : ""
        if (anchor === "" || s.indexOf(anchor) < 0) anchor = sel
    }
    function pickWidget(uid, mods) {
        if (mods === -1) { setOnly(uid); return }         // a plain click on one of several picked widgets (no drag): back to just that one
        var ctrl = (mods & Qt.ControlModifier) !== 0, shift = (mods & Qt.ShiftModifier) !== 0
        var s = sels.slice(), i = s.indexOf(uid)
        if (shift && anchor !== "" && anchor !== uid) {
            // Shift: the range from the anchor to this widget; with Ctrl as well it is added to what is already picked, else it replaces it. The anchor stays.
            var r = dw.uidsBetween(anchor, uid)
            if (!ctrl) s = []
            for (var j = 0; j < r.length; j++) if (s.indexOf(r[j]) < 0) s.push(r[j])
        } else if (ctrl) {
            if (i >= 0) s.splice(i, 1); else { s.push(uid); anchor = uid }      // Ctrl: toggle it in / out
        } else if (shift) {
            if (i < 0) s.push(uid)                                               // Shift with nothing picked before: just this one, and it becomes the anchor
            if (anchor === "") anchor = uid
        } else {
            if (i < 0) s = [uid]                                                 // plain, not picked yet: only it (a picked one keeps the group so the group can be dragged)
            if (i < 0 || sels.length <= 1) anchor = uid
        }
        sels = s
        sel = s.indexOf(uid) >= 0 ? uid : (s.length ? s[s.length - 1] : "")
        if (anchor !== "" && s.indexOf(anchor) < 0) anchor = sel
    }
    // Delete: takes every picked widget away in ONE save. Ctrl + Z (or the Undo button) puts them back as they were: the layout from before is kept
    // until something else is changed.
    property var undoSnap: null
    property int undoCount: 0
    function deleteSel() {
        if (sels.length === 0) return
        var d = layout, n = 0
        for (var i = 0; i < sels.length; i++) if (WD.find(d, sels[i])) { d = WD.remove(d, sels[i]); n++ }
        if (n === 0) return
        var before = layout
        commit(d)
        undoSnap = before; undoCount = n
        clearSel()
    }
    function undoDelete() {
        if (!undoSnap) return
        var back = undoSnap
        undoSnap = null; undoCount = 0
        commit(back)
    }
    readonly property var layout: WD.normalizeFor(opt ? opt[WD.keyOf(target)] : null, target)
    // the helpers (saved as opt.deskGrid ...); the defaults show the grid, the centre and the measuring
    function flag(k, d) { return opt && opt[k] !== undefined ? opt[k] === true : d }
    readonly property bool gridOn: flag("deskGrid", true)
    readonly property int gridPx: opt && opt.deskGridSize ? Number(opt.deskGridSize) : 40
    readonly property bool snapOn: flag("deskGridSnap", false)
    readonly property bool centreOn: flag("deskCenter", true)
    readonly property bool thirdsOn: flag("deskThirds", false)
    readonly property bool safeOn: flag("deskSafe", true)
    readonly property bool measureOn: flag("deskMeasure", true)
    // the how-to card: hidden unless you ask for it (the ? in the toolbar, or H); it sits in the bottom-right corner, out of the way
    property bool helpOpen: false

    Item {
        id: fade
        anchors.fill: parent
        opacity: win.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        focus: win.open
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { if (win.helpOpen) win.helpOpen = false; else if (win.viewOpen) win.viewOpen = false; else if (win.adding) win.adding = false; else win.done(); e.accepted = true }
            else if (e.key === Qt.Key_H || e.key === Qt.Key_F1 || e.key === Qt.Key_Question) { win.helpOpen = !win.helpOpen; e.accepted = true }
            else if (e.key === Qt.Key_A && (e.modifiers & Qt.ControlModifier)) {
                var all = []
                for (var a = 0; a < win.layout.items.length; a++) all.push(win.layout.items[a].uid)
                win.selectMany(all, false); e.accepted = true
            }
            else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && win.sels.length > 0) { win.deleteSel(); e.accepted = true }
            else if (e.key === Qt.Key_Z && (e.modifiers & Qt.ControlModifier) && win.undoSnap) { win.undoDelete(); e.accepted = true }
            else if (win.sel !== "" && e.key >= Qt.Key_Left && e.key <= Qt.Key_Down) {
                // arrow keys move the picked widget(s) 1 px (Shift: 10 px)
                var st = (e.modifiers & Qt.ShiftModifier) ? 10 : 1
                var ax = e.key === Qt.Key_Left ? -st : (e.key === Qt.Key_Right ? st : 0), ay = e.key === Qt.Key_Up ? -st : (e.key === Qt.Key_Down ? st : 0)
                if (win.sels.length > 1) dw.nudgeSel(ax, ay); else dw.nudge(win.sel, ax, ay)
                e.accepted = true
            }
        }

        // (on the lock screen the real desktop widgets are hidden and the dim is heavier: you are placing widgets on a different screen)
        Rectangle { anchors.fill: parent; color: Qt.alpha(win.pal.bg, win.lockT ? 0.9 : 0.38) }
        // empty space: a click lets go of the pick (Ctrl / Shift keep it); dragging draws a box and picks the widgets it touches (Ctrl / Shift: adds them)
        MouseArea {
            id: bgArea
            anchors.fill: parent
            property real sx: 0
            property real sy: 0
            property bool band: false
            onPressed: m => { sx = m.x; sy = m.y; band = false }
            onPositionChanged: m => { if (pressed && !band && Math.abs(m.x - sx) + Math.abs(m.y - sy) > 6) band = true }
            onReleased: m => {
                var add = (m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0
                win.adding = false; win.viewOpen = false
                if (!band) { if (!add) win.clearSel(); return }
                band = false
                var p = dw.mapFromItem(bgArea, Math.min(sx, m.x), Math.min(sy, m.y))
                win.selectMany(dw.uidsIn(p.x, p.y, Math.abs(m.x - sx), Math.abs(m.y - sy)), add)
            }
            onCanceled: band = false
            Rectangle {
                visible: bgArea.band
                x: Math.min(bgArea.sx, bgArea.mouseX); y: Math.min(bgArea.sy, bgArea.mouseY)
                width: Math.abs(bgArea.mouseX - bgArea.sx); height: Math.abs(bgArea.mouseY - bgArea.sy)
                color: Qt.alpha(win.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(win.pal.accent, 0.7)
            }
        }

        // the lock screen's own furniture (Lock.qml: the clock and date at 16 % of the height, your picture and the password box from 52 %)
        Item {
            visible: win.lockT
            anchors.fill: parent
            Rectangle {
                x: (parent.width - width) / 2; y: parent.height * 0.16
                width: 360; height: 170; radius: 16
                color: "transparent"; border.width: 1; border.color: win.pal.wash3
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "clock and date"; color: win.pal.textFaint; font.family: win.pal.uiFont; font.pixelSize: 12 }
            }
            Rectangle {
                x: (parent.width - width) / 2; y: parent.height * 0.52
                width: 340; height: 210; radius: 16
                color: "transparent"; border.width: 1; border.color: win.pal.wash3
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "your picture and the password box"; color: win.pal.textFaint; font.family: win.pal.uiFont; font.pixelSize: 12 }
            }
        }

        DeskWidgets {
            id: dw
            anchors.fill: parent
            pal: win.pal
            env: win.env
            opt: win.opt
            target: win.target
            editing: true
            selected: win.sel
            selectedUids: win.sels
            topInset: win.topInset
            anchors.leftMargin: win.lockT ? 0 : win.roomLeft; anchors.rightMargin: win.lockT ? 0 : win.roomRight; anchors.bottomMargin: win.lockT ? 0 : win.roomBottom
            showGrid: win.gridOn; gridSize: win.gridPx; snapGrid: win.snapOn
            showCenter: win.centreOn; showThirds: win.thirdsOn; showSafe: win.safeOn; showMeasure: win.measureOn
            onSelectedRequested: (uid, mods) => { win.pickWidget(uid, mods); win.adding = false }
            onCommit: d => { win.undoSnap = null; win.undoCount = 0; win.commit(d) }
            onOpenRequested: uid => win.openWidget(uid)
        }

        // the "add" shelf
        Glass {
            visible: win.adding
            pal: win.pal
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: bar.top; anchors.bottomMargin: 12
            width: Math.min(parent.width - 80, 760)
            height: Math.min(parent.height * 0.5, shelf.implicitHeight + 36)
            radius: win.pal.rXl
            opacityBody: win.pal.glassSolid - 0.02
            border.color: Qt.alpha(win.pal.accent, 0.35)
            MouseArea { anchors.fill: parent }
            Flickable {
                anchors.fill: parent; anchors.margins: 20
                contentWidth: width; contentHeight: shelf.implicitHeight
                clip: true
                RubberBand { pal: win.pal }
                Column {
                    id: shelf
                    width: parent.width
                    spacing: 12
                    Repeater {
                        model: WD.cats
                        delegate: Column {
                            id: shelfCat
                            required property var modelData
                            readonly property var kinds: WD.catalog.filter(function (t) { return t.cat === modelData[0] })
                            visible: kinds.length > 0
                            width: shelf.width
                            spacing: 6
                            NbCap { pal: win.pal; text: win.pal.cap(modelData[1]) }
                            Flow {
                                width: parent.width
                                spacing: 8
                                Repeater {
                                    model: shelfCat.kinds
                                    delegate: Chip {
                                        required property var modelData
                                        pal: win.pal; implicitHeight: 32
                                        glyph: String.fromCodePoint(modelData.icon); label: modelData.name + (win.lockT && WD.lockPrivateOf(modelData.id) !== "" ? "  · private" : "")
                                        onClicked: { var uid = WD.nextUid(win.layout.items); win.commit(WD.add(win.layout, modelData.id)); win.setOnly(uid); win.adding = false }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // what is picked, and what Delete just did: a small pill above the toolbar (only while there is something to say)
        Glass {
            id: pickPill
            pal: win.pal
            readonly property bool show: win.sels.length > 1 || (win.undoSnap !== null && win.sels.length === 0)
            visible: opacity > 0.01
            opacity: show ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: bar.top; anchors.bottomMargin: 10
            width: pp.implicitWidth + 28
            height: 40
            radius: 20
            shadowScale: 0.5
            opacityBody: win.pal.glassSolid - 0.02
            border.color: Qt.alpha(win.pal.accent, 0.25)
            MouseArea { anchors.fill: parent }
            RowLayout {
                id: pp
                anchors.centerIn: parent
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality
                    text: win.sels.length > 1 ? win.sels.length + " widgets picked" : "Deleted " + win.undoCount + (win.undoCount === 1 ? " widget" : " widgets")
                    color: win.pal.text; font.family: win.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                ActionChip { visible: win.sels.length > 1; pal: win.pal; implicitHeight: 26; label: "Delete"; onClicked: win.deleteSel() }
                ActionChip { visible: win.sels.length > 1; pal: win.pal; implicitHeight: 26; label: "Clear"; onClicked: win.clearSel() }
                ActionChip { visible: win.sels.length <= 1 && win.undoSnap !== null; pal: win.pal; implicitHeight: 26; label: "Undo"; primary: true; onClicked: win.undoDelete() }
            }
        }

        // the gear menu: grid, snap and the guides, in one small card that sits on the toolbar's right end (closed unless you open it)
        Glass {
            id: viewMenu
            pal: win.pal
            visible: opacity > 0.01
            opacity: win.viewOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            anchors.right: bar.right; anchors.bottom: bar.top; anchors.bottomMargin: 10
            width: 264
            height: vmCol.implicitHeight + 28
            radius: win.pal.rLg
            opacityBody: win.pal.glassSolid - 0.02
            border.color: Qt.alpha(win.pal.accent, 0.35)
            MouseArea { anchors.fill: parent }
            Column {
                id: vmCol
                x: 16; y: 14
                width: parent.width - 32
                spacing: 4
                VmRow { pal: win.pal; name: "Grid"; on: win.gridOn; onFlipped: win.optToggled("deskGrid", !win.gridOn) }
                Item {
                    visible: win.gridOn
                    width: parent.width; height: Math.max(36, gsz.implicitHeight)
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; y: 9; text: "Grid size"; color: win.pal.text; font.family: win.pal.uiFont; font.pixelSize: win.pal.tBody }
                    SDrop {
                        id: gsz
                        anchors.right: parent.right
                        width: 116
                        pal: win.pal
                        items: WD.gridSizes.map(function (g) { return { t: g[1], on: win.gridPx === g[0] } })
                        summary: win.gridPx + " px"
                        onPicked: i => win.optToggled("deskGridSize", WD.gridSizes[i][0])
                    }
                }
                VmRow { pal: win.pal; visible: win.gridOn; name: "Snap to grid"; on: win.snapOn; onFlipped: win.optToggled("deskGridSnap", !win.snapOn) }
                Rectangle { width: parent.width; height: 1; color: win.pal.lineSoft }
                VmRow { pal: win.pal; name: "Centre lines"; on: win.centreOn; onFlipped: win.optToggled("deskCenter", !win.centreOn) }
                VmRow { pal: win.pal; name: "Thirds"; on: win.thirdsOn; onFlipped: win.optToggled("deskThirds", !win.thirdsOn) }
                VmRow { pal: win.pal; name: "Safe area"; on: win.safeOn; onFlipped: win.optToggled("deskSafe", !win.safeOn) }
                VmRow { pal: win.pal; name: "Measure"; on: win.measureOn; onFlipped: win.optToggled("deskMeasure", !win.measureOn) }
                Rectangle { width: parent.width; height: 1; color: win.pal.lineSoft }
                Item {
                    width: parent.width; height: 34
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; text: "How it works"; color: hqa.containsMouse ? win.pal.accent : win.pal.muted; scale: hqa.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } } font.family: win.pal.uiFont; font.pixelSize: win.pal.tBody }
                    MouseArea { id: hqa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.viewOpen = false; win.helpOpen = true } }
                }
            }
        }

        // the how-to card: a small popup in the bottom-right corner, only while you want it (? in the toolbar, H, or its own ✕)
        Glass {
            id: helpCard
            pal: win.pal
            visible: opacity > 0.01
            opacity: win.helpOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            anchors.right: parent.right; anchors.rightMargin: 24
            anchors.bottom: parent.bottom; anchors.bottomMargin: 32
            width: 300
            height: helpCol.implicitHeight + 28
            radius: win.pal.rLg
            opacityBody: win.pal.glassSolid - 0.02
            border.color: Qt.alpha(win.pal.accent, 0.35)
            MouseArea { anchors.fill: parent }
            Column {
                id: helpCol
                x: 16; y: 14
                width: parent.width - 32
                spacing: 8
                Item {
                    width: parent.width; height: 20
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "How to place widgets"; color: win.pal.text; font.family: win.pal.uiFont; font.pixelSize: 13; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "✕"; color: hx.containsMouse ? win.pal.text : win.pal.muted; scale: hx.pressed ? 0.92 : 1; Behavior on scale { NumberAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } } font.family: win.pal.uiFont; font.pixelSize: 13
                        MouseArea { id: hx; anchors.fill: parent; anchors.margins: -9; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.helpOpen = false }
                    }
                }
                Repeater {
                    model: [
                        "Drag a widget to move it. It snaps to the others, the middle and the edges (hold Alt to move freely).",
                        "Ctrl+click adds or takes out one widget. Shift+click picks everything between the last one you clicked and this one. Or drag a box on empty space; Ctrl+A picks all. They move together (drag one, or use the arrow keys).",
                        "Delete (or Backspace) takes the picked widgets away. Ctrl+Z brings them back.",
                        "Arrow keys nudge it 1 px (Shift: 10 px).",
                        "The corner dot or the mouse wheel changes its size.",
                        "Linked widgets move and resize together: drag any of them. Set links in the Widget builder > Link.",
                        "Switch off hides a widget without deleting it.",
                        "H or ? shows / hides this card, Esc leaves."
                    ].concat(win.lockT ? ["Lock screen: the outlines are the clock and the password box, keep widgets off them. Widgets there only show things, nothing on them can be clicked while it is locked (the music buttons stay)."] : [])
                    delegate: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        required property string modelData
                        width: helpCol.width
                        text: "·  " + modelData
                        wrapMode: Text.WordWrap
                        color: win.pal.muted; font.family: win.pal.uiFont; font.pixelSize: 12
                    }
                }
            }
        }

        // the toolbar: everything in one bar. Desktop / Lock screen, Add, Builder, the gear (view options), Done.
        Glass {
            id: bar
            pal: win.pal
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 32
            width: tb.implicitWidth + 32
            height: 56
            radius: 28
            opacityBody: win.pal.glassSolid - 0.02
            border.color: Qt.alpha(win.pal.accent, 0.35)
            MouseArea { anchors.fill: parent }
            RowLayout {
                id: tb
                anchors.centerIn: parent
                spacing: 10
                SegSwitch {
                    Layout.alignment: Qt.AlignVCenter
                    pal: win.pal
                    options: [{ k: "desktop", t: "Desktop" }, { k: "lock", t: "Lock screen" }]
                    current: win.target
                    onPicked: k => { win.clearSel(); win.undoSnap = null; win.undoCount = 0; win.adding = false; win.viewOpen = false; win.targetPicked(k) }
                }
                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 22; color: win.pal.lineSoft }
                ActionChip { pal: win.pal; label: "Add"; primary: !win.adding; onClicked: { win.adding = !win.adding; win.viewOpen = false } }
                ActionChip { pal: win.pal; label: "Builder"; onClicked: win.openWidget(win.sel) }
                CalmIconBtn { Layout.alignment: Qt.AlignVCenter; pal: win.pal; size: 36; glyph: 0xF0493; tip: "View options"; active: win.viewOpen; onClicked: { win.viewOpen = !win.viewOpen; win.adding = false } }
                ActionChip { pal: win.pal; label: "Done"; primary: true; onClicked: win.done() }
            }
        }
    }
}
