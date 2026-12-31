import QtQuick
import QtQuick.Effects
import "WidgetData.js" as WD

// The lock screen's widgets, edited in place: the Widgets section of the Lock & login builder (LoginBuilderWindow.qml) lays this over its picture (bare = widgets only). The widgets are the real ones (DeskWidgets, laid out at
// screen size and scaled down), so what you drag here is what Lock.qml draws.
//   drag = move (snaps; Alt = free), corner dot or wheel = resize, Ctrl / Shift click = pick several, right click = menu
//   Del = remove, Ctrl+D = duplicate, Ctrl+Z = undo, Ctrl+A = all, arrows = nudge (Shift = further)
//   add() / dropAt() are used by the tray of widgets under the picture
Item {
    id: lp
    property var pal
    property var env: null
    property var opt: ({})
    property real screenW: 1920
    property real screenH: 1080
    property string wallpaperSource: ""
    property real blurAmt: 0
    property real tint: 0.55
    // the Lock & login builder draws the lock screen itself and lays this over it: bare = no background, no stand-in clock and password box;
    // active = the widgets can be picked and moved (off: they are only drawn)
    property bool bare: false
    property bool active: true

    onActiveChanged: { if (!active) { sel = []; menuOpen = false } }

    signal changed(string key, var value)
    signal openWidget(string uid)
    signal focusWanted()

    readonly property real k: width / Math.max(1, screenW)
    readonly property bool ownOn: WD.isOn(opt, "lock")
    readonly property var layout: WD.normalizeFor(opt ? opt.lockDeskWidgets : null, "lock")
    property var sel: []                 // picked widget ids; the last one is the main one
    property var history: []
    Pending { id: pend }
    property bool menuOpen: false
    property string menuUid: ""          // "" = the menu of the background
    property string page: ""
    property real menuX: 0
    property real menuY: 0
    property real dropPx: 0.5            // where a widget added from the background menu goes
    property real dropPy: 0.5

    function flag(key, d) { return opt && opt[key] !== undefined ? opt[key] === true : d }
    function commit(d) {
        pend.flush()                 // another change: the delete's Undo bar goes (Ctrl+Z still works)
        history = history.concat([JSON.stringify(layout)]).slice(-30)
        changed("lockDeskWidgets", d)
    }
    function undo() {
        pend.flush()
        if (!history.length) return
        var h = history.slice(), last = h.pop()
        history = h; sel = []; menuOpen = false
        changed("lockDeskWidgets", JSON.parse(last))
    }
    function pick(uid, mods) {
        focusWanted(); menuOpen = false
        if (mods > 0 && (mods & (Qt.ControlModifier | Qt.ShiftModifier))) {
            var s = sel.slice(), i = s.indexOf(uid)
            if (i >= 0) s.splice(i, 1); else s.push(uid)
            sel = s
        } else if (mods === -1 || sel.indexOf(uid) < 0) sel = [uid]
    }
    // px / py are 0 .. 1 of the free room (WidgetData.js)
    function add(type, px, py) {
        var d = WD.add(layout, type), it = d.items[d.items.length - 1]
        if (px !== undefined) { it.px = WD.clamp(px, 0, 1); it.py = WD.clamp(py, 0, 1) }
        commit(d)
        if (!ownOn) changed("lockDeskWidgetsOn", true)
        sel = [it.uid]; menuOpen = false; focusWanted()
    }
    // x, y in this item's coordinates; false = dropped outside the picture
    function dropAt(type, x, y) {
        if (x < 0 || y < 0 || x > width || y > height) return false
        var t = WD.typeOf(type), w = t.size[0], h = t.size[1]
        add(type, WD.fracX(x / k - w / 2, screenW, w, 24), WD.fracY(y / k - h / 2, screenH, h, 24, 24))
        return true
    }
    function removeSel() {
        if (!sel.length) return
        var d = layout
        for (var i = 0; i < sel.length; i++) d = WD.remove(d, sel[i])
        sel = []; menuOpen = false
        commit(d)
        pend.ask("del", "Removed", function () {}, function () { lp.undo() })
    }
    function duplicateSel() {
        if (!sel.length) return
        var d = layout, made = []
        for (var i = 0; i < sel.length; i++) { d = WD.duplicate(d, sel[i]); made.push(d.items[d.items.length - 1].uid) }
        sel = made; menuOpen = false
        commit(d)
    }
    // true = the key was used here
    function key(e) {
        var ctrl = e.modifiers & Qt.ControlModifier
        if (e.key === Qt.Key_Escape) {
            if (menuOpen) { menuOpen = false; return true }
            if (sel.length) { sel = []; return true }
            return false
        }
        if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) { removeSel(); return true }
        if (ctrl && e.key === Qt.Key_Z) { undo(); return true }
        if (ctrl && e.key === Qt.Key_D) { duplicateSel(); return true }
        if (ctrl && e.key === Qt.Key_A) { sel = layout.items.map(function (i) { return i.uid }); return true }
        var step = (e.modifiers & Qt.ShiftModifier) ? 20 : 2
        var dx = e.key === Qt.Key_Left ? -step : e.key === Qt.Key_Right ? step : 0
        var dy = e.key === Qt.Key_Up ? -step : e.key === Qt.Key_Down ? step : 0
        if ((dx || dy) && sel.length) { widgets.nudgeSel(dx, dy); return true }
        return false
    }
    function showMenu(uid, x, y) {
        focusWanted()
        if (uid !== "" && sel.indexOf(uid) < 0) sel = [uid]
        menuUid = uid; page = ""; menuX = x; menuY = y; menuOpen = true
    }

    // ---- the rows of the menu: { t, on (tick), sub (opens that page), act, keep (stays open), bad }
    function rows() {
        var r = [], i, it = menuUid !== "" ? WD.find(layout, menuUid) : null
        if (menuUid === "") {
            if (page === "add") return WD.catalog.map(function (c) {
                return { t: c.name + (WD.lockPrivateOf(c.id) !== "" ? "  (private)" : ""), act: function () { lp.add(c.id, lp.dropPx, lp.dropPy) } }
            })
            var tog = function (t, key, d) { return { t: t, on: lp.flag(key, d), keep: true, act: function () { lp.changed(key, !lp.flag(key, d)) } } }
            r.push({ t: "Add widget", sub: "add" })
            r.push({ t: "Blurred wallpaper", on: !!opt && opt.lockBg === "wallpaper", keep: true,
                     act: function () { lp.changed("lockBg", lp.opt && lp.opt.lockBg === "wallpaper" ? "solid" : "wallpaper") } })
            r.push(tog("Show my widgets", "lockDeskWidgetsOn", true))
            r.push(tog("Battery, Wi-Fi, media row", "lockWidgets", false))
            r.push(tog("Constellations", "starsLock", true))
            r.push(tog("Switch user button", "lockSwitch", false))
            if (history.length) r.push({ t: "Undo   Ctrl+Z", act: function () { lp.undo() } })
            return r
        }
        if (!it) return r
        if (sel.length > 1) return [{ t: "Duplicate " + sel.length, act: function () { lp.duplicateSel() } },
                                    { t: "Delete " + sel.length + "   Del", bad: true, act: function () { lp.removeSel() } }]
        var type = WD.typeOf(it.type), u = it.uid
        if (page === "style") return type.styles.map(function (s) {
            return { t: s[1], on: WD.styleOf(it) === s[0], keep: true, act: function () { lp.commit(WD.setStyle(lp.layout, u, s[0])) } }
        })
        if (page === "look") return WD.families.map(function (f) {
            return { t: f.name, on: it.look.family === f.id, keep: true, act: function () { lp.commit(WD.applyFamily(lp.layout, u, f.id)) } }
        })
        if (page === "place") return WD.spots.map(function (s) {
            return { t: s[1], keep: true, act: function () { lp.commit(WD.placeAt(lp.layout, u, s[0])) } }
        })
        if (page === "opts") {
            type.opts.forEach(function (o) {
                var v = WD.optOf(it, o.k)
                var set = function (val) { return function () { lp.commit(WD.setOpt(lp.layout, u, o.k, val)) } }
                if (o.kind === "toggle") r.push({ t: o.label, on: v === true, keep: true, act: set(v !== true) })
                else if (o.kind === "chips") o.options.forEach(function (c) { r.push({ t: o.label + ": " + c[1], on: v === c[0], keep: true, act: set(c[0]) }) })
                else if (o.kind === "multi") o.options.forEach(function (c) {
                    var has = v.indexOf(c[0]) >= 0
                    r.push({ t: c[1], on: has, keep: true, act: set(has ? v.filter(function (x) { return x !== c[0] }) : v.concat([c[0]])) })
                })
                else if (o.kind === "slider") {
                    var s = Math.max(1, Math.round((o.max - o.min) / 20))
                    r.push({ t: o.label + "  +   (" + v + o.unit + ")", keep: true, act: set(Math.min(o.max, v + s)) })
                    r.push({ t: o.label + "  \u2212", keep: true, act: set(Math.max(o.min, v - s)) })
                }
            })
            return r        // text options are typed in the Widget builder ("More options")
        }
        r.push({ t: "Style", sub: "style" })
        r.push({ t: "Look", sub: "look" })
        if (type.opts.length) r.push({ t: "Options", sub: "opts" })
        r.push({ t: "Place at", sub: "place" })
        r.push({ t: "Bigger   (wheel)", keep: true, act: function () { lp.resize(u, 0.1) } })
        r.push({ t: "Smaller", keep: true, act: function () { lp.resize(u, -0.1) } })
        r.push({ t: "Duplicate   Ctrl+D", act: function () { lp.duplicateSel() } })
        r.push({ t: "Bring to front", act: function () { lp.commit(WD.bringFront(lp.layout, u)) } })
        r.push({ t: WD.isOff(it) ? "Show it" : "Hide it", act: function () { lp.commit(WD.setOff(lp.layout, u, !WD.isOff(it))) } })
        r.push({ t: "More options\u2026", act: function () { lp.openWidget(u) } })
        r.push({ t: "Delete   Del", bad: true, act: function () { lp.removeSel() } })
        return r
    }
    function resize(uid, by) {
        var r = WD.linkRoot(layout, uid), it = WD.find(layout, r)
        if (it) commit(WD.setScale(layout, r, it.scale + by))
    }

    // ---- the picture
    Rectangle {
        anchors.fill: parent
        radius: lp.bare ? 0 : 10
        clip: true
        color: lp.bare ? "transparent" : lp.pal.bg
        Image {
            anchors.fill: parent
            anchors.margins: -Math.round(lp.blurAmt * 56 * lp.k)
            visible: !lp.bare && source.toString() !== ""
            source: lp.wallpaperSource
            sourceSize: Qt.size(640, 400)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            layer.enabled: lp.blurAmt > 0.001
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 64; blur: lp.blurAmt; autoPaddingEnabled: false }
        }
        Rectangle { anchors.fill: parent; visible: !lp.bare && lp.wallpaperSource !== ""; color: lp.pal.bg; opacity: lp.tint }

        MouseArea {
            anchors.fill: parent
            enabled: lp.active
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: m => {
                lp.focusWanted()
                lp.menuOpen = false; lp.sel = []
                if (m.button === Qt.RightButton) {
                    lp.dropPx = m.x / width; lp.dropPy = m.y / height
                    lp.showMenu("", m.x, m.y)
                }
            }
        }

        Item {
            width: lp.screenW; height: lp.screenH
            scale: lp.k
            transformOrigin: Item.TopLeft
            opacity: lp.ownOn ? 1 : 0.3
            DeskWidgets {
                id: widgets
                anchors.fill: parent
                pal: lp.pal
                env: lp.env
                opt: lp.opt
                target: "lock"
                inert: true
                editing: lp.active
                viewScale: lp.k
                menus: true
                lockLum: lp.env && lp.env.lockBackLum !== undefined ? lp.env.lockBackLum : -1
                selected: lp.sel.length ? lp.sel[lp.sel.length - 1] : ""
                selectedUids: lp.sel
                onSelectedRequested: (uid, mods) => lp.pick(uid, mods)
                onCommit: d => lp.commit(d)
                onOpenRequested: uid => lp.openWidget(uid)
                onMenuRequested: (uid, x, y) => lp.showMenu(uid, x * lp.k, y * lp.k)
            }
        }

        // where Lock.qml puts the clock and the password box (they always sit above your widgets)
        Text { font.features: ({ "zero": 1 });
            visible: !lp.bare
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.16 + 40 * lp.k
            text: Qt.formatTime(new Date(), "hh:mm")
            color: lp.pal.textSoft; font.family: lp.pal.uiFont; font.pixelSize: Math.max(10, 64 * lp.k); font.weight: font.pixelSize < 20 ? Font.Normal : Font.Light
        }
        Rectangle {
            visible: !lp.bare
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.52
            width: 340 * lp.k; height: 52 * lp.k; radius: height / 2
            color: "transparent"; border.width: 1; border.color: lp.pal.textFaint
            Text { anchors.centerIn: parent; text: "password"; color: lp.pal.textDim; font.family: lp.pal.uiFont; font.pixelSize: Math.max(8, 13 * lp.k) }
        }
    }

    // ---- the right-click menu
    Rectangle {
        id: menu
        visible: lp.menuOpen
        readonly property var list: lp.menuOpen ? lp.rows() : []
        width: 230
        height: Math.min(lp.height, col.height + 12)
        x: Math.max(0, Math.min(lp.menuX, lp.width - width))
        y: Math.max(0, Math.min(lp.menuY, lp.height - height))
        radius: 12
        color: Qt.alpha(lp.pal.bg, 0.97)
        border.width: 1; border.color: Qt.alpha(lp.pal.accent, 0.4)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
        Flickable {
            id: fl
            anchors.fill: parent; anchors.margins: 6
            contentHeight: col.height; clip: true
            RubberBand { pal: lp.pal }
            Column {
                id: col
                width: fl.width
                Repeater {
                    model: (lp.page !== "" ? 1 : 0) + menu.list.length
                    delegate: Rectangle {
                        id: row
                        required property int index
                        readonly property bool back: lp.page !== "" && index === 0
                        readonly property var d: back ? ({ t: "\u2039 Back" }) : (menu.list[index - (lp.page !== "" ? 1 : 0)] || ({ t: "" }))
                        width: col.width; height: 28; radius: menu.radius - fl.anchors.margins
                        color: ma.pressed ? lp.pal.wash3 : (ma.containsMouse ? lp.pal.fillHover : "transparent")
                        Behavior on color { ColorAnimation { duration: lp.pal.dFast } }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 10; width: parent.width - 30; elide: Text.ElideRight
                            text: row.d.t
                            color: row.d.bad ? lp.pal.bad : lp.pal.text; font.family: lp.pal.uiFont; font.pixelSize: 12
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right; anchors.rightMargin: 10
                            text: row.d.sub ? "\u203a" : (row.d.on ? "\u2713" : "")
                            color: lp.pal.accent; font.family: lp.pal.uiFont; font.pixelSize: 13
                        }
                        MouseArea {
                            id: ma
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var d = row.d
                                if (row.back) { lp.page = ""; fl.contentY = 0 }
                                else if (d.sub) { lp.page = d.sub; fl.contentY = 0 }
                                else { if (!d.keep) lp.menuOpen = false; d.act() }
                            }
                        }
                    }
                }
            }
        }
    }
    UndoBar { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 } width: Math.min(280, parent.width - 24); z: 100; pal: lp.pal; pending: pend }
}
