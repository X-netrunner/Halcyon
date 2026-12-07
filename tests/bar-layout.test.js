// The bar builder's data (quickshell/island/BarLayout.js): node tests/bar-layout.test.js
// BarLayout.js is a QML library (".pragma library"), plain JS otherwise, so it loads here with the pragma line removed.
const fs = require("fs"), path = require("path"), vm = require("vm")
const file = path.join(__dirname, "..", "quickshell", "island", "BarLayout.js")
const src = fs.readFileSync(file, "utf8").replace(/^\.pragma library.*$/m, "")
const ctx = {}
vm.createContext(ctx)
vm.runInContext(src + "\nthis.BL = { resolve, normalize, defaults, setShape, setSide, setCaps, setNum, setPad, place, add, remove, hop, isVert, zoneTitle, sides, shapes, bestMove, zoneWidth, railMetrics, setRStyle, setSpMode, snapPad, padCells, padOf, gridCell, padStep, widgetPadMax, nameOf, shortOf, baseOf, parseKey, newKey, insert, count, hasId, keys, placed, detach, setStretch, stretchOf, roomOf, setRoom, spareOf, growsItself, roomMax, stretchMax, build, copy }", ctx)
const BL = ctx.BL

let bad = 0
const eq = (a, b, msg) => { if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; console.log("FAIL " + msg + "\n  got  " + JSON.stringify(a) + "\n  want " + JSON.stringify(b)) } }

// layouts saved before the side bar existed keep working: top edge, capsules on
const old = { left: ["workspaces"], center: ["clock"], right: ["status"], shape: "island", edge: 10, gap: null, clear: null, pads: {} }
const n = BL.normalize(old)
eq(n.side, "top", "an old layout is a top bar")
eq(n.shape, "island", "an old layout keeps its shape")
eq(n.caps, true, "capsules default on")
eq(n.edge, 10, "an old layout keeps its padding")

// nothing / junk -> the default layout
eq(BL.normalize(null).side, "top", "null -> default, top")
eq(BL.normalize("x").shape, "notch", "junk -> default, notch")

// side and shape are validated
eq(BL.normalize({ left: [], center: [], right: [], side: "diagonal" }).side, "top", "unknown side -> top")
eq(BL.normalize({ left: [], center: [], right: [], shape: "blob" }).shape, "notch", "unknown shape -> notch")
for (const s of BL.sides) eq(BL.normalize({ left: [], center: [], right: [], side: s }).side, s, "side " + s + " is kept")
eq(BL.normalize({ left: [], center: [], right: [], shape: "rail" }).shape, "rail", "rail is a shape")
eq(BL.normalize({ left: [], center: [], right: [], caps: false }).caps, false, "caps false is kept")

// every editing function carries the side and caps over (they used to be dropped by build())
let l = BL.normalize({ left: ["workspaces", "clock"], center: ["music"], right: ["status"], shape: "rail", side: "left", caps: false })
for (const [name, o] of Object.entries({
  place: BL.place(l, "clock", "right", 0), add: BL.add(l, "date", "center"), remove: BL.remove(l, "clock"),
  hop: BL.hop(l, "left", 0, 1), setNum: BL.setNum(l, "gap", 9), setPad: BL.setPad(l, "clock", 4), setShape: BL.setShape(l, "island")
})) {
  eq(o.side, "left", name + " keeps the side")
  eq(o.caps, false, name + " keeps caps")
}
eq(BL.setShape(l, "island").shape, "island", "setShape changes the shape")
eq(BL.setSide(l, "bottom").side, "bottom", "setSide changes the side")
eq(BL.setSide(l, "bottom").shape, "rail", "setSide keeps the shape")
eq(BL.setSide(l, "nope").side, "top", "setSide with junk -> top")
eq(BL.setCaps(l, true).caps, true, "setCaps on")
eq(BL.setCaps(BL.setCaps(l, true), false).caps, false, "setCaps off")
eq(BL.setSide(l, "right").left, l.left, "setSide keeps the widgets")

// names of the places
eq(BL.isVert("left"), true, "left is vertical"); eq(BL.isVert("right"), true, "right is vertical")
eq(BL.isVert("top"), false, "top is horizontal"); eq(BL.isVert("bottom"), false, "bottom is horizontal"); eq(BL.isVert(undefined), false, "undefined is horizontal")
eq([BL.zoneTitle({ side: "top" }, "left"), BL.zoneTitle({ side: "top" }, "center"), BL.zoneTitle({ side: "top" }, "right")], ["Left", "Middle", "Right"], "horizontal titles")
eq([BL.zoneTitle({ side: "left" }, "left"), BL.zoneTitle({ side: "right" }, "center"), BL.zoneTitle({ side: "left" }, "right")], ["Top", "Middle", "Bottom"], "vertical titles")

