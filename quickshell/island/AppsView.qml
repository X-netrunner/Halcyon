import QtQuick
import Quickshell
import "LauncherLogic.js" as L

// The launcher's apps: Pinned / Recent / A-Z as a grid (or a list), or one flat grid of search results.
//
// Only the rows that are on screen exist (a row = one line of tiles or a section title; rows have fixed heights, so the scroll
// size is exact with 500+ apps). One highlight rectangle slides to the chosen tile (it is not part of any tile), and the list
// scrolls itself to keep the choice in view. Everything that is not drawing (the keys, Enter, the menu) is driven by Launcher.qml
// through the functions and signals below.
Item {
    id: v
    property var pal
    property bool neutral: true            // the chosen tile's tone: the text colour (neutral) or the accent
    property bool live: true               // false while the launcher is closed: no rows exist
    property var sections: []              // [{ key, title, letter?, items }]  (LauncherLogic.sections / search)
    property bool rowMode: false           // a list instead of a grid
    property string iconSize: "m"          // s | m | l
    property bool showIndex: false         // the letter strip (the A-Z list)
    property bool dragOn: false            // pinned tiles can be dragged to a new place
    property real speedK: 1
    property var iconUrl: function (e) { return "" }
    property string emptyText: ""
    property int maxViewH: 400
    property int current: -1               // the chosen tile (a flat index)

    signal activated(int flat)
    signal menuRequested(int flat)
    signal pinMoved(int from, int to)

    readonly property int idxW: 16
    readonly property var tile: L.tileFor(iconSize, rowMode ? "list" : "grid")
    readonly property bool indexOn: showIndex && layout.letters.length > 1
    readonly property real listWidth: Math.round(width - (rowMode && indexOn ? idxW : 0))
    readonly property int cols: rowMode ? 1 : L.colsFor(listWidth - 2 * pal.s3, tile.cellW)
    readonly property real cellW: rowMode ? listWidth : tile.cellW
    readonly property real padLeft: rowMode ? 0 : Math.floor((listWidth - cols * tile.cellW) / 2)
    readonly property var layout: L.pack(sections, { cols: cols, tileH: tile.tileH, headH: pal.s5, gap: pal.s3 })
    readonly property var currentEntry: layout.flat[current] ? layout.flat[current].e : null
    readonly property int pinCount: sections.length > 0 && sections[0].key === "pins" ? sections[0].items.length : 0
    readonly property real contentH: layout.height > 0 ? layout.height + pal.s2 : 0
    readonly property real wantedViewH: layout.flat.length === 0 ? (emptyText !== "" ? 40 : 0) : Math.min(maxViewH, contentH)
    readonly property string curLetter: {
        var f = layout.flat[current]
        var s = f ? sections[f.sec] : null
        return s && s.letter ? s.letter : ""
    }

    // ---- what the rows and tiles ask
    function rowFor(key) { return layout.byKey[key] || null }
    function flatAt(i) { return layout.flat[i] || null }
    function isPinTile(i) { return i >= 0 && i < pinCount }
    function pinNoOf(i) { return isPinTile(i) && i < 9 ? i + 1 : 0 }
    property real hx: -1                   // the last real pointer place, so a list that scrolls under a resting pointer keeps the choice
    property real hy: -1
    function hover(i, gx, gy) {
        // right after the list was rebuilt the first pointer event only notes where the pointer is (new tiles appearing under a resting
        // pointer must not take the choice away from the best match)
        if (hx === -2) { hx = gx; hy = gy; return }
        if (Math.abs(gx - hx) > 1 || Math.abs(gy - hy) > 1) { hx = gx; hy = gy; if (current !== i) current = i }
    }
    function menuAt(i) { current = i; menuRequested(i) }

    // ---- the choice
    function apply(secs, sel, keepScroll) {
        hx = -2
        current = sel
        sections = secs
        if (!keepScroll) fl.contentY = 0
        placed = false
        place(false)
        reveal(false)
    }
    function moveSel(dir) { var n = L.navigate(layout, current, dir); if (n >= 0) current = n }
    function stepFlat(d) {
        var n = layout.flat.length
        if (n > 0) current = (Math.max(0, current) + d + n) % n
    }
    function jumpSection(d) { var n = L.nextSection(layout, current, d); if (n >= 0) current = n }
    function jumpLetter(letter) {
        for (var i = 0; i < layout.letters.length; i++) {
            if (layout.letters[i].letter !== letter) continue
            current = layout.letters[i].flat
            scrollAnim.stop()
            var t = Math.max(0, Math.min(Math.max(0, contentH - fl.height), layout.letters[i].y + pal.s3))
            if (pal.motion > 0.05) { scrollAnim.to = t; scrollAnim.start() } else fl.contentY = t
            return
        }
    }
    onCurrentChanged: { place(true); reveal(true) }
    onLayoutChanged: { placed = false; place(false) }

    // the chosen tile's box in this item's own coordinates (the app menu hangs from it)
    function tileRect(i) {
        var r = rectOf(i)
        return r ? { x: r.x, y: Math.round(r.y - fl.contentY), w: r.w, h: r.h } : null
    }
    function rectOf(i) {
        var f = layout.flat[i]
        if (!f) return null
        var row = layout.rows[f.row]
        return { x: Math.round(padLeft + (rowMode ? 0 : f.col * cellW)), y: row.y, w: Math.round(cellW), h: row.h }
    }

    // ---- the sliding highlight
    property bool placed: false
    property bool ready: false
    Component.onCompleted: { ready = true; place(false) }
    readonly property int inset: pal.s1
    function place(anim) {
        if (!ready) return
        var r = rectOf(current)
        selAnim.stop()
        if (!r) return
        var x = r.x + inset, y = r.y + 2, w = r.w - 2 * inset, h = r.h - 4
        if (anim && placed && pal.motion > 0.05) { ax.to = x; ay.to = y; aw.to = w; ah.to = h; selAnim.start() }
        else { sel.x = x; sel.y = y; sel.width = w; sel.height = h }
        placed = true
    }
    function reveal(anim) {
        if (!ready) return
        var t = L.scrollFor(layout, current, fl.contentY, fl.height, pal.s2)
        scrollAnim.stop()
        if (Math.abs(t - fl.contentY) < 0.5) return
        if (anim && pal.motion > 0.05) { scrollAnim.to = t; scrollAnim.start() } else fl.contentY = t
    }
    ParallelAnimation {
        id: selAnim
        NumberAnimation { id: ax; target: sel; property: "x"; duration: Math.round(v.pal.dFast * 0.75 * v.speedK); easing.type: Easing.BezierSpline; easing.bezierCurve: v.pal.curveCalm }
        NumberAnimation { id: ay; target: sel; property: "y"; duration: Math.round(v.pal.dFast * 0.75 * v.speedK); easing.type: Easing.BezierSpline; easing.bezierCurve: v.pal.curveCalm }
        NumberAnimation { id: aw; target: sel; property: "width"; duration: Math.round(v.pal.dFast * 0.75 * v.speedK); easing.type: Easing.BezierSpline; easing.bezierCurve: v.pal.curveCalm }
        NumberAnimation { id: ah; target: sel; property: "height"; duration: Math.round(v.pal.dFast * 0.75 * v.speedK); easing.type: Easing.BezierSpline; easing.bezierCurve: v.pal.curveCalm }
    }
    NumberAnimation {
        id: scrollAnim
        target: fl; property: "contentY"
        duration: Math.round(v.pal.dMed * 0.8 * v.speedK)
        easing.type: Easing.BezierSpline; easing.bezierCurve: v.pal.curveCalm
    }

    // ---- dragging a pinned tile
    property int dragFrom: -1
    property int dragSlot: -1
    property real ghostX: 0
    property real ghostY: 0
    function beginDrag(i) { dragFrom = i; dragSlot = i; current = i }
    function dragTo(gx, gy) {
        if (dragFrom < 0) return
        ghostX = gx; ghostY = gy
        var f0 = layout.flat[0]
        if (!f0) return
        dragSlot = L.dropSlot(gx - padLeft, gy + fl.contentY, { cols: cols, cellW: cellW, tileH: tile.tileH, top: layout.rows[f0.row].y, count: pinCount })
    }
    function endDrag() {
        var from = dragFrom, to = dragSlot
        dragFrom = -1; dragSlot = -1
        if (from >= 0 && to >= 0 && to !== from) pinMoved(from, to)
    }
    readonly property var slotRect: dragFrom >= 0 && dragSlot >= 0 ? rectOfSlot(dragSlot) : null
    function rectOfSlot(s) {
        var f0 = layout.flat[0]
        if (!f0) return null
        var top = layout.rows[f0.row].y
        return { x: Math.round(padLeft + (rowMode ? 0 : (s % cols) * cellW)), y: top + Math.floor(s / cols) * tile.tileH, w: Math.round(cellW), h: tile.tileH }
    }

    // ---- the scrolling rows
    FadeEdges {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: v.listWidth
        fadeTop: v.pal.s3
        fadeBottom: v.pal.s5
        flick: fl
        Flickable {
            id: fl
            anchors.fill: parent
            contentWidth: width
            contentHeight: v.contentH
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: v.dragFrom < 0
            // the rows that touch the screen (plus a little more): a row that scrolls away is destroyed
            readonly property int firstRow: {
                var rows = v.layout.rows, top = contentY - 2 * v.tile.tileH
                for (var i = 0; i < rows.length; i++) if (rows[i].y + rows[i].h >= top) return i
                return 0
            }
            readonly property int lastRow: {
                var rows = v.layout.rows, bot = contentY + height + 2 * v.tile.tileH
                for (var i = rows.length - 1; i >= 0; i--) if (rows[i].y <= bot) return i
                return -1
            }

            Rectangle {
                id: sel
                z: -1
                visible: v.currentEntry !== null
                radius: Math.min(v.pal.rMd, Math.round(height / 2))
                color: v.neutral ? Qt.alpha(v.pal.text, v.pal.light ? 0.08 : 0.10) : Qt.alpha(v.pal.accent, 0.14)
            }
            // where a dragged pin will land
            Rectangle {
                visible: v.slotRect !== null && v.dragSlot !== v.dragFrom
                x: v.slotRect ? v.slotRect.x + v.inset : 0
                y: v.slotRect ? v.slotRect.y + 2 : 0
                width: v.slotRect ? v.slotRect.w - 2 * v.inset : 0
                height: v.slotRect ? v.slotRect.h - 4 : 0
                radius: v.pal.rMd
                color: "transparent"
                border.width: 2
                border.color: Qt.alpha(v.pal.accent, 0.6)
            }
            Repeater {
                model: ScriptModel {
                    values: v.live ? v.layout.rows.slice(fl.firstRow, fl.lastRow + 1) : []
                    objectProp: "key"
                }
                delegate: AppsRow { view: v }
            }
        }
    }

    LetterIndex {
        visible: v.indexOn
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: v.pal.s2; bottomMargin: v.pal.s2 }
        width: v.idxW
        pal: v.pal
        letters: v.layout.letters
        current: v.curLetter
        onPicked: l => v.jumpLetter(l)
    }

    // the dragged pin follows the pointer
    Image {
        visible: v.dragFrom >= 0
        z: 50
        width: v.tile.icon; height: v.tile.icon
        x: Math.round(v.ghostX - width / 2)
        y: Math.round(v.ghostY - height / 2)
        sourceSize: Qt.size(width * 2, height * 2)
        source: v.currentEntry ? v.iconUrl(v.currentEntry.ref) : ""
        smooth: true
        opacity: 0.9
    }

    LText {
        visible: v.layout.flat.length === 0 && v.emptyText !== ""
        pal: v.pal
        anchors.centerIn: parent
        text: v.emptyText
        color: v.pal.muted
    }
}
