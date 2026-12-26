import QtQuick
import "WidgetData.js" as WD

// All the desktop widgets, drawn over the wallpaper (Wallpaper.qml) and, with `editing`, over the screen while you place them
// (DesktopEditor.qml). The layout is opt.deskWidgets; this only draws it and reports what you changed (commit).
//   layout    the clean layout          uids   the widget ids in drawing order (the Repeater only rebuilds when this list changes,
//                                                so a slider in the Widget builder never restarts the widgets)
Item {
    id: root
    property var pal
    property var env
    property var opt: ({})
    property bool editing: false
    property string target: "desktop"      // "desktop" or "lock": which list is drawn (opt.deskWidgets / opt.lockDeskWidgets; on the lock screen every widget is inert)
    property bool inert: false              // the lock screen: nothing can be clicked (WidgetHost's click shield)
    property real lockLum: -1               // the lock screen's background brightness, for the readability colours (WidgetHost.lockLum)
    property string selected: ""
    property var selectedUids: []           // everything that is picked (Ctrl / Shift pick several); `selected` is the last one picked
    property bool shown: true
    property real topInset: 24
    property real bottomInset: 24
    property real margin: 24
    property real viewScale: 1              // see WidgetHost.viewScale / menus (LockPreview.qml)
    property bool menus: false

    // the editor's helpers (DesktopEditor.qml sets these; the live desktop never draws them)
    property bool showGrid: false
    property int gridSize: 40
    property bool snapGrid: false
    property bool showCenter: false
    property bool showThirds: false
    property bool showSafe: false
    property bool showMeasure: false

    signal commit(var data)               // the layout changed (moved, resized, removed)
    signal selectedRequested(string uid, int mods)
    signal openRequested(string uid)
    signal menuRequested(string uid, real x, real y)

    // opt is replaced by every setting that changes anywhere; the layout is only rebuilt (and every widget re-bound) when the saved
    // widgets themselves changed
    property var layout: ({ items: [] })
    property string layoutKey: "\u0000"
    function refreshLayout() {
        var raw = opt ? opt[WD.keyOf(target)] : null
        var key = raw ? JSON.stringify(raw) : ""
        if (key === layoutKey) return
        layoutKey = key
        layout = WD.normalizeFor(raw, target)
    }
    onOptChanged: refreshLayout()
    onTargetChanged: { layoutKey = "\u0000"; refreshLayout() }
    readonly property bool anyLinks: { for (var i = 0; i < layout.items.length; i++) if (layout.items[i].link) return true; return false }
    property var uids: []
    function syncUids() {
        var u = []
        for (var i = 0; i < layout.items.length; i++) u.push(layout.items[i].uid)
        if (u.join("|") !== uids.join("|")) uids = u
    }
    onLayoutChanged: { syncUids(); Qt.callLater(applyGroupW) }
    Component.onCompleted: { refreshLayout(); syncUids() }

    property real guideX: -1
    property real guideY: -1

    // links (WidgetData.js: item.link): `tick` is bumped whenever a widget's own width or visibility changes, so the shared width and
    // the "who do I follow" bindings below are worked out again (the Repeater's items are not something a binding can watch)
    property int tick: 0
    function hostOf(uid) {
        for (var i = 0; i < rep.count; i++) { var h = rep.itemAt(i); if (h && h.uid === uid) return h }
        return null
    }
    // the widget this one sits next to: its leader, or (when several widgets follow the same leader on the same side) the one
    // before it in that line, so they line up one after the other instead of lying on top of each other
    function linkHostOf(uid, t) {
        if (!anyLinks) return null
        var l = WD.leaderOf(layout, uid)
        if (l === "") return null
        var me = WD.find(layout, uid)
        var sib = WD.siblings(layout, l, WD.sideOf(me ? me.linkSide : ""))
        for (var j = sib.indexOf(uid) - 1; j >= 0; j--) {
            var h = hostOf(sib[j])
            if (h && !h.bodyHidden) return h
        }
        return hostOf(l)
    }
    // the first widget of the chain this one belongs to (the widget itself when nothing is linked): that is the one a drag really moves
    function chainRootOf(uid, t) {
        if (!anyLinks) return hostOf(uid)
        return hostOf(WD.linkRoot(layout, uid))
    }
    // how far the widgets linked to `uid` reach beyond it to the LEFT ("l") or RIGHT ("r"), gap included, followers of followers too. The first
    // widget of a chain is kept that far from the screen edge, so a linked widget that gets wider (uptime "9h" -> "2h 59m", linked on the
    // left) pushes the chain to the right instead of growing off the screen.
    function chainExt(uid, side, t, depth) {
        if (!anyLinks || (depth || 0) > 8) return 0
        var m = 0, sum = 0
        for (var i = 0; i < layout.items.length; i++) {
            var f = layout.items[i]
            if (f.link !== uid) continue
            var h = hostOf(f.uid)
            if (!h || h.bodyHidden) continue
            var sd = WD.sideOf(f.linkSide), gap = f.linkGap !== undefined ? Number(f.linkGap) : 14
            var inner = chainExt(f.uid, side, t, (depth || 0) + 1)
            // several followers on the same side stand in a row, so their widths add up
            if (sd === "left") { if (side === "l") sum += h.vw + gap + inner }
            else if (sd === "right") { if (side === "r") sum += h.vw + gap + inner }
            else m = Math.max(m, inner)               // stacked above / below: same left edge, same width
        }
        return Math.max(m, sum)
    }
    // the outer width every widget stacked with this one (above / below links) shares: the widest of them (0 = nothing is forced; side-by-side links never force a width)
    // A member that is only hidden for now (a visualizer while nothing plays, "hide when idle") still counts: the others keep their width and
    // their place instead of shrinking to their own text and jumping to the left edge every time the music stops. Only a widget you switched OFF drops out.
    // a linked chain is as wide as its widest member. Set from here after a change (not a binding: a member's natural width can
    // depend on its own width when its text wraps, and the binding fed on itself, "Binding loop detected for property forceW")
    onTickChanged: Qt.callLater(applyGroupW)
    onAnyLinksChanged: Qt.callLater(applyGroupW)
    function applyGroupW() {
        for (var i = 0; i < rep.count; i++) {
            var h = rep.itemAt(i)
            if (!h) continue
            var w = groupW(h.uid, tick)
            if (Math.abs(w - h.forceW) > 0.5) h.forceW = w
        }
    }
    function groupW(uid, t) {
        if (!anyLinks) return 0
        var g = WD.widthGroup(layout, uid)
        if (g.length < 2) return 0
        var m = 0
        for (var i = 0; i < g.length; i++) {
            var h = hostOf(g[i])
            if (h && (g[i] === uid || !h.off)) m = Math.max(m, h.natW)
        }
        return m
    }

    // linked groups share their colours (WidgetHost.leadLook / groupHosts): the first widget's look, and every member's host
    function leadLookOf(uid) {
        if (!anyLinks) return null
        var r = WD.linkRoot(layout, uid)
        if (r === uid) return null
        var it = WD.find(layout, r)
        return it ? (it.look || {}) : null
    }
    function groupHostsOf(uid, t) {
        if (!anyLinks) return []
        var g = WD.linkGroup(layout, uid), out = []
        for (var i = 0; i < g.length; i++) { var h = hostOf(g[i]); if (h && !h.bodyHidden) out.push(h) }
        return out
    }

    // where the other widgets are (for snapping), and moving one by a few pixels (arrow keys); the widgets linked to the moving one
    // are not "others": they travel with it
    function rectsExcept(uid) {
        var out = [], mine = WD.linkGroup(layout, uid)
        if (selectedUids.indexOf(uid) >= 0)        // a picked group moves together: its other members are not snap targets
            for (var s = 0; s < selectedUids.length; s++) mine = mine.concat(WD.linkGroup(layout, selectedUids[s]))
        for (var i = 0; i < rep.count; i++) {
            var h = rep.itemAt(i)
            if (h && mine.indexOf(h.uid) < 0 && h.visible) out.push({ x: h.x, y: h.y, w: h.vw, h: h.vh })
        }
        return out
    }
    // the host of the picked widget (the guides measure it); refreshed when the pick or the set of widgets changes
    property var selHost: null
    function pickHost() {
        var f = null
        if (editing && selected !== "") for (var i = 0; i < rep.count; i++) { var h = rep.itemAt(i); if (h && h.uid === selected) { f = h; break } }
        if (f !== selHost) selHost = f
    }
    onSelectedChanged: pickHost()
    onEditingChanged: pickHost()
    function nudge(uid, dx, dy) {
        var h = hostOf(WD.linkRoot(layout, uid))      // a linked widget is moved through its leader
        if (h) h.nudge(dx, dy)
    }
    // the widgets that move when one of a picked group is dragged: the first widget of every picked chain, each once
    function moversOf() {
        var out = []
        for (var i = 0; i < selectedUids.length; i++) {
            var h = hostOf(WD.linkRoot(layout, selectedUids[i]))
            if (h && out.indexOf(h) < 0) out.push(h)
        }
        return out
    }
    // several positions in ONE save (one after the other would each start from the old layout and undo the one before)
    function applyDrops(list) {
        var d = layout
        for (var i = 0; i < list.length; i++) d = WD.setPos(d, list[i].uid, list[i].px, list[i].py)
        return d
    }
    function nudgeSel(dx, dy) {
        var hs = moversOf(), list = []
        for (var i = 0; i < hs.length; i++) list.push(hs[i].nudgeCalc(dx, dy))
        if (list.length) commit(applyDrops(list))
    }
    // the widgets whose box touches this rectangle (in this item's coordinates): the box dragged on empty space
    function uidsIn(rx, ry, rw, rh) {
        var out = []
        for (var i = 0; i < rep.count; i++) {
            var h = rep.itemAt(i)
            if (h && h.visible && h.x < rx + rw && h.x + h.vw > rx && h.y < ry + rh && h.y + h.vh > ry) out.push(h.uid)
        }
        return out
    }

    // Shift+click, like a file manager: every widget between the one clicked before (the anchor) and this one. Widgets sit freely on the
    // screen, not in a list, so "between" is the area the two of them span together: whatever touches that rectangle is picked.
    function uidsBetween(a, b) {
        var ha = hostOf(a), hb = hostOf(b)
        if (!ha || !hb) return b ? [b] : []
        var x0 = Math.min(ha.x, hb.x), y0 = Math.min(ha.y, hb.y)
        var x1 = Math.max(ha.x + ha.vw, hb.x + hb.vw), y1 = Math.max(ha.y + ha.vh, hb.y + hb.vh)
        var out = uidsIn(x0, y0, x1 - x0, y1 - y0)
        if (out.indexOf(a) < 0) out.push(a)
        if (out.indexOf(b) < 0) out.push(b)
        return out
    }

    Repeater {
        id: rep
        model: root.uids
        onItemAdded: { Qt.callLater(root.pickHost); root.tick++ }
        onItemRemoved: { Qt.callLater(root.pickHost); root.tick++ }
        delegate: WidgetHost {
            id: dw
            required property string modelData
            pal: root.pal
            env: root.env
            item: WD.find(root.layout, modelData)
            editing: root.editing
            selected: root.editing && root.selected === modelData && root.selectedUids.length <= 1
            grouped: root.editing && root.selectedUids.length > 1 && root.selectedUids.indexOf(modelData) >= 0
            inSel: root.selectedUids.indexOf(modelData) >= 0
            movers: root.moversOf
            viewScale: root.viewScale
            menus: root.menus
            onMenuRequested: (uid, x, y) => root.menuRequested(uid, x, y)
            shown: root.shown
            inert: root.inert
            lockLum: root.lockLum
            screenW: root.width
            screenH: root.height
            margin: root.margin
            topInset: root.topInset
            bottomInset: root.bottomInset
            collect: root.rectsExcept
            linkHost: root.linkHostOf(modelData, root.tick)
            extL: root.chainExt(modelData, "l", root.tick)
            extR: root.chainExt(modelData, "r", root.tick)
            chainRoot: root.chainRootOf(modelData, root.tick)
            leadLook: root.leadLookOf(modelData)
            groupHosts: root.groupHostsOf(modelData, root.tick)
            onNatWChanged: if (root.anyLinks) root.tick++
            onBodyHiddenChanged: if (root.anyLinks) root.tick++
            gridSnap: root.editing && root.snapGrid ? root.gridSize : 0
            z: (selected || grouped) ? 1000 : 1
            onPicked: (uid, mods) => root.selectedRequested(uid, mods)
            onDroppedMany: list => root.commit(root.applyDrops(list))
            onDragMoved: (gx, gy) => { root.guideX = gx; root.guideY = gy }
            onDropped: (uid, px, py) => root.commit(WD.setPos(root.layout, uid, px, py))
            // resizing keeps the top-left corner where it is (the position is stored relative to the room left, which changes with the size)
            // (a linked widget resizes through the first widget of its chain: they all share one size)
            onRescaled: (uid, s) => {
                var ru = WD.linkRoot(root.layout, uid), rh = root.hostOf(ru) || dw
                // the position belongs to the whole chain (WidgetHost.chainW): keep its left edge where it is
                var f = s / Math.max(0.01, rh.k)
                root.commit(WD.setScalePos(root.layout, ru, s,
                    WD.fracX(rh.x - rh.extL, root.width, rh.chainW * f, root.margin),
                    WD.fracY(rh.y, root.height, rh.height * f, root.topInset, root.bottomInset)))
            }
            onRemoveRequested: uid => root.commit(WD.remove(root.layout, uid))
            onToggleOffRequested: uid => root.commit(WD.setOff(root.layout, uid, !WD.isOff(WD.find(root.layout, uid))))
            onOpenRequested: uid => root.openRequested(uid)
            onStyleRequested: (uid, st) => root.commit(WD.setStyle(root.layout, uid, st))
        }
    }

    // grid, centre, thirds and the gaps / size of the picked widget (editing only)
    DeskGuides {                          // below the widgets: grid, centre, thirds, safe area
        anchors.fill: parent
        visible: root.editing
        z: 0
        pal: root.pal
        showGrid: root.showGrid; gridSize: root.gridSize
        showCenter: root.showCenter; showThirds: root.showThirds; showSafe: root.showSafe; showMeasure: false
        margin: root.margin; topInset: root.topInset; bottomInset: root.bottomInset
    }
    DeskGuides {                          // above them: the gaps and size of the picked widget
        anchors.fill: parent
        visible: root.editing && root.showMeasure
        z: 1500
        measureOnly: true
        pal: root.pal
        showGrid: root.showGrid; gridSize: root.gridSize
        showCenter: root.showCenter; showThirds: root.showThirds; showSafe: root.showSafe; showMeasure: root.showMeasure
        margin: root.margin; topInset: root.topInset; bottomInset: root.bottomInset
        target: root.selHost
        collect: root.rectsExcept
    }

    // snap guides while dragging
    Rectangle { visible: root.editing && root.guideX >= 0; x: root.guideX - 0.5; y: 0; width: 1; height: root.height; color: root.pal ? root.pal.accent : "white"; opacity: 0.8; z: 2000 }
    Rectangle { visible: root.editing && root.guideY >= 0; y: root.guideY - 0.5; x: 0; height: 1; width: root.width; color: root.pal ? root.pal.accent : "white"; opacity: 0.8; z: 2000 }
}