// the default layout is a top notch
const d = BL.defaults()
eq([d.shape, d.side, d.caps], ["notch", "top", true], "defaults")

// the rail's numbers: the capsule plus its two gutters is the rail; every size grows with the bar size; the focused dot is the tallest
for (const h of [26, 32, 40]) {
  const m = BL.railMetrics(h)
  eq(m.capW + 2 * m.gutter, m.thick, "rail: capsule + gutters = thickness (barH " + h + ")")
  eq(m.icoCell > m.ico && m.dotOnH > m.dotOcc && m.dotOcc > m.dotOff, true, "rail: icon cell and dot sizes are ordered (barH " + h + ")")
  eq(m.clockPx * 2 + m.ico + 8 < 400, true, "rail: clock stays small (barH " + h + ")")
  eq(m.dotOnW <= m.capW - 16, true, "rail: the focused dot fits the capsule (barH " + h + ")")
}
eq(BL.railMetrics(32).thick, 48, "rail: 48 px at the normal bar size")
eq(BL.railMetrics(32).capW, 40, "rail: a 40 px capsule at the normal bar size, like Caelestia's")

if (bad) { console.log(bad + " failed"); process.exit(1) }
console.log("bar-layout: ok")

// the grid: a dragged room snaps to whole cells (4 px a side = 8 px along the bar) and stays in range
eq(BL.snapPad(0), 0, "snapPad: none stays none")
eq(BL.snapPad(5), 4, "snapPad: 5 snaps down to 4")
eq(BL.snapPad(6), 8, "snapPad: 6 snaps up to 8")
eq(BL.snapPad(-30), 0, "snapPad: never negative")
eq(BL.snapPad(9999), BL.widgetPadMax, "snapPad: capped at the widget maximum")
eq(BL.snapPad("x"), 0, "snapPad: junk is none")
{
    const l = BL.setPad(BL.defaults(), "clock", 12)
    eq(BL.padOf(l, "clock"), 12, "a pad is kept")
    eq(BL.padCells(l, "clock"), 3, "12 px a side is 3 cells (24 px along the bar)")
    eq(BL.padCells(l, "date"), 0, "no pad is 0 cells")
    eq(BL.padOf(BL.setPad(l, "clock", 0), "clock"), 0, "shrinking back to none removes the pad")
}

if (bad) { console.log(bad + " failed"); process.exit(1) }
console.log("bar-layout grid: ok")


