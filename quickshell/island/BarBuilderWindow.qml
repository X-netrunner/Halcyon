import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "BarLayout.js" as BL
import "BarSmart.js" as BS

// The bar builder window (Settings > Bar style > Bar builder > "Open the bar builder"). A dimmed overlay with one card on it, pick and place:
//
//   Preview      the top strip of your own wallpaper with the bar drawn on it exactly as it will look (same shape, edge, elements, room).
//   Placer       the bar as an editable grid (a faint line every 8 px, a stronger one every fourth, clearer while an element moves). Three places:
//                left / middle / right (top / middle / bottom on a left / right bar). Drag an element to move it, pull either end to give it
//                more room (it snaps to the grid and shows "+N cells"; the music visualizer stretches into it with more bars), right-click takes it off.
//   Menus        Style, Edge, Rail look (rails only) and Special workspaces: four drop-down menus in one row.
//   Ready        every element as an icon of how it will look on the bar. Click one, then click a spot on the grid, or drag it there.
//                An element can be placed more than once (two clocks, ...).
//   Toolbar      undo / redo, tidy, balance, the command list ("/" or Ctrl+K) and what the health check found (BarSmart.js).
//   Fine-tune    on the right, inside the window: spacing numbers, balance, screen border. The header button shows / hides it.
// Every change is saved and shown on the real bar and in the preview at once. Nothing runs while the window is closed.
Item {
    id: root

    property var pal
    property bool open: false
    property var layout: null                  // opt.barLayout (anything: it is cleaned up here)
    property string barPadding: "normal"       // low | normal | high : the real bar height
    property bool spacious: false              // Settings > Bar style > Spacing (what "auto" spacing comes to)
    property string wifiLook: "bars"
    property string btMode: "connected"
    property bool showBatPct: false
    property string wallpaperPath: ""          // the wallpaper in use: the preview shows the top strip of it
    property string sysmode: ""                // (kept for Settings.qml: the same inputs as the other builders)
    property var starData: null
    property bool profileStars: true
    property bool breathe: true          // the icons of things that are going on breathe (Settings > Bar behaviour > Breathing bar icons)
    property bool movingStars: true      // the few stars flying over the card (Settings > Look > Moving stars); the constellations are not drawn here
    signal edited(var layout)
    property var slots: null                   // opt.barSlots: the three layouts saved by hand
    signal slotsEdited(var slots)
    // Border around the screen (ScreenFrame.qml): the on / off switch, thickness and inner corner radius live here now
    property bool frameOn: false
    property int frameW: 12
    property int frameR: 22
    signal frameEdited(string key, var value)
    signal closed()
    signal tabPicked(string k)        // the tab strip: Settings.qml (switchBuilder) opens that builder

    // `baseCur` is what is saved; `cur` is the same while nothing is being resized, and the layout as it would be while an end of an element is pulled
    // (so the grid, the preview and the sizes all follow the pointer, and only the let-go is saved)
    readonly property var baseCur: BL.normalize(layout)
    property string resId: ""                  // the instance key whose room is being pulled ("" = none)
    property real resPad: 0                    // its room per side, snapped to the grid
    property real resStart: 0
    property string offZone: ""                // the capsule being slid in the preview ("" = none)
    property real offVal: 0
    readonly property var cur: resId !== "" ? BL.setRoom(baseCur, resId, resPad) : offZone !== "" ? BL.setOff(baseCur, offZone, offVal) : baseCur
    readonly property bool solidIcons: cur.icons !== "classic"
    function endSlide(commit) {
        var z = offZone, v = offVal
        if (z === "") return
        if (commit && v !== baseCur.off[z]) edited(BL.setOff(baseCur, z, v))
        offZone = ""
    }
    function toggleSplit() {
        if (BL.isSplit(cur)) apply(BL.join(cur), "Joined back into one bar")
        else apply(BL.split(cur), "Split into capsules  ·  drag one in the preview to move it")
    }
    function autoFit() { apply(BS.autoFit(cur, smartCtx()), "Clock centred and the sides fitted around it", "Already fitted") }
    property string fineSec: ""                // the section whose side panel is open: bar | spacing | balance | element | border
    readonly property bool fineOpen: fineSec !== ""
    onSelChanged: if (sel !== "") fineSec = "element"
    property string menuOpen: ""               // which of the four menus is open ("" = none)
    property string armed: ""                  // the element picked in the ready row, waiting for a click on the grid ("" = none)
    readonly property bool aiming: dragId !== "" || armed !== ""
    // the bar's size as the editor draws it, for the preview
    readonly property real pvBodyW: barBody.width
    readonly property real pvBodyH: vBody.height
    readonly property real pvColW: vBody.colW
    readonly property var tileIds: {
        var out = []
        for (var i = 0; i < BL.catalog.length; i++) out.push(BL.catalog[i].id)
        return out
    }

    // ---------------------------------------------------------------- the bar's numbers (the same formulas as CustomBar.qml)
    readonly property int barH: ({ low: 26, normal: 32, high: 40 })[barPadding] || 32
    readonly property var sp: BL.resolve(cur, barH, spacious)
    readonly property bool isl: cur.shape === "island"
    readonly property bool rail: cur.shape === "rail"
    // a Left / Right bar: the preview is drawn upright, on that edge of a small screen, its three places stacked Top / Middle / Bottom
    readonly property bool vert: BL.isVert(cur.side)
    readonly property string longWord: vert ? "longer" : "wider"
    // what the left and right place are called on this bar (Left / Right, or Top / Bottom on a Left / Right bar)
    readonly property string nameL: BL.zoneTitle(cur, "left")
    readonly property string nameR: BL.zoneTitle(cur, "right")
    readonly property real earR: (isl || rail) ? 0 : Math.round(barH * 0.42)
    readonly property real cornR: isl ? barH / 2 : Math.round(barH * 0.42)
    readonly property int textPx: Math.round(barH * 0.44)
    readonly property int curH: Math.round(textPx * 1.3)
    readonly property int curW: Math.round(curH * 0.55)
    readonly property int offH: Math.round(curH * 0.85)
    readonly property int offW: Math.round(curW * 0.8)
    readonly property var rm: BL.railMetrics(barH)                    // the rail's numbers: the same ones CustomBar.qml / BarSlot.qml use
    readonly property int icoH: rail ? rm.ico : offH
    // the body of the bar: the real bar's fill (CustomBar.qml fillCol), so a rail strip is as dark here as on the screen
    readonly property color barFill: frameOn ? pal.frameCol : Qt.alpha(pal.bg, Math.min(0.97, pal.glassBar + 0.26))
    readonly property int comboSize: Math.round(barH * 0.78)
    // same numbers as CustomBar.qml: the status stack and the bar's two accents (text = the second one)
    readonly property bool stackOn: true
    readonly property int stackPx: rail ? rm.ico : Math.round(barH * 0.56)
    readonly property int stackGap: rail ? 8 : Math.round(barH * 0.45)
    readonly property color ink: pal.accent2
    readonly property color inkDim: Qt.alpha(ink, 0.65)
    readonly property int gapL: sp.gap
    readonly property int gapC: cur.gap !== null ? cur.gap : sp.autoMidGap
    readonly property int gapR: cur.gap !== null ? cur.gap : sp.autoRightGap
    readonly property int minZone: 76                         // an empty place is shown this wide so there is something to drop on
    readonly property int minZoneV: 120                       // ... and on an upright bar this wide
    readonly property int minZoneH: 56                        // ... and this tall
    // the picture is drawn bigger or smaller to fit the card; every number you read or type is in real screen pixels
    readonly property real zoom: Math.max(0.6, Math.min(1.7, (stage.width - 48) / Math.max(1, barBody.width)))
    // the upright bar is drawn to fit the height of the stage
    readonly property real zoomV: Math.max(0.3, Math.min(1.4, (stage.height - 44) / Math.max(1, vBody.height)))

    // Special workspaces "Over workspaces": the real bar shows them on top of the workspaces only while one is open. The preview plays that:
    // every 5 s the workspaces step back (slowly, ~0.9 s) and the special ones come forward, then they swap again.
    readonly property bool specOver: cur.spMode === "over"
    property bool specDemo: false
    Timer {
        interval: 5000; repeat: true; triggeredOnStart: true
        running: root.open && root.specOver
        onTriggered: root.specDemo = !root.specDemo
        onRunningChanged: if (!running) root.specDemo = false
    }
    // Split rail: each place sits in its own floating pill with this much extra air inside (CustomBar.qml: zonePad, + 6 for the pill's end)
    readonly property bool splitRail: rail && cur.rstyle === "split"
    readonly property real zonePad: splitRail ? 8 : 0
    readonly property real pillEnd: 6 + zonePad

    readonly property var fakeNet: ({ wifi: "on", ssid: "Home", signal: 80, bt: "on", btdev: "Buds", btn: 1, eth: false })
    readonly property var fakeStats: ({ hasBat: true, bat: 72, charging: false, cpu: 12, memGb: "6.1", mem: 38, temp: 54 })
    readonly property string nowTime: Qt.formatDateTime(new Date(), "hh:mm AP")
    readonly property string nowDate: Qt.formatDateTime(new Date(), "ddd") + "  " + Qt.formatDateTime(new Date(), "d MMM")

    // ---------------------------------------------------------------- sizes and the symmetry help
    // an element's length along the bar (the room is added by BL.zoneWidth); `key` is an instance key
    function widthOf(key) {
        var id = BL.baseOf(key)
        if (id === "specials" && specOver) return 0     // no room of its own: the special workspaces show on top of the workspaces
        var ch = meas.children
        for (var i = 0; i < ch.length; i++) if (ch[i].wid === id) return vert ? ch[i].height : ch[i].width
        return vert ? barH : 40
    }
    readonly property real wLeft: BL.zoneWidth(cur, cur.left, widthOf, gapL)
    readonly property real wMid: BL.zoneWidth(cur, cur.center, widthOf, gapC)
    readonly property real wRight: BL.zoneWidth(cur, cur.right, widthOf, gapR)
    readonly property real diffLR: wLeft - wRight
    readonly property var tip: BL.bestMove(cur, widthOf, gapL, gapR, 6)

    function px(v) { return Math.round(v) + " px" }

    // ---------------------------------------------------------------- undo / redo
    // Every change lands in `layout` (from here or from the Settings rows), so the history just watches what is saved.
    property var undoStack: []
    property var redoStack: []
    Pending { id: pend }
    property string lastJson: ""
    property bool rewinding: false
    onBaseCurChanged: {
        var j = JSON.stringify(baseCur)
        if (j === lastJson) return
        pend.flush()                 // another change: the take-off's Undo bar goes (Ctrl+Z still works)
        if (open && lastJson !== "" && !rewinding) { undoStack = undoStack.concat([lastJson]).slice(-60); redoStack = [] }
        lastJson = j
    }
    function resetHistory() { undoStack = []; redoStack = []; lastJson = JSON.stringify(baseCur) }
    function rewind(back) {
        var from = back ? undoStack : redoStack
        if (!from.length || dragId !== "" || resId !== "") return
        var target = from[from.length - 1], now = lastJson
        if (back) { undoStack = from.slice(0, -1); redoStack = redoStack.concat([now]) }
        else { redoStack = from.slice(0, -1); undoStack = undoStack.concat([now]) }
        rewinding = true
        lastJson = target
        edited(JSON.parse(target))
        rewinding = false
        say(back ? "Undone" : "Redone")
    }

    // ---------------------------------------------------------------- the smart part (BarSmart.js)
    function smartCtx() { return { widthOf: widthOf, screen: vert ? root.height : root.width, barH: barH, spacious: spacious } }
    readonly property var issues: (open && meas.ready && root.width > 0 && root.height > 0) ? BS.health(cur, smartCtx()) : []
    readonly property int problems: issues.filter(function (e) { return e.level !== "tip" }).length
    property string flash: ""
    Timer { id: flashT; interval: 2600; onTriggered: root.flash = "" }
    function say(t) { flash = t; flashT.restart() }
    // one door for everything the smart tools do: save it, and say what happened (or that there was nothing to do)
    function apply(l, done, nothing) {
        if (BS.same(l, baseCur)) { say(nothing || "Nothing to change"); return false }
        edited(l)
        say(done)
        return true
    }
    function tidyUp() { apply(BS.tidy(cur), "Sorted into the usual order", "Already tidy") }
    function balanceUp() { apply(BS.balance(cur, smartCtx()), "Sides balanced", "No move would make the sides more even") }
    function fixAll() { apply(BS.fixAll(cur, smartCtx()), "Problems fixed", "No problems to fix") }
    function addSmart(id) {
        var k = BL.newKey(cur, id)
        armed = ""; hoverZone = ""
        if (apply(BS.addSmart(cur, id), BL.nameOf(id) + " added")) selId = k
    }
    function takeOff(key) {
        if (apply(BL.remove(cur, key), BL.nameOf(key) + " taken off  ·  Ctrl+Z brings it back"))
            pend.ask("off", BL.nameOf(key) + " taken off", function () {}, function () { root.rewind(true) })
    }
    function saveSlot(i) {
        var a = [0, 1, 2].map(function (n) { return slots && slots[n] ? slots[n] : null })
        a[i] = BL.copy(baseCur)
        slotsEdited(a)
        say("Saved to slot " + (i + 1))
    }
    function loadSlot(i) {
        if (!slots || !slots[i]) { say("Slot " + (i + 1) + " is empty"); return }
        apply(BL.normalize(slots[i]), "Slot " + (i + 1) + " loaded", "Slot " + (i + 1) + " is what you have now")
    }
    function copyCode() { clip.text = BS.encode(baseCur); clip.selectAll(); clip.copy(); say("Layout code copied") }
    function pasteCode() {
        clip.text = ""; clip.paste()
        var l = BS.decode(clip.text)
        if (l) apply(l, "Layout pasted", "That is the layout you already have")
        else say("The clipboard has no layout code. Copy one first.")
    }
    TextInput { id: clip; visible: false }

    // ---------------------------------------------------------------- the command list
    readonly property var commands: {
        if (!palette.shown) return []
        var out = []
        var cmd = function (title, words, run) { out.push({ title: title, words: words, run: run }) }
        BL.catalog.forEach(function (c) { cmd("Add " + c.name, c.hint + " " + c.id, function () { root.addSmart(c.id) }) })
        BL.keys(root.cur).forEach(function (k) { cmd("Take off " + BL.nameOf(k), "remove delete " + BL.baseOf(k), function () { root.takeOff(k) }) })
        cmd("Auto fit: clock in the middle", "center smart visualizer", root.autoFit)
        cmd(BL.isSplit(root.cur) ? "Join into one bar" : "Split into capsules", "separate island move", root.toggleSplit)
        cmd(root.solidIcons ? "Use classic icons" : "Use solid icons", "wifi battery bluetooth style", function () { root.apply(BL.setFlag(root.cur, "icons", root.solidIcons ? "classic" : "solid"), "Icons changed") })
        cmd("Ask your local model", "ai llm ollama", function () { root.fineSec = "ai" })
        cmd("Tidy the order", "sort arrange auto smart", root.tidyUp)
        cmd("Balance the sides", "even symmetry center", root.balanceUp)
        cmd("Fix problems", "health check doctor", root.fixAll)
        cmd("Undo", "back", function () { root.rewind(true) })
        cmd("Redo", "forward", function () { root.rewind(false) })
        BS.presets.forEach(function (p) { cmd("Use the " + p.name + " layout", "preset " + p.hint, function () { root.apply(BS.applyPreset(root.cur, p.id), p.name + " layout applied") }) })
        ;[0, 1, 2].forEach(function (i) {
            cmd("Save to slot " + (i + 1), "keep store mine", function () { root.saveSlot(i) })
            cmd("Load slot " + (i + 1), "restore mine", function () { root.loadSlot(i) })
        })
        cmd("Copy layout code", "share export", root.copyCode)
        cmd("Paste layout code", "import", root.pasteCode)
        ;[["notch", "Notch"], ["island", "Island"], ["rail", "Rail"]].forEach(function (s) { cmd("Style: " + s[1], "shape look", function () { root.apply(BL.setShape(root.cur, s[0]), s[1] + " style") }) })
        BL.sides.forEach(function (s) { cmd("Move bar to the " + s + " edge", "side position", function () { root.apply(BL.setSide(root.cur, s), "Bar on the " + s) }) })
        return out
    }

    // ---------------------------------------------------------------- the picked element, from the keyboard
    function nudge(d) {
        for (var z = 0; z < BL.zones.length; z++) {
            var zn = BL.zones[z], a = cur[zn], i = a.indexOf(sel)
            if (i < 0) continue
            var j = i + d
            if (j >= 0 && j < a.length) edited(BL.step(cur, zn, i, d))
            else edited(BL.hop(cur, zn, i, d))
            return
        }
    }
    function cycle(d) {
        var k = BL.keys(cur)
        if (!k.length) return
        var i = k.indexOf(sel)
        selId = k[i < 0 ? (d > 0 ? 0 : k.length - 1) : (i + d + k.length) % k.length]
    }
    function grow(key, d) {
        var v = BL.snapPad(BL.roomOf(cur, key) + d * BL.padStep, BL.roomMax(key))
        if (v !== BL.roomOf(cur, key)) edited(BL.setRoom(cur, key, v))
    }
    // what the sizes would be if the element in the hand were dropped here
    function dropText() {
        if (hoverZone === "tray") return dragFrom === "tray" ? "" : "Take " + BL.nameOf(dragId) + " off the bar"
        if (hoverZone === "") return ""
        var idx = insIdx
        if (dragFrom === hoverZone && dragFromIdx < idx) idx -= 1
        var o = dragFrom === "tray" ? BL.insert(cur, dragId, hoverZone, idx) : BL.place(cur, dragId, hoverZone, idx)
        var l = BL.zoneWidth(o, o.left, widthOf, gapL), r = BL.zoneWidth(o, o.right, widthOf, gapR)
        var d = Math.round(Math.abs(l - r))
        return nameL + " " + px(l) + "  ·  " + nameR + " " + px(r) + "  ·  " + (d <= 6 ? "match" : d + " px apart")
    }

    // ---------------------------------------------------------------- resizing (hold an end of an element and pull: more room, or less)
    // An element's room is the grid: every cell is BL.gridCell px along the bar, and each cell of growth is BL.padStep px on each side of the element.
    // The music visualizer fills it with more, wider-spread bars; every other element keeps its own size and gains space around it.
    // It can shrink back to none (the element's natural size).
    readonly property real zk: vert ? zoomV : zoom
    function beginResize(key) { resId = key; resStart = BL.roomOf(baseCur, key); resPad = resStart; selId = key; menuOpen = "" }
    // delta: how far the pointer has moved along the bar since the press (screen px); dir: +1 for the far end of the element, -1 for the near end
    function moveResize(delta, dir) {
        if (resId === "") return
        resPad = BL.snapPad(resStart + dir * delta / zk / 2, BL.roomMax(resId))
        var n = BL.padCells(cur, resId)
        hint = BL.nameOf(resId) + ":  +" + n + (n === 1 ? " cell" : " cells") + "  (" + Math.round(resPad * 2) + " px)"
    }
    function endResize(commit) {
        var id = resId, v = resPad
        if (id === "") return
        if (commit && v !== resStart) edited(BL.setRoom(baseCur, id, v))
        resId = ""; hint = ""
    }

    // ---------------------------------------------------------------- dragging (pointer driven, so the drop line is ours)
    property string dragId: ""                 // the instance key being carried, or the catalog id of a new element out of the ready row ("" = none)
    property string dragFrom: ""               // left | center | right | tray (= from the ready row: a new copy)
    property int dragFromIdx: -1
    property real dragX: 0                     // the pointer, in this window's coordinates
    property real dragY: 0
    property string hoverZone: ""              // the place under the pointer: left | center | right | tray | ""
    property int insIdx: 0                     // where it would land in that place
    property real insX: 0                      // the drop line, in the bar's own pixels
    property string hint: ""
    property string selId: ""                  // the element picked for its room number
    readonly property string sel: BL.placed(cur, selId) ? selId : ""

    function zoneItem(k) { if (vert) return k === "left" ? zoneT : (k === "center" ? zoneM : zoneB); return k === "left" ? zoneL : (k === "center" ? zoneC : zoneR) }
    function rowOf(k) { if (vert) return k === "left" ? colT : (k === "center" ? colM : colB); return k === "left" ? rowL : (k === "center" ? rowC : rowR) }
    function gapFor(k) { return k === "left" ? gapL : (k === "center" ? gapC : gapR) }
    function slotsOf(k) {
        var out = [], ch = rowOf(k).children
        for (var i = 0; i < ch.length; i++) if (ch[i].wid !== undefined && ch[i].visible) out.push(ch[i])
        return out
    }
    function inside(item, x, y) {
        var p = item.mapFromItem(root, x, y)
        return p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height
    }
    function aim(zn, px, py) {
        var kids = slotsOf(zn), zi = zoneItem(zn), row = rowOf(zn), g = gapFor(zn)
        if (kids.length === 0) { insIdx = 0; insX = zi.x + zi.width / 2 - 1; return }
        var best = kids[0], bd = 1e12
        for (var i = 0; i < kids.length; i++) {
            var d = Math.abs(px - (zi.x + row.x + kids[i].x + kids[i].width / 2))
            if (d < bd) { bd = d; best = kids[i] }
        }
        var cx = zi.x + row.x + best.x + best.width / 2
        var before = px < cx
        insIdx = best.idx + (before ? 0 : 1)
        insX = zi.x + row.x + (before ? best.x - g / 2 : best.x + best.width + g / 2) - 1
    }
    // the same as aim() for an upright bar: the pointer's height decides where in the column it would land; insX is then the drop line's y
    function aimV(zn, py) {
        var kids = slotsOf(zn), zi = zoneItem(zn), col = rowOf(zn), g = gapFor(zn)
        if (kids.length === 0) { insIdx = 0; insX = zi.y + zi.height / 2 - 1; return }
        var best = kids[0], bd = 1e12
        for (var i = 0; i < kids.length; i++) {
            var d = Math.abs(py - (zi.y + col.y + kids[i].y + kids[i].height / 2))
            if (d < bd) { bd = d; best = kids[i] }
        }
        var cy = zi.y + col.y + best.y + best.height / 2
        var before = py < cy
        insIdx = best.idx + (before ? 0 : 1)
        insX = zi.y + col.y + (before ? best.y - g / 2 : best.y + best.height + g / 2) - 1
    }
    // which place is under the pointer (x, y in this window's coordinates) and where it would land there. Used while carrying and while an element is picked.
    function aimAt(x, y) {
        if (vert) {
            var q = vBody.mapFromItem(root, x, y)
            var zv = ""
            if (q.x >= -34 && q.x <= vBody.width + 34 && q.y >= -16 && q.y <= vBody.height + 16)
                zv = q.y < zoneM.y - 6 ? "left" : (q.y > zoneM.y + zoneM.height + 6 ? "right" : "center")
            else if (inside(wTray, x, y)) zv = "tray"
            hoverZone = zv
            if (zv !== "" && zv !== "tray") aimV(zv, q.y)
            return
        }
        var p = barBody.mapFromItem(root, x, y)
        var z = ""
        if (p.x >= -16 && p.x <= barBody.width + 16 && p.y >= -34 && p.y <= barBody.height + 34)
            z = p.x < zoneC.x - 6 ? "left" : (p.x > zoneC.x + zoneC.width + 6 ? "right" : "center")
        else if (inside(wTray, x, y)) z = "tray"
        hoverZone = z
        if (z !== "" && z !== "tray") aim(z, p.x, p.y)
    }
    function beginDrag(id, zone, idx, x, y) {
        menuOpen = ""
        dragId = id; dragFrom = zone; dragFromIdx = idx
        hint = BL.nameOf(id) + ": " + BL.hintOf(id)
        moveDrag(x, y)
    }
    function moveDrag(x, y) { dragX = x; dragY = y; aimAt(x, y) }
    function endDrag() { dragId = ""; dragFrom = ""; dragFromIdx = -1; hoverZone = ""; hint = "" }
    function cancelDrag() { endDrag() }
    function dropDrag() {
        var id = dragId, z = hoverZone, idx = insIdx, from = dragFrom, fi = dragFromIdx
        endDrag()
        if (id === "" || z === "") return                       // let go outside: nothing changes
        if (from === "tray") {                                  // out of the ready row: a new copy, on the bar
            if (z === "tray") return
            selId = BL.newKey(cur, id)
            edited(BL.insert(cur, id, z, idx))
            return
        }
        if (z === "tray") { edited(BL.remove(cur, id)); return } // dropped on the ready row: taken off the bar
        if (from === z && fi < idx) idx -= 1                    // it leaves its old spot first
        if (from === z && fi === idx) return
        selId = id
        edited(BL.place(cur, id, z, idx))
    }
    // a click on the grid while an element is picked in the ready row: a new copy lands where the line is
    function placeArmed() {
        var id = armed, z = hoverZone, idx = insIdx
        if (id === "" || z === "" || z === "tray") return
        selId = BL.newKey(cur, id)
        armed = ""; hoverZone = ""
        edited(BL.insert(cur, id, z, idx))
    }

    // ---------------------------------------------------------------- the window
    opacity: open ? 1 : 0
    layer.enabled: opacity > 0.01 && opacity < 0.99      // fades as one, not piece by piece
    visible: opacity > 0.01
    focus: open
    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    onOpenChanged: { if (open) { resetHistory(); Qt.callLater(function () { root.forceActiveFocus() }) } else { endDrag(); endResize(false); selId = ""; armed = ""; menuOpen = ""; flash = ""; palette.close() } }
    Component.onCompleted: if (open) { resetHistory(); Qt.callLater(function () { root.forceActiveFocus() }) }

    Keys.onPressed: function (e) {
        var ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier
        var back = vert ? Qt.Key_Up : Qt.Key_Left, fwd = vert ? Qt.Key_Down : Qt.Key_Right
        var used = true
        // a number box passes on the keys it cannot use (an arrow at the end of its text): those are not meant for the element
        var f = root.Window.activeFocusItem
        var typing = !!f && f.cursorPosition !== undefined
        if (typing && e.key !== Qt.Key_Escape) return
        if (e.key === Qt.Key_Slash || (ctrl && e.key === Qt.Key_K)) palette.open()
        else if (ctrl && e.key === Qt.Key_Z) rewind(!shift)
        else if (ctrl && e.key === Qt.Key_Y) rewind(false)
        else if (dragId !== "" || resId !== "") used = false
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) cycle(e.key === Qt.Key_Backtab || shift ? -1 : 1)
        else if (sel === "") used = false
        else if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) takeOff(sel)
        else if (ctrl && e.key === Qt.Key_D) addSmart(BL.baseOf(sel))
        else if (e.key === back || e.key === fwd) { if (shift) grow(sel, e.key === fwd ? 1 : -1); else nudge(e.key === fwd ? 1 : -1) }
        else used = false
        if (used) { e.accepted = true; return }
        if (e.key === Qt.Key_Escape) {
            if (root.menuOpen !== "") root.menuOpen = ""
            else if (root.resId !== "") root.endResize(false)
            else if (root.dragId !== "") root.cancelDrag()
            else if (root.armed !== "") root.armed = ""
            else if (root.sel !== "") root.selId = ""
            else root.closed()
            e.accepted = true
        }
    }

    // backdrop
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.pal.bg, root.pal.bwScrim)
        MouseArea { anchors.fill: parent; onClicked: root.closed() }
    }

    // ---------------------------------------------------------------- elements drawn the way the bar draws them (with sample data)
    // The same components the real bar uses; the numbers (time, battery, Wi-Fi ...) are samples, and the elements that only show
    // sometimes (Caffeine, Focus, Bg apps ...) are shown here all the time so they can be placed.
    Component { id: mWorkspaces
        Item {
            id: wsm
            height: root.barH
            // "over workspaces": the box is as wide as the wider of the two, so it does not jump about while the preview swaps them
            implicitWidth: Math.max(dotsRow.width, root.specOver ? spRow.width : 0)
            readonly property bool up: root.specOver && root.specDemo
            Row {
                id: dotsRow
                anchors.centerIn: parent
                height: root.barH
                spacing: root.rail ? root.rm.dotGap : root.gapL
                opacity: wsm.up ? 0.14 : 1
                scale: wsm.up ? 0.9 : 1
                Behavior on opacity { NumberAnimation { duration: Math.round(root.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Behavior on scale { NumberAnimation { duration: Math.round(root.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Repeater {
                    model: 5
                    delegate: Item {
                        required property int index
                        // a rail draws the dots the way the real rail does (a tall pill, round dots), in the accent only
                        readonly property real dw: root.rail ? (index === 0 ? root.rm.dotOnH : (index < 3 ? root.rm.dotOcc : root.rm.dotOff)) : (index === 0 ? root.curW : root.offW)
                        readonly property real dh: root.rail ? (index === 0 ? root.rm.dotOnW : (index < 3 ? root.rm.dotOcc : root.rm.dotOff)) : (index === 0 ? root.curH : root.offH)
                        width: dw
                        height: root.barH
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.dw
                            height: parent.dh
                            radius: Math.min(width, height) / 2
                            color: index === 0 ? root.pal.accent : (root.rail ? Qt.alpha(root.pal.accent, index < 3 ? 0.55 : 0.22) : (index < 3 ? Qt.alpha(root.pal.accent, 0.36) : Qt.alpha(root.pal.accent, 0.14)))
                        }
                    }
                }
            }
            // the special workspaces that are open, on top (only with "Over workspaces")
            Row {
                id: spRow
                anchors.centerIn: parent
                height: root.barH
                spacing: root.rail ? root.rm.dotGap : root.gapL
                visible: root.specOver && opacity > 0.01
                opacity: wsm.up ? 1 : 0
                scale: wsm.up ? 1 : 1.12
                Behavior on opacity { NumberAnimation { duration: Math.round(root.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Behavior on scale { NumberAnimation { duration: Math.round(root.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Repeater {
                    model: [0xF04CE, 0xF075A, 0xF04C5]
                    delegate: Item {
                        required property int index
                        required property var modelData
                        width: root.icoH + 4
                        height: root.barH
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            anchors.centerIn: parent
                            text: String.fromCodePoint(parent.modelData)
                            color: parent.index === 0 ? root.pal.accent : Qt.alpha(root.pal.accent, 0.5)
                            font.family: root.pal.font
                            font.pixelSize: root.icoH
                        }
                    }
                }
            }
        }
    }
    Component { id: mSpecials
        Row {
            height: root.barH
            spacing: root.gapL
            Repeater {
                model: [0xF04CE, 0xF075A, 0xF04C5]
                delegate: Item {
                    required property int index
                    required property var modelData
                    width: root.icoH + 4
                    height: root.barH
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        text: String.fromCodePoint(parent.modelData)
                        color: parent.index === 0 ? root.pal.accent : Qt.alpha(root.pal.accent, 0.5)
                        font.family: root.pal.font
                        font.pixelSize: root.icoH
                    }
                }
            }
        }
    }
    Component { id: mMusic
        Item {
            id: mus
            property real stretch: 0          // extra length (px, both ends together): more, wider-spread bars (BbMock sets it)
            property bool turned: false       // on a left / right bar the bars lie on their side, as on the real bar
            height: mus.turned ? viz.implicitWidth : root.barH
            implicitWidth: mus.turned ? root.barH : viz.implicitWidth
            Visualizer {
                id: viz
                anchors.centerIn: parent
                rotation: mus.turned ? 90 : 0
                pal: root.pal
                values: [30, 55, 80, 45, 65, 35]
                active: true
                extra: mus.stretch
            }
        }
    }
    Component { id: mLogo
        Item {
            id: lgo
            readonly property int lg: root.rail ? root.rm.logo : root.icoH
            height: root.barH
            implicitWidth: lg + (root.splitRail ? 4 : (root.rail ? 14 : 8))
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                anchors.centerIn: parent
                text: String.fromCodePoint(0xF08C7)
                color: root.ink
                font.family: root.pal.font
                font.pixelSize: root.rail ? lgo.lg + 2 : Math.round(root.icoH * 1.1)
            }
        }
    }
    Component { id: mPower
        Item {
            id: pwr
            readonly property color errCol: root.pal.accent
            height: root.barH
            implicitWidth: root.splitRail ? pwrIco.inkW + 6 : root.icoH + (root.rail ? 14 : 8)
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(root.barH - 4, root.icoH + (root.rail ? 14 : 12))
                height: width
                radius: width / 2
                color: root.rail ? "transparent" : Qt.alpha(pwr.errCol, 0.10)
                InkIcon {
                    id: pwrIco
                    anchors.centerIn: parent
                    width: inkW
                    glyph: String.fromCodePoint(0xF0425)
                    color: pwr.errCol
                    fontFamily: root.pal.font
                    px: root.rail ? root.rm.powerPx : Math.round(root.icoH * 1.05)
                }
            }
        }
    }
    Component { id: mClock
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            height: root.barH
            verticalAlignment: Text.AlignVCenter
            text: root.nowTime
            color: root.ink
            font.family: root.pal.uiFont
            font.pixelSize: root.rail ? root.rm.clockPx + 1 : root.textPx
            font.weight: Font.Medium
        }
    }
    Component { id: mDate
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            height: root.barH
            verticalAlignment: Text.AlignVCenter
            text: root.nowDate
            color: Qt.alpha(root.ink, 0.8)
            font.family: root.pal.uiFont
            font.pixelSize: root.rail ? root.rm.smallPx + 1 : Math.max(10, root.textPx - 2)
        }
    }
    Component { id: mStats
        Row {
            height: root.barH
            spacing: 12
            Repeater {
                model: [ { k: "CPU", v: "12%" }, { k: "RAM", v: "6.1G" }, { k: "Temp", v: "54°" } ]
                delegate: Row {
                    required property var modelData
                    spacing: 4
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: modelData.k; color: root.inkDim; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: modelData.v; color: root.ink; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
    }
    Component { id: mStatus
        Item {
            height: root.barH
            implicitWidth: stk.width
            // the real bar's status stack: one icon size, one cell, one gap, one hue (CustomBar.qml cStatus); the ring when `barStatusRing` is on
            Row {
                id: stk
                visible: root.stackOn
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.stackGap
                Repeater {
                    model: root.solidIcons ? [0xF0313] : [0xF0313, 0xF0928, 0xF00B1]
                    delegate: Item {
                        required property int index
                        required property var modelData
                        width: gl.implicitWidth; height: root.barH
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            id: gl
                            anchors.centerIn: parent
                            text: String.fromCodePoint(parent.modelData)
                            color: parent.index === 0 ? Qt.alpha(root.pal.accent, 0.40) : root.pal.accent
                            font.family: root.pal.font
                            font.pixelSize: root.stackPx
                        }
                    }
                }
                Item {
                    visible: root.solidIcons; width: stkWifi.width; height: root.barH
                    SolidWifi { id: stkWifi; anchors.centerIn: parent; size: root.stackPx; tint: root.pal.accent; on: true; signal: 80 }
                }
                Item {
                    visible: root.solidIcons; width: stkBtS.width; height: root.barH
                    SolidBt { id: stkBtS; anchors.centerIn: parent; size: root.stackPx; tint: root.pal.accent; on: true; linked: true }
                }
                Item {
                    width: stkBat.width; height: root.barH
                    BatteryIcon {
                        id: stkBat
                        solid: root.solidIcons
                        anchors.centerIn: parent
                        size: root.stackPx
                        level: 72
                        tint: root.pal.accent
                        fillColor: root.pal.accent
                        boltColor: root.pal.bg
                    }
                }
            }
            StatusRing {
                id: ring
                visible: !root.stackOn
                anchors.verticalCenter: parent.verticalCenter
                pal: root.pal
                net: root.fakeNet
                stats: root.fakeStats
                tint: root.pal.accent
                goodCol: root.ink
                lowCol: root.ink
                size: root.comboSize
                showWifi: true
                showBat: true
                btMode: root.btMode
                showPct: root.showBatPct
                textColor: root.ink
                textFont: root.pal.uiFont
                textPx: Math.max(10, root.textPx - 2)
            }
        }
    }
    Component { id: mWifi
        Item {
            height: root.barH
            implicitWidth: wf.width
            WifiIcon { solid: root.solidIcons; id: wf; anchors.centerIn: parent; pal: root.pal; net: root.fakeNet; look: root.wifiLook; tint: root.pal.accent; offTint: Qt.alpha(root.pal.accent, 0.3); size: root.icoH }
        }
    }
    Component { id: mBluetooth
        Item {
            height: root.barH
            implicitWidth: btT.implicitWidth
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: btT; anchors.centerIn: parent; text: String.fromCodePoint(0xF00AF); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: root.icoH }
        }
    }
    Component { id: mBattery
        Item {
            id: bat
            height: root.barH
            implicitWidth: batIco.width + (root.showBatPct ? pctT.implicitWidth + 5 : 0)
            // the real bar's battery: the horizontal pill with its small terminal and the level drawn inside it (here 72 %)
            BatteryIcon { solid: root.solidIcons;
                id: batIco
                y: Math.round((root.barH - height) / 2)
                size: root.icoH
                level: 72
                charging: false
                tint: root.pal.accent
                fillColor: root.pal.accent
                boltColor: root.pal.bg
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: pctT
                visible: root.showBatPct
                x: batIco.width + 5
                height: root.barH
                verticalAlignment: Text.AlignVCenter
                text: "72%"
                color: root.ink
                font.family: root.pal.uiFont
                font.pixelSize: Math.max(10, root.textPx - 2)
                font.weight: Font.Medium
            }
        }
    }
    Component { id: mCaffeine
        Item {
            height: root.barH
            implicitWidth: cafT.implicitWidth
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: cafT; anchors.centerIn: parent; text: String.fromCodePoint(0xF0176); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: root.icoH
                Breath { target: cafT; active: root.open && root.breathe } }
        }
    }
    Component { id: mNumLock
        Item {
            height: root.barH
            implicitWidth: nlKey.width
            Rectangle {
                id: nlKey
                anchors.verticalCenter: parent.verticalCenter
                width: nlText.implicitWidth + 12
                height: Math.round(root.textPx * 1.35)
                radius: height / 2
                color: root.pal.accent
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: nlText; anchors.centerIn: parent; text: "123"; color: root.pal.bg; font.family: root.pal.uiFont; font.pixelSize: Math.max(9, root.textPx - 4); font.weight: Font.Medium }
            }
        }
    }
    Component { id: mFocus
        Item {
            height: root.barH
            implicitWidth: focusRow.implicitWidth
            Row {
                id: focusRow
                anchors.centerIn: parent
                spacing: 4
                Breath { target: focusRow; active: root.open && root.breathe; low: 0.55; period: 3200 }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(0xF051B); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: root.icoH; anchors.verticalCenter: parent.verticalCenter }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "24:10"; color: root.ink; font.family: root.pal.uiFont; font.pixelSize: Math.max(10, root.textPx - 2); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
    Component { id: mBgApps
        Item {
            height: root.barH
            implicitWidth: bgRow.width
            Row {
                id: bgRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Breath { target: bgRow; active: root.open && root.breathe; low: 0.5; period: 2600 }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(0xF003B); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: root.icoH; anchors.verticalCenter: parent.verticalCenter }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "3"; color: root.ink; font.family: root.pal.uiFont; font.pixelSize: Math.max(10, root.textPx - 2); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
    function mockFor(id) {
        switch (id) {
        case "logo": return mLogo
        case "power": return mPower
        case "workspaces": return mWorkspaces
        case "specials": return mSpecials
        case "music": return mMusic
        case "clock": return mClock
        case "date": return mDate
        case "stats": return mStats
        case "status": return mStatus
        case "wifi": return mWifi
        case "bluetooth": return mBluetooth
        case "battery": return mBattery
        case "caffeine": return mCaffeine
        case "numlock": return mNumLock
        case "focus": return mFocus
        case "bgapps": return mBgApps
        }
        return null
    }


    // every element once, out of sight: their lengths are what the sizes and the suggestions are worked out from
    // (nothing is made while the window is closed)
    Row {
        id: meas
        visible: false
        // true once every element has been made, so the health check never measures a half-built list
        property bool ready: false
        Timer { interval: 60; running: root.open; onTriggered: meas.ready = true; onRunningChanged: if (!root.open) meas.ready = false }
        Repeater { model: root.open ? BL.catalog : []; delegate: BbMock { bb: root; required property var modelData; wid: modelData.id } }
    }


    // ---- the settings panel is its own panel beside the card: the card keeps its size (the preview is never made smaller); when the
    // two do not fit side by side the card slides left to make room, and only then does the panel overlap the card's right edge
    readonly property real sideGap: 12
    readonly property real sideEdge: 12
    readonly property real cardX0: Math.max(0, (width - card.width) / 2)
    readonly property real cardShift: Math.max(0, Math.min(cardX0 - sideEdge, cardX0 + card.width + sideGap + fineWrap.panelW + sideEdge - width))

    // ---------------------------------------------------------------- the card
    Glass {
        id: card
        pal: root.pal
        x: Math.round(root.cardX0 - root.cardShift * fineWrap.prog)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(parent.width - root.pal.bwSideGap * 2, root.pal.bwMaxW)
        height: Math.min(parent.height - root.pal.bwVertGap, root.pal.bwMaxH)
        radius: root.pal.rXl
        opacityBody: root.pal.solid ? 1 : root.pal.bwBody
        border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
        scale: root.open ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }

        // a click on the card must not close the window; it takes the typing focus off a number box and folds an open menu
        MouseArea { anchors.fill: parent; onPressed: m => { root.forceActiveFocus(); root.menuOpen = ""; m.accepted = true } }

        ColumnLayout {
            id: bbCol
            anchors.fill: parent
            anchors.margins: root.pal.bwPad
            spacing: root.pal.bwGap

            // ---- header (WinHeader: the same in every window)
            WinHeader {
                pal: root.pal
                glyph: 0xF1513
                title: "Bar builder"
                sub: root.pal.cap(root.cur.shape) + "  ·  " + root.cur.side + " edge  ·  " + BL.keys(root.cur).length + " elements"
                leading: [
                    CalmIconBtn {
                        pal: root.pal
                        glyph: 0xF0450
                        tip: "Reset the layout"
                        onClicked: {
                            if (root.apply(BL.defaults(), "Layout reset  ·  Ctrl+Z brings it back"))
                                pend.ask("reset", "Layout reset", function () {}, function () { root.rewind(true) })
                        }
                    }
                ]
                onClosed: root.closed()
            }

            BuilderTabs { pal: root.pal; current: "bar"; onPicked: k => root.tabPicked(k) }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: root.pal.bwGap

                // ======== the main column: preview, placer grid, menus, ready row
                ColumnLayout {
                    id: mainCol
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // ---- 1. how it will look on the screen: the top strip of your wallpaper with the bar on it
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 150
                        BbPreview { bb: root; anchors.fill: parent }
                        SecRail {
                            pal: root.pal
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 12
                            items: [{ k: "bar", t: "Bar", g: 0xF1513 }, { k: "spacing", t: "Spacing", g: 0xF062E }, { k: "balance", t: "Balance", g: 0xF0379 },
                                    { k: "element", t: "Element", g: 0xF0415 }, { k: "border", t: "Border", g: 0xF03D8 },
                                    { k: "check", t: root.issues.length ? "Check " + root.issues.length : "Check", g: root.problems ? 0xF0026 : 0xF05E0 }, { k: "layouts", t: "Layouts", g: 0xF056E }, { k: "ai", t: "Ask AI", g: 0xF06A9 }]
                            current: root.fineSec
                            onPicked: k => root.fineSec = (root.fineSec === k ? "" : k)
                        }
                    }

                    // ---- the placer: the bar as an editable grid
                    Rectangle {
                        id: stage
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.preferredHeight: root.vert ? 270 : Math.round(root.barH * root.zoom) + (root.isl ? 60 : 44)
                        Layout.minimumHeight: root.vert ? 190 : Math.round(root.barH * root.zoom) + (root.isl ? 60 : 44)
                        radius: root.pal.rLg
                        color: Qt.alpha(root.pal.bg, 0.55)
                        border.width: root.pal.calm ? 0 : 1
                        border.color: root.pal.lineTint
                        clip: true

                        // the top edge of the screen
                        Rectangle { visible: !root.isl && !root.vert; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 2; color: Qt.alpha(root.pal.accent, 0.35) }

                        Item {
                            id: zoomBox
                            visible: !root.vert
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: root.isl ? 20 : 4
                            width: barBody.width * root.zoom
                            height: barBody.height * root.zoom

                            Item {
                                id: barBody
                                transformOrigin: Item.TopLeft
                                scale: root.zoom
                                readonly property real sideW: Math.max(root.minZone, rowL.width, rowR.width)
                                readonly property real midW: Math.max(root.minZone, rowC.width)
                                readonly property real shift: BL.pinShift(root.cur, root.widthOf, root.gapC)
                                width: sideW * 2 + midW + Math.abs(shift) * 2 + root.sp.clear * 2 + root.sp.edge * 2 + root.earR * 2 + root.zonePad * 2
                                height: root.barH

                                // the body: flared corners hanging from the edge (Notch), a rounded pill (Island) or a strip along the edge (Rail)
                                Rectangle {
                                    visible: root.isl || (root.rail && root.cur.rstyle !== "bare" && root.cur.rstyle !== "split")
                                    anchors.fill: parent
                                    radius: (root.rail && (root.cur.rstyle === "pill" || root.cur.rstyle === "split")) ? root.barH / 2 : root.cornR
                                    color: root.barFill
                                    border.width: root.pal.calm ? 0 : 1
                                    border.color: root.pal.line
                                }
                                Shape {
                                    visible: !root.isl && !root.rail
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true
                                    ShapePath {
                                        fillColor: root.barFill
                                        strokeColor: root.pal.line
                                        strokeWidth: 1
                                        startX: 0; startY: 0
                                        PathArc { x: root.earR; y: root.earR; radiusX: root.earR; radiusY: root.earR; direction: PathArc.Clockwise }
                                        PathLine { x: root.earR; y: barBody.height - root.cornR }
                                        PathArc { x: root.earR + root.cornR; y: barBody.height; radiusX: root.cornR; radiusY: root.cornR; direction: PathArc.Counterclockwise }
                                        PathLine { x: barBody.width - root.earR - root.cornR; y: barBody.height }
                                        PathArc { x: barBody.width - root.earR; y: barBody.height - root.cornR; radiusX: root.cornR; radiusY: root.cornR; direction: PathArc.Counterclockwise }
                                        PathLine { x: barBody.width - root.earR; y: root.earR }
                                        PathArc { x: barBody.width; y: 0; radiusX: root.earR; radiusY: root.earR; direction: PathArc.Clockwise }
                                        PathLine { x: 0; y: 0 }
                                    }
                                }

                                // Split rail: one floating pill behind each of the three places, with air inside so nothing touches its rounded end
                                Repeater {
                                    model: root.splitRail ? [zoneL, zoneC, zoneR] : []
                                    delegate: Rectangle {
                                        required property var modelData
                                        x: modelData.x - root.pillEnd
                                        width: modelData.width + root.pillEnd * 2
                                        height: barBody.height
                                        radius: height / 2
                                        color: root.barFill
                                        border.width: root.pal.calm ? 0 : 1
                                        border.color: root.pal.line
                                    }
                                }

                                // the grid: a line at every cell (8 px), a stronger one at every fourth. Faint at rest, clear while an element is moved or resized
                                Repeater {
                                    model: Math.floor(barBody.width / BL.gridCell) + 1
                                    delegate: Rectangle {
                                        required property int index
                                        x: index * BL.gridCell
                                        y: 2
                                        width: 1 / root.zoom
                                        height: barBody.height - 4
                                        color: root.pal.accent
                                        opacity: (root.aiming || root.resId !== "") ? (index % 4 === 0 ? 0.32 : 0.14) : (index % 4 === 0 ? 0.10 : 0.04)
                                    }
                                }

                                // left: grows from the left end
                                Item {
                                    id: zoneL
                                    x: root.earR + root.sp.edge + root.zonePad
                                    width: Math.max(root.minZone, rowL.width)
                                    height: barBody.height
                                    Rectangle { visible: root.aiming && root.hoverZone === "left"; anchors.fill: parent; anchors.margins: -3; radius: 9; color: Qt.alpha(root.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6) }
                                    BbEmptyZone { bb: root; visible: root.cur.left.length === 0; title: root.nameL }
                                    Row {
                                        id: rowL
                                        height: parent.height
                                        spacing: root.gapL
                                        Repeater {
                                            model: root.cur.left
                                            delegate: BbPlaced { bb: root; required property string modelData; required property int index; wid: modelData; zone: "left"; idx: index }
                                        }
                                    }
                                }
                                // middle: always centred on the screen
                                Item {
                                    id: zoneC
                                    x: Math.round(barBody.width / 2 - width / 2 + barBody.shift)
                                    width: Math.max(root.minZone, rowC.width)
                                    height: barBody.height
                                    Rectangle { visible: root.aiming && root.hoverZone === "center"; anchors.fill: parent; anchors.margins: -3; radius: 9; color: Qt.alpha(root.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6) }
                                    BbEmptyZone { bb: root; visible: root.cur.center.length === 0; title: BL.zoneTitle(root.cur, "center") }
                                    Row {
                                        id: rowC
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        height: parent.height
                                        spacing: root.gapC
                                        Repeater {
                                            model: root.cur.center
                                            delegate: BbPlaced { bb: root; required property string modelData; required property int index; wid: modelData; zone: "center"; idx: index }
                                        }
                                    }
                                }
                                // right: grows from the right end
                                Item {
                                    id: zoneR
                                    x: barBody.width - root.earR - root.sp.edge - root.zonePad - width
                                    width: Math.max(root.minZone, rowR.width)
                                    height: barBody.height
                                    Rectangle { visible: root.aiming && root.hoverZone === "right"; anchors.fill: parent; anchors.margins: -3; radius: 9; color: Qt.alpha(root.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6) }
                                    BbEmptyZone { bb: root; visible: root.cur.right.length === 0; title: root.nameR }
                                    Row {
                                        id: rowR
                                        anchors.right: parent.right
                                        height: parent.height
                                        spacing: root.gapR
                                        Repeater {
                                            model: root.cur.right
                                            delegate: BbPlaced { bb: root; required property string modelData; required property int index; wid: modelData; zone: "right"; idx: index }
                                        }
                                    }
                                }

                                // where the element would land
                                Rectangle {
                                    visible: root.aiming && root.hoverZone !== "" && root.hoverZone !== "tray"
                                    x: root.insX; y: root.barH * 0.12
                                    width: 2; height: root.barH * 0.76; radius: 1
                                    color: root.pal.accent
                                    z: 10
                                }
                            }
                        }


                        // ---- an upright bar (Left / Right): a small screen with the bar on its edge. Every element is drawn as always (its icon, then its
                        // text to the right), the three places are stacked Top / Middle / Bottom, and the drop line is horizontal.
                        Item {
                            id: vStage
                            visible: root.vert
                            anchors.fill: parent

                            Rectangle {
                                id: vScreen
                                anchors.centerIn: parent
                                height: parent.height - 24
                                width: Math.min(parent.width - 40, Math.round(height * 1.7))
                                radius: 10
                                color: Qt.alpha(root.pal.surface, 0.18)
                                border.width: 1
                                border.color: Qt.alpha(root.pal.accent, 0.22)
                            }
                            // the edge the bar sits on
                            Rectangle {
                                width: 2; height: vScreen.height
                                x: root.cur.side === "left" ? vScreen.x : vScreen.x + vScreen.width - 2
                                y: vScreen.y
                                color: Qt.alpha(root.pal.accent, 0.35)
                            }

                            Item {
                                id: vZoom
                                x: root.cur.side === "left" ? vScreen.x + 8 : vScreen.x + vScreen.width - width - 8
                                y: vScreen.y + Math.round((vScreen.height - height) / 2)
                                width: vBody.width * root.zoomV
                                height: vBody.height * root.zoomV

                                Item {
                                    id: vBody
                                    transformOrigin: Item.TopLeft
                                    scale: root.zoomV
                                    readonly property real colW: Math.max(root.minZoneV, colT.width, colM.width, colB.width)     // as wide as the widest element
                                    readonly property real sideH: Math.max(root.minZoneH, colT.height, colB.height)
                                    readonly property real midH: Math.max(root.minZoneH, colM.height)
                                    width: colW + 12
                                    height: sideH * 2 + midH + root.sp.clear * 2 + root.sp.edge * 2

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: root.isl ? Math.min(root.cornR, 20) : Math.min(root.cornR, 14)
                                        color: root.barFill
                                        border.width: root.pal.calm ? 0 : 1
                                        border.color: root.pal.line
                                    }

                                    // the grid, as on the flat bar (horizontal lines, one at every cell)
                                    Repeater {
                                        model: Math.floor(vBody.height / BL.gridCell) + 1
                                        delegate: Rectangle {
                                            required property int index
                                            x: 2
                                            y: index * BL.gridCell
                                            width: vBody.width - 4
                                            height: 1 / root.zoomV
                                            color: root.pal.accent
                                            opacity: (root.aiming || root.resId !== "") ? (index % 4 === 0 ? 0.32 : 0.14) : (index % 4 === 0 ? 0.10 : 0.04)
                                        }
                                    }

                                    // top: grows down from the top end
                                    Item {
                                        id: zoneT
                                        x: 6; y: root.sp.edge
                                        width: vBody.colW
                                        height: Math.max(root.minZoneH, colT.height)
                                        Rectangle { visible: root.aiming && root.hoverZone === "left"; anchors.fill: parent; anchors.margins: -3; radius: 9; color: Qt.alpha(root.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6) }
                                        BbEmptyZone { bb: root; visible: root.cur.left.length === 0; title: root.nameL }
                                        Column {
                                            id: colT
                                            spacing: root.gapL
                                            Repeater {
                                                model: root.cur.left
                                                delegate: BbPlaced { bb: root; required property string modelData; required property int index; wid: modelData; zone: "left"; idx: index }
                                            }
                                        }
                                    }
                                    // middle: always centred on the screen's height
                                    Item {
                                        id: zoneM
                                        x: 6
                                        y: Math.round(vBody.height / 2 - height / 2)
                                        width: vBody.colW
                                        height: Math.max(root.minZoneH, colM.height)
                                        Rectangle { visible: root.aiming && root.hoverZone === "center"; anchors.fill: parent; anchors.margins: -3; radius: 9; color: Qt.alpha(root.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6) }
                                        BbEmptyZone { bb: root; visible: root.cur.center.length === 0; title: BL.zoneTitle(root.cur, "center") }
                                        Column {
                                            id: colM
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: root.gapC
                                            Repeater {
                                                model: root.cur.center
                                                delegate: BbPlaced { bb: root; required property string modelData; required property int index; wid: modelData; zone: "center"; idx: index }
                                            }
                                        }
                                    }
                                    // bottom: grows up from the bottom end
                                    Item {
                                        id: zoneB
                                        x: 6
                                        y: vBody.height - root.sp.edge - height
                                        width: vBody.colW
                                        height: Math.max(root.minZoneH, colB.height)
                                        Rectangle { visible: root.aiming && root.hoverZone === "right"; anchors.fill: parent; anchors.margins: -3; radius: 9; color: Qt.alpha(root.pal.accent, 0.12); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6) }
                                        BbEmptyZone { bb: root; visible: root.cur.right.length === 0; title: root.nameR }
                                        Column {
                                            id: colB
                                            anchors.bottom: parent.bottom
                                            spacing: root.gapR
                                            Repeater {
                                                model: root.cur.right
                                                delegate: BbPlaced { bb: root; required property string modelData; required property int index; wid: modelData; zone: "right"; idx: index }
                                            }
                                        }
                                    }

                                    // where the element would land (a line across the column)
                                    Rectangle {
                                        visible: root.vert && root.aiming && root.hoverZone !== "" && root.hoverZone !== "tray"
                                        x: 6; y: root.insX
                                        width: vBody.colW; height: 2; radius: 1
                                        color: root.pal.accent
                                        z: 10
                                    }
                                }
                            }

                            // what each place is called, written on the screen side of the bar (to its right on a Left bar)
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                visible: root.aiming
                                text: root.nameL
                                x: root.cur.side === "left" ? vZoom.x + vZoom.width + 12 : vZoom.x - 12 - width
                                y: vZoom.y + (zoneT.y + 6) * root.zoomV
                                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12
                            }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                visible: root.aiming
                                text: BL.zoneTitle(root.cur, "center")
                                x: root.cur.side === "left" ? vZoom.x + vZoom.width + 12 : vZoom.x - 12 - width
                                y: vZoom.y + (zoneM.y + zoneM.height / 2) * root.zoomV - height / 2
                                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12
                            }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                visible: root.aiming
                                text: root.nameR
                                x: root.cur.side === "left" ? vZoom.x + vZoom.width + 12 : vZoom.x - 12 - width
                                y: vZoom.y + (zoneB.y + zoneB.height - 6) * root.zoomV - height
                                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12
                            }
                            // the exact middle of the screen's height, while an element is carried
                            Rectangle {
                                visible: root.aiming
                                x: vScreen.x; y: vScreen.y + Math.round(vScreen.height / 2) - 0.5
                                width: vScreen.width; height: 1
                                color: Qt.alpha(root.pal.accent, 0.4)
                            }
                        }

                        // the exact centre of the screen
                        Rectangle {
                            visible: root.aiming && !root.vert
                            x: Math.round(stage.width / 2) - 0.5
                            y: 0
                            width: 1; height: stage.height
                            color: Qt.alpha(root.pal.accent, 0.4)
                        }

                        // an element is picked in the ready row: the pointer shows where it would land, a click puts it there (right click lets go)
                        MouseArea {
                            anchors.fill: parent
                            z: 30
                            enabled: root.armed !== ""
                            visible: enabled
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.CrossCursor
                            onPressed: root.menuOpen = ""
                            onPositionChanged: m => { var p = mapToItem(root, m.x, m.y); root.aimAt(p.x, p.y) }
                            onExited: root.hoverZone = ""
                            onClicked: m => { if (m.button === Qt.RightButton) root.armed = ""; else root.placeArmed() }
                        }
                    }


                    BbToolbar { bb: root; Layout.fillWidth: true; onSearch: palette.open(); onCheck: root.fineSec = (root.fineSec === "check" ? "" : "check") }

                    // ---- 4. ready to place: every element as it will look on the bar. Click one, then click a spot on the grid (or drag it there).
                    Rectangle {
                        id: wTray
                        Layout.fillWidth: true
                        implicitHeight: readyFlow.implicitHeight + 24
                        radius: root.pal.rLg
                        readonly property bool hot: root.dragId !== "" && root.hoverZone === "tray" && root.dragFrom !== "tray"
                        color: hot ? Qt.alpha(root.pal.accent, 0.12) : Qt.alpha(root.pal.surface, 0.4)
                        border.width: 1
                        border.color: hot ? Qt.alpha(root.pal.accent, 0.9) : root.pal.line
                        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        Behavior on border.color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        Flow {
                            id: readyFlow
                            x: 12; y: 12
                            width: parent.width - 24
                            spacing: 8
                            Repeater {
                                model: root.open ? root.tileIds : []
                                delegate: BbChip { bb: root; required property string modelData; wid: modelData }
                            }
                        }
                    }

                    // ---- what the element under the pointer does (nothing at rest); while one is carried: how the sides would come out
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        elide: Text.ElideRight
                        text: root.dragId !== "" ? root.dropText() : (root.flash !== "" ? root.flash : root.hint)
                        color: (root.dragId !== "" || root.flash !== "") ? root.pal.accent : root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tCap
                    }
                }

            }
        }

        UndoBar { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 } width: Math.min(300, parent.width - 24); z: 30; pal: root.pal; pending: pend }

        // a few stars flying over everything on the card (Settings > Look > Moving stars)
        BarStars { z: 20; anchors.fill: parent; anchors.margins: 14; pal: root.pal; count: 10; loopMs: 140000; sizeScale: 1.4; active: root.open; visible: root.open && root.movingStars }
    }

    // the fine-tune panel of the picked section (its own panel beside the card)
    Item {
        id: fineWrap
        readonly property real panelW: 380
        property real shownP: root.fineOpen ? 1 : 0
        readonly property real prog: shownP
        Behavior on shownP { NumberAnimation { duration: root.fineOpen ? root.pal.dSlow : root.pal.dClose; easing.type: Easing.BezierSpline; easing.bezierCurve: root.fineOpen ? root.pal.curve : root.pal.curveClose } }
        // its own panel beside the card: the preview is never made smaller (see cardShift)
        x: Math.min(card.x + card.width + root.sideGap, root.width - root.sideEdge - panelW)
        y: card.y
        width: panelW
        height: card.height
        visible: shownP > 0.002
        opacity: shownP
        transform: Translate { x: (1 - fineWrap.shownP) * (fineWrap.panelW * 0.55) }

        Glass {
            x: 0; width: fineWrap.panelW; height: parent.height
            pal: root.pal
            radius: root.pal.rXl
            opacityBody: root.pal.solid ? 1 : root.pal.glassSolid - 0.04
            MouseArea { anchors.fill: parent; onPressed: m => { root.forceActiveFocus(); m.accepted = true } }       // swallow clicks

            Flickable {
                id: fineFlick
                anchors.fill: parent
                anchors.margins: 18
                contentWidth: width
                contentHeight: fineCol.implicitHeight
                clip: true
                RubberBand { pal: root.pal }
                flickableDirection: Flickable.VerticalFlick
                interactive: contentHeight > height && root.dragId === ""

                Column {
                    id: fineCol
                    width: fineFlick.width
                    spacing: 4

                    Column {
                        visible: root.fineSec === "bar"; width: parent.width; spacing: 8
                        ChipRow { drop: true; width: parent.width; pal: root.pal; label: "Style"; labelWidth: 110
                            options: [["notch", "Notch"], ["island", "Island"], ["rail", "Rail"]]
                            current: root.cur.shape; onPicked: id => root.edited(BL.setShape(root.cur, id)) }
                        ChipRow { drop: true; width: parent.width; pal: root.pal; label: "Edge"; labelWidth: 110
                            options: [["top", "Top"], ["bottom", "Bottom"], ["left", "Left"], ["right", "Right"]]
                            current: root.cur.side; onPicked: id => root.edited(BL.setSide(root.cur, id)) }
                        ChipRow { drop: true; visible: root.rail; width: parent.width; pal: root.pal; label: "Rail look"; labelWidth: 110
                            options: [["capsules", "Capsules"], ["pill", "Pill"], ["bare", "Bare"], ["split", "Split"]]
                            current: root.cur.rstyle; onPicked: id => root.edited(BL.setRStyle(root.cur, id)) }
                        ChipRow { drop: true; width: parent.width; pal: root.pal; label: "Special workspaces"; labelWidth: 110
                            options: [["bar", "Beside"], ["over", "Over workspaces"]]
                            current: root.cur.spMode === "over" ? "over" : "bar"; onPicked: id => root.edited(BL.setSpMode(root.cur, id)) }
                        ChipRow { drop: true; width: parent.width; pal: root.pal; label: "Clock"; labelWidth: 110
                            options: [["on", "Dead centre"], ["off", "With the middle"]]
                            current: root.cur.centerClock ? "on" : "off"; onPicked: id => root.edited(BL.setFlag(root.cur, "centerClock", id === "on")) }
                        ChipRow { drop: true; width: parent.width; pal: root.pal; label: "Icons"; labelWidth: 110
                            options: [["solid", "Solid"], ["classic", "Classic"]]
                            current: root.cur.icons; onPicked: id => root.edited(BL.setFlag(root.cur, "icons", id)) }
                        ChipRow { drop: true; width: parent.width; pal: root.pal; label: "Bluetooth in status"; labelWidth: 110
                            options: [["show", "Show"], ["hide", "Hide"]]
                            current: root.cur.statusBt === "hide" ? "hide" : "show"; onPicked: id => root.edited(BL.setStatusBt(root.cur, id)) }
                    }
                    Column { visible: root.fineSec === "spacing"; width: parent.width; spacing: 4
                    // spacing
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: root.pal.cap("SPACING"); color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; font.letterSpacing: root.pal.calm ? 0.2 : 0.8; bottomPadding: 2 }
                    BbRow { bb: root; labelW: 100; label: "From the edge"; BbNumBox { bb: root; value: root.cur.edge; shown: root.sp.edge; maxV: BL.padMax.edge; onCommit: v => root.edited(BL.setNum(root.cur, "edge", v)) } }
                    BbRow { bb: root; labelW: 100; label: "Between"; BbNumBox { bb: root; value: root.cur.gap; shown: root.sp.gap; maxV: BL.padMax.gap; onCommit: v => root.edited(BL.setNum(root.cur, "gap", v)) } }
                    BbRow { bb: root; labelW: 100; label: "Centre gap"; BbNumBox { bb: root; value: root.cur.clear; shown: root.sp.clear; maxV: BL.padMax.clear; onCommit: v => root.edited(BL.setNum(root.cur, "clear", v)) } }
                    BbRow {
                        visible: root.rail && root.cur.rstyle === "split" && root.cur.islands === true
                        bb: root; labelW: 100; label: "Joined"
                        Toggle { pal: root.pal; on: root.cur.joined === true; onToggled: root.edited(BL.setJoined(root.cur, root.cur.joined !== true)) }
                    }
                    BbRow {
                        visible: root.rail && root.cur.rstyle === "split"
                        bb: root; labelW: 100; label: "Islands"
                        Toggle { pal: root.pal; on: root.cur.islands === true; onToggled: root.edited(BL.setIslands(root.cur, root.cur.islands !== true)) }
                    }
                    BbRow {
                        visible: root.rail && root.cur.rstyle === "capsules"
                        bb: root; labelW: 100; label: "Capsules"
                        Toggle { pal: root.pal; on: root.cur.caps; onToggled: root.edited(BL.setCaps(root.cur, !root.cur.caps)) }
                    }
                    Item { width: 1; height: 8 }

                    }
                    Column { visible: root.fineSec === "balance"; width: parent.width; spacing: 4
                    // balance: the sizes of the three places and what would even the sides out
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: root.pal.cap("BALANCE"); color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; font.letterSpacing: root.pal.calm ? 0.2 : 0.8; bottomPadding: 2 }
                    Row {
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: [{ t: root.nameL, v: root.wLeft }, { t: "Middle", v: root.wMid }, { t: root.nameR, v: root.wRight }]
                            delegate: Rectangle {
                                required property var modelData
                                width: (fineCol.width - 16) / 3
                                height: 50
                                radius: root.pal.rSm
                                color: root.pal.fill
                                border.width: 1
                                border.color: root.pal.lineSoft
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.horizontalCenter: parent.horizontalCenter; text: modelData.t; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap }
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.horizontalCenter: parent.horizontalCenter; text: root.px(modelData.v); color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium }
                                }
                            }
                        }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        width: parent.width
                        wrapMode: Text.WordWrap
                        lineHeight: 1.1
                        color: Math.abs(root.diffLR) <= 6 ? root.pal.accent : root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tCap
                        text: Math.abs(root.diffLR) <= 6 ? "Both sides match"
                              : (root.diffLR > 0 ? root.nameL : root.nameR) + " is " + Math.round(Math.abs(root.diffLR)) + " px " + root.longWord
                    }
                    Chip {
                        visible: root.tip !== null
                        pal: root.pal
                        implicitHeight: 28
                        label: "Move " + (root.tip !== null ? BL.shortOf(root.tip.id) : "")
                        on: true
                        onClicked: root.edited(root.tip.layout)
                    }
                    Item { width: 1; height: 8 }

                    }
                    Column { visible: root.fineSec === "element"; width: parent.width; spacing: 4
                    // the picked element: its room, per side
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: root.sel === ""; width: parent.width; wrapMode: Text.WordWrap; text: "Click an element on the grid, or press Tab to step through them."; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: root.sel !== ""; text: root.sel !== "" ? root.pal.cap(BL.nameOf(root.sel).toUpperCase()) : ""; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; font.letterSpacing: root.pal.calm ? 0.2 : 0.8; bottomPadding: 2; elide: Text.ElideRight; width: parent.width }
                    BbRow {
                        visible: root.sel !== ""
                        bb: root; labelW: 100
                        label: root.sel !== "" && BL.growsItself(root.sel) ? "Longer by" : "Room each side"
                        BbNumBox {
                            bb: root
                            value: root.sel !== "" ? BL.roomOf(root.cur, root.sel) : 0
                            shown: 0
                            autoWord: "none"
                            maxV: root.sel !== "" ? BL.roomMax(root.sel) : BL.widgetPadMax
                            onCommit: v => root.edited(BL.setRoom(root.cur, root.sel, BL.snapPad(v === null ? 0 : v, BL.roomMax(root.sel))))
                        }
                    }
                    Chip { visible: root.sel !== ""; pal: root.pal; implicitHeight: 28; label: "Take off"; onClicked: root.takeOff(root.sel) }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: root.sel !== ""; width: parent.width; wrapMode: Text.WordWrap; topPadding: 6; text: "Arrows move it, Shift + arrows or the wheel change its room, Ctrl+D adds another, Delete takes it off."; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap }
                    Item { visible: root.sel !== ""; width: 1; height: 8 }

                    }
                    BbDoctor { visible: root.fineSec === "check"; width: parent.width; bb: root }
                    BbLayouts { visible: root.fineSec === "layouts"; width: parent.width; bb: root }
                    BbAi { visible: root.fineSec === "ai"; width: parent.width; bb: root }
                    Column { visible: root.fineSec === "border"; width: parent.width; spacing: 4
                    // the border around the screen
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: root.pal.cap("SCREEN BORDER"); color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; font.letterSpacing: root.pal.calm ? 0.2 : 0.8; bottomPadding: 2 }
                    BbRow { bb: root; labelW: 100; label: "Border"; Toggle { pal: root.pal; on: root.frameOn; onToggled: root.frameEdited("opt:frame", !root.frameOn) } }
                    BbRow { visible: root.frameOn; bb: root; labelW: 100; label: "Thickness"; BbNumBox { bb: root; value: root.frameW; shown: root.frameW; maxV: 28; onCommit: v => root.frameEdited("opt:frameW", v === null ? 12 : Math.max(4, v)) } }
                    BbRow { visible: root.frameOn; bb: root; labelW: 100; label: "Inner corners"; BbNumBox { bb: root; value: root.frameR; shown: root.frameR; maxV: 40; onCommit: v => root.frameEdited("opt:frameR", v === null ? 22 : v) } }
                    }
                }
            }
        }
    }

    BbPalette { id: palette; bb: root; anchors.fill: parent; z: 90 }

    // the element in the hand: the same icon the ready row and the bar show
    Rectangle {
        id: ghost
        visible: root.dragId !== ""
        z: 100
        readonly property real k: Math.min(1, 96 / Math.max(1, gm.width))
        width: Math.max(56, Math.round(gm.width * k) + 28)
        height: 46
        radius: 12
        x: root.dragX - width / 2
        y: root.dragY - height / 2
        scale: 1.07
        color: Qt.alpha(root.pal.surfaceHi, 0.98)
        border.width: 1.5
        border.color: root.pal.accent
        DragLift { pal: root.pal; up: root.dragId !== ""; radius: parent.radius }
        BbMock { id: gm; bb: root; wid: root.dragId; flat: true; anchors.centerIn: parent; scale: ghost.k }
    }
}