// ---------------------------------------------------------------- duplicates: every placed element is an instance key (id, id#2, id#3 ...)
eq(BL.baseOf("clock#2"), "clock", "baseOf cuts the copy number")
eq(BL.baseOf("clock"), "clock", "baseOf of a plain id")
eq(BL.parseKey("clock#3"), { id: "clock", n: 3 }, "parseKey reads a copy number")
eq(BL.parseKey("clock"), { id: "clock", n: 1 }, "parseKey: a plain id is copy 1")
eq(BL.parseKey("nope#2"), null, "parseKey: an unknown catalog id is rejected")
eq(BL.parseKey("clock#0"), null, "parseKey: copy 0 is rejected")
eq(BL.parseKey("clock#x"), null, "parseKey: junk after # is rejected")
eq(BL.parseKey("../clock"), null, "parseKey: junk is rejected")
{
    // old layouts (no #) pass through unchanged
    const oldL = { left: ["workspaces", "specials"], center: ["music", "clock"], right: ["bgapps", "status"], shape: "notch", side: "top", pads: { clock: 8 } }
    const n2 = BL.normalize(oldL)
    eq([n2.left, n2.center, n2.right], [oldL.left, oldL.center, oldL.right], "an old layout keeps every list")
    eq(n2.pads, { clock: 8 }, "an old layout keeps its padding")
    eq(n2.stretch, {}, "an old layout has no stretch")
    // saved twice before? the second becomes the next copy instead of being dropped
    const dup = BL.normalize({ left: ["clock", "clock", "date"], center: [], right: ["clock#2"] })
    eq(dup.left, ["clock", "clock#3", "date"], "a repeated key gets the next free copy number")
    eq(dup.right, ["clock#2"], "a saved copy keeps its key")
    // unknown ids are dropped, also behind a #
    eq(BL.normalize({ left: ["bogus", "bogus#2", "clock#2", "clock#junk"], center: [], right: [] }).left, ["clock#2"], "unknown catalog ids are dropped")
    eq(BL.normalize({ left: ["clock#1"], center: [], right: [] }).left, ["clock"], "clock#1 is the plain clock")
    // room of keys that are not on the bar is not kept
    eq(BL.normalize({ left: ["clock"], center: [], right: [], pads: { clock: 8, "clock#2": 12, date: 4 } }).pads, { clock: 8 }, "pads of elements that are not on the bar are dropped")
}
{
    let l = BL.defaults()
    eq(BL.newKey(l, "clock"), "clock#2", "newKey: the clock is already on the bar")
    eq(BL.newKey(l, "date"), "date", "newKey: a fresh element takes the plain id")
    l = BL.insert(l, "clock", "right", 0)
    eq(l.right[0], "clock#2", "insert puts a new copy at the position")
    eq(BL.count(l, "clock"), 2, "count: two clocks")
    l = BL.insert(l, "clock", "left", 1)
    eq(BL.keys(l).filter(k => BL.baseOf(k) === "clock").sort(), ["clock", "clock#2", "clock#3"], "three clocks, three keys")
    eq(new Set(BL.keys(l)).size, BL.keys(l).length, "every key is unique")
    // removing the middle copy frees its key again
    l = BL.remove(l, "clock#2")
    eq(BL.newKey(l, "clock"), "clock#2", "a freed copy number is used again")
    eq(BL.placed(l, "clock"), true, "the other copies stay")
    eq(BL.hasId(l, "clock"), true, "hasId")
    eq(BL.hasId(BL.remove(BL.remove(l, "clock"), "clock#3"), "clock"), false, "hasId is false when every copy is gone")
    eq(BL.insert(l, "bogus", "left", 0), l, "insert ignores an unknown element")
    eq(BL.nameOf("clock#2"), "Clock", "names ignore the copy number")
    eq(BL.shortOf("music#4"), "Music", "short names ignore the copy number")
}
{
    // the same element twice in one zone, move one: the other stays
    let l = BL.normalize({ left: ["clock", "clock#2", "date"], center: [], right: [] })
    l = BL.place(l, "clock#2", "right", 0)
    eq([l.left, l.right], [["clock", "date"], ["clock#2"]], "moving one copy leaves the other")
    l = BL.hop(BL.normalize({ left: ["clock", "clock#2"], center: [], right: [] }), "left", 1, 1)
    eq([l.left, l.center], [["clock"], ["clock#2"]], "hop moves one copy")
    // moving keeps the element's room
    let m = BL.setPad(BL.normalize({ left: ["clock"], center: [], right: [] }), "clock", 12)
    m = BL.place(m, "clock", "right", 0)
    eq(BL.padOf(m, "clock"), 12, "moving an element keeps its room")
    // taking it off forgets it
    eq(BL.padOf(BL.remove(m, "clock"), "clock"), 0, "taking an element off forgets its room")
    eq(BL.padOf(BL.remove(BL.insert(BL.defaults(), "clock", "left", 0) , "clock#2"), "clock#2"), 0, "a removed copy leaves no room behind")
    // every edit keeps stretch too
    let s = BL.setStretch(BL.normalize({ left: [], center: ["music"], right: [] }), "music", 16)
    for (const [name, o] of Object.entries({ place: BL.place(s, "music", "left", 0), setPad: BL.setPad(s, "music", 4), setNum: BL.setNum(s, "gap", 3), setShape: BL.setShape(s, "island"), setSide: BL.setSide(s, "left"), setCaps: BL.setCaps(s, false), setRStyle: BL.setRStyle(s, "pill"), setSpMode: BL.setSpMode(s, "over"), copy: BL.copy(s) }))
        eq(BL.stretchOf(o, "music"), 16, name + " keeps the stretch")
}

// ---------------------------------------------------------------- room (the pull handles) and the visualizer's stretch
{
    let l = BL.normalize({ left: ["clock", "clock#2"], center: ["music", "music#2"], right: [] })
    eq(BL.growsItself("music#2"), true, "the visualizer grows itself")
    eq(BL.growsItself("clock"), false, "the clock gains space around it")
    // every copy has its own room
    l = BL.setRoom(l, "clock", 8)
    l = BL.setRoom(l, "clock#2", 16)
    eq([BL.roomOf(l, "clock"), BL.roomOf(l, "clock#2")], [8, 16], "room is kept per copy")
    eq([BL.padCells(l, "clock"), BL.padCells(l, "clock#2")], [2, 4], "room is counted in cells per copy")
    // the visualizer's room is stretch, not padding
    l = BL.setRoom(l, "music", 12)
    eq([BL.stretchOf(l, "music"), BL.padOf(l, "music"), BL.roomOf(l, "music"), BL.spareOf(l, "music")], [12, 0, 12, 12], "the visualizer's room is its stretch")
    eq(BL.padCells(l, "music"), 3, "the visualizer's cells come from its stretch")
    eq(BL.stretchOf(l, "music#2"), 0, "another copy is not stretched")
    // contracting goes back to the natural size
    l = BL.setRoom(l, "music", 0)
    eq([BL.stretchOf(l, "music"), "music" in l.stretch], [0, false], "contracting removes the stretch")
    l = BL.setRoom(l, "clock", 0)
    eq("clock" in l.pads, false, "contracting removes the padding")
    // limits: the visualizer may be pulled much longer than a clock
    eq(BL.snapPad(9999, BL.roomMax("music")), BL.stretchMax, "stretch is capped at its maximum")
    eq(BL.snapPad(9999, BL.roomMax("clock")), BL.widgetPadMax, "padding is capped at the element maximum")
    eq(BL.snapPad(13, BL.roomMax("music")), 12, "stretch snaps to the grid")
    eq(BL.setStretch(l, "music", 9999).stretch.music, BL.stretchMax, "setStretch clamps")
    // stretch survives a save / load round trip, and only counts for the visualizer on the bar
    const st = BL.normalize(JSON.parse(JSON.stringify(BL.setStretch(l, "music#2", 20))))
    eq(BL.stretchOf(st, "music#2"), 20, "stretch round-trips through JSON")
    eq(BL.normalize({ left: ["clock"], center: ["music"], right: [], stretch: { clock: 8, music: 8, "music#2": 8 } }).stretch, { music: 8 }, "stretch is kept only for visualizers that are on the bar")
    // the widths the balance help adds up include the room and the stretch
    const wl = BL.normalize({ left: ["clock", "music"], center: [], right: [], pads: { clock: 4 }, stretch: { music: 8 } })
    eq(BL.zoneWidth(wl, wl.left, () => 50, 10), 50 + 8 + 50 + 16 + 10, "zoneWidth adds room and stretch")
    // old saved padding on a visualizer keeps padding it (not stretching)
    const old2 = BL.normalize({ left: [], center: ["music"], right: [], pads: { music: 8 } })
    eq([BL.padOf(old2, "music"), BL.stretchOf(old2, "music")], [8, 0], "an old padded visualizer stays padded")
}
{
    // the balance suggestion moves one copy and keeps the layout valid
    const l = BL.normalize({ left: ["clock", "clock#2", "date"], center: [], right: ["status"] })
    const mv = BL.bestMove(l, () => 60, 8, 8, 6)
    eq(mv !== null && new Set(BL.keys(mv.layout)).size === BL.keys(mv.layout).length, true, "bestMove keeps every key unique")
    eq(mv !== null && BL.keys(mv.layout).length, 4, "bestMove loses nothing")
}
// every catalog element can be placed and found again
for (const id of ["logo", "workspaces", "specials", "music", "clock", "date", "stats", "status", "wifi", "bluetooth", "battery", "caffeine", "numlock", "focus", "bgapps", "power"]) {
  const l = BL.insert(BL.normalize({ left: [], center: [], right: [] }), id, "center", 0)
  eq(l.center, [id], id + " can be placed")
}

if (bad) { console.log(bad + " failed"); process.exit(1) }
console.log("bar-layout instances, room and stretch: ok")

// one rhythm: every automatic gap on a notch / island is the same number (the room between elements, between the places, around the middle)
for (const h of [26, 32, 40]) for (const sp of [false, true]) {
  const r = BL.resolve(BL.normalize({ left: [], center: [], right: [], shape: "notch" }), h, sp)
  eq([r.gap, r.clear, r.autoMidGap, r.autoRightGap].every(v => v === r.gap), true, "even spacing at " + h + (sp ? " spacious" : ""))
  eq(r.gap >= 8 && r.edge > r.gap && r.inner < r.gap, true, "ends have more air than gaps, the dots inside a widget less (" + h + ")")
}
// what the person typed still wins, everywhere
const typed = BL.resolve(BL.normalize({ left: [], center: [], right: [], shape: "notch", gap: 9, clear: 20, edge: 14 }), 32, false)
eq([typed.gap, typed.clear, typed.edge, typed.inner], [9, 20, 14, 9], "typed gap / clear / edge are used as typed")
console.log(bad ? "bar-layout spacing: FAILED" : "bar-layout spacing: ok")
if (bad) process.exit(1)
