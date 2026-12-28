.pragma library

// The bar builder's data (Settings > Bar style = Custom). One list of elements, three zones, and the rules for editing them.
// The layout is saved in settings.json as opt.barLayout =
//   { left: [ids], center: [ids], right: [ids],
//     shape: "notch" | "island" | "rail", the bar's look: hangs from the edge with flared corners, floats as a rounded pill, or runs the whole
//                                         length of the edge like a side bar (the Caelestia-style rail)
//     side:  "top" | "bottom" | "left" | "right",   which edge of the screen the bar sits on (left / right bars stack their elements top to bottom;
//                                         the three places then read Top / Middle / Bottom, in the same order as Left / Middle / Right)
//     caps:  true | false,                the rail only: every element sits in its own soft capsule (only with rstyle "capsules")
//     rstyle: "capsules" | "pill" | "bare" | "split",   the rail's look: a strip along the whole edge with capsules (the default), one floating
//                                         pill, no background at all (icons only), or three separate floating pills (one per place)
//     statusBt: "show" | "hide",          the Bluetooth icon inside the Status ring / stack (hide = never drawn there)
//     spMode: "bar" | "over",             special workspaces: own icons beside the workspaces, or stacked over them while one is open
//     edge:  px | null,                   padding between the bar's ends and the first / last element   (null = automatic)
//     gap:   px | null,                   space between two elements                                    (null = automatic)
//     clear: px | null,                   space between the left / right elements and the middle        (null = automatic)
//     pads:  { key: px },                 extra space on both sides of one element (per side, a multiple of padStep)
//     stretch: { key: px } }              the music visualizer only: extra length per side, filled with more / wider-spread bars
// Every placed element is an INSTANCE KEY: the catalog id for the first one ("clock"), then "clock#2", "clock#3" ... for more of the
// same element. Layouts saved before duplicates existed have no "#" and keep working unchanged.
// Used by CustomBar.qml (draws it), BarSlot.qml, the bar builder window (BarBuilderWindow.qml) and BarBuilder.qml (the picture in Settings).

var zones = ["left", "center", "right"]
var shapes = ["notch", "island", "rail"]
var railStyles = [
    { id: "capsules", name: "Capsules", hint: "A strip along the whole edge, a soft capsule per group" },
    { id: "pill",     name: "Floating pill", hint: "One detached, fully rounded rail" },
    { id: "bare",     name: "Bare icons", hint: "No background at all, icons only" },
    { id: "split",    name: "Split islands", hint: "Three separate pills: top, middle and bottom" }
]
var sides = ["top", "bottom", "left", "right"]
var padKeys = ["edge", "gap", "clear"]
var padMax = { edge: 80, gap: 60, clear: 120 }
var widgetPadMax = 64
var stretchMax = 160       // the visualizer can grow this much per side (so up to 320 px longer)
// The builder's grid: one cell is 8 px along the bar. An element's room is drawn in whole cells, so dragging its edge snaps: every cell
// of growth is padStep px of extra length on EACH side of the element (pads[key] / stretch[key] is that per-side number).
var gridCell = 8
var padStep = 4
var maxInstances = 99
var offMax = 4000

var catalog = [
    { id: "logo",       name: "Launcher logo",      short: "Logo",       hint: "OS / Distro logo (click = opens launcher)" },
    { id: "workspaces", name: "Workspaces",         short: "Workspaces", hint: "The capsules: the current one big and vivid" },
    { id: "specials",   name: "Special workspaces", short: "Specials",   hint: "Scratch, music, monitor ... icons (only the ones in use)" },
    { id: "music",      name: "Music bars",         short: "Music",      hint: "The visualizer; dots while nothing plays" },
    { id: "clock",      name: "Clock",              short: "Clock",      hint: "Click = drop-down, right click = 12 / 24 h, middle click = seconds" },
    { id: "date",       name: "Date",               short: "Date",       hint: "Day and date" },
    { id: "stats",      name: "CPU · RAM · TEMP",   short: "Stats",      hint: "Live numbers, always visible" },
    { id: "status",     name: "Status ring / stack", short: "Status",     hint: "Wi-Fi, battery and volume/Bluetooth in one capsule" },
    { id: "wifi",       name: "Wi-Fi",              short: "Wi-Fi",      hint: "Look: Settings > Bar style > Wi-Fi look" },
    { id: "bluetooth",  name: "Bluetooth",          short: "BT",         hint: "Follows Settings > Bar style > Bluetooth" },
    { id: "battery",    name: "Battery",            short: "Battery",    hint: "A pill; the percentage is a switch in Bar style" },
    { id: "caffeine",   name: "Caffeine",           short: "Caffeine",   hint: "Shows only while the screen is kept awake" },
    { id: "numlock",    name: "Num Lock",           short: "Num Lock",   hint: "A switch: click to turn Num Lock on or off, lit while it is on" },
    { id: "focus",      name: "Focus timer",        short: "Focus",      hint: "Shows only while a Focus session runs" },
    { id: "bgapps",     name: "Background apps",    short: "Bg apps",    hint: "How many apps are alive in the background (click = list)" },
    { id: "power",      name: "Power button",       short: "Power",      hint: "Quick power button (click = opens session menu)" }
]

// "clock#2" -> "clock"
function baseOf(key) {
    var s = String(key), i = s.indexOf("#")
    return i < 0 ? s : s.substring(0, i)
}
function known(id) {
    for (var i = 0; i < catalog.length; i++) if (catalog[i].id === id) return true
    return false
}
// the instance key of the n-th copy of an element: the first is the plain id
function keyFor(id, n) { return n > 1 ? id + "#" + n : id }
// "clock" -> { id: "clock", n: 1 }, "clock#3" -> { id: "clock", n: 3 }; null when the catalog does not know the id or the number is junk
function parseKey(k) {
    var m = /^([a-z]+)(?:#([0-9]+))?$/.exec(String(k))
    if (!m || !known(m[1])) return null
    var n = m[2] === undefined ? 1 : parseInt(m[2], 10)
    if (!(n >= 1) || n > maxInstances) return null
    return { id: m[1], n: n }
}
function nameOf(key) {
    var id = baseOf(key)
    for (var i = 0; i < catalog.length; i++) if (catalog[i].id === id) return catalog[i].name
    return id
}
function shortOf(key) {
    var id = baseOf(key)
    for (var i = 0; i < catalog.length; i++) if (catalog[i].id === id) return catalog[i].short
    return id
}
function hintOf(key) {
    var id = baseOf(key)
    for (var i = 0; i < catalog.length; i++) if (catalog[i].id === id) return catalog[i].hint
    return ""
}

function defaults(shape) {
    if (shape === "rail") {
        return {
            // Caelestia's order: logo and workspaces at the top, the equaliser in the middle, then (bottom) background apps, the clock, the
            // status capsule (Wi-Fi, Bluetooth, battery, with Caffeine and Num Lock folded in) and the power button
            left: ["logo", "workspaces", "specials"],
            center: ["music"],
            right: ["bgapps", "clock", "status", "power"],
            shape: "rail", side: "left", caps: true, rstyle: "capsules", edge: null, gap: null, clear: null, pads: {}, stretch: {}, rv: 2
        }
    }
    return {
        left: ["workspaces", "specials"],
        center: ["music", "clock"],
        right: ["bgapps", "focus", "caffeine", "status"],
        shape: "notch", side: "top", caps: true, edge: null, gap: null, clear: null, pads: {}, stretch: {}
    }
}

// a left or right bar stacks its elements from the top to the bottom of the screen
function isVert(side) { return side === "left" || side === "right" }

// what the three places are called: Left / Middle / Right on a top or bottom bar, Top / Middle / Bottom on a left or right one
function zoneTitle(l, zone) {
    if (zone === "center") return "Middle"
    var v = isVert(l && l.side)
    return zone === "left" ? (v ? "Top" : "Left") : (v ? "Bottom" : "Right")
}

// px value or null (= automatic)
function num(v, max) {
    if (v === null || v === undefined || v === "") return null
    var n = Math.round(Number(v) * 100) / 100
    if (isNaN(n)) return null
    return Math.max(0, Math.min(max, n))
}

// whatever was saved -> a clean layout: known elements only (the catalog id before any "#" is checked), three arrays.
// An element may be placed more than once; a key that appears twice is given the next free copy number instead of being dropped.
function normalize(l) {
    if (!l || typeof l !== "object") return normalize(defaults())
    var seen = {}
    var out = { left: [], center: [], right: [] }
    // pass 1: every valid key that appears for the first time keeps its own key; a repeat of a key is held back (slot null)
    var held = []
    for (var z = 0; z < zones.length; z++) {
        var a = l[zones[z]]
        if (!a || a.length === undefined) continue
        for (var j = 0; j < a.length; j++) {
            var pk = parseKey(a[j])
            if (!pk) continue
            var key = keyFor(pk.id, pk.n)
            if (!seen[key]) { seen[key] = true; out[zones[z]].push(key) }
            else { out[zones[z]].push(null); held.push({ zone: zones[z], idx: out[zones[z]].length - 1, id: pk.id, n: pk.n }) }
        }
    }
    // pass 2: a repeated key becomes the next free copy of that element (it used to be dropped; now it is a second one)
    for (var h = 0; h < held.length; h++) {
        var hn = 1
        while (hn <= maxInstances && seen[keyFor(held[h].id, hn)]) hn++
        if (hn <= maxInstances) { var hk = keyFor(held[h].id, hn); seen[hk] = true; out[held[h].zone][held[h].idx] = hk }
    }
    for (var zc = 0; zc < zones.length; zc++) {
        var kept = []
        for (var qc = 0; qc < out[zones[zc]].length; qc++) if (out[zones[zc]][qc] !== null) kept.push(out[zones[zc]][qc])
        out[zones[zc]] = kept
    }
    out.shape = shapes.indexOf(l.shape) >= 0 ? l.shape : "notch"
    out.side = sides.indexOf(l.side) >= 0 ? l.side : "top"
    out.rv = Number(l.rv) || 0
    // a rail saved before version 2 gets the Caelestia order once (Caffeine, Num Lock, Wi-Fi, Bluetooth and the battery live inside
    // the status capsule on a rail; any other element it had is kept, in front of the clock). Layouts the builder saves carry rv: 2.
    if (out.shape === "rail" && out.rv < 2) {
        var folded = { caffeine: 1, numlock: 1, wifi: 1, bluetooth: 1, battery: 1 }
        var core = { logo: 1, workspaces: 1, specials: 1, music: 1, bgapps: 1, clock: 1, status: 1, power: 1 }
        var extra = []
        for (var zz = 0; zz < zones.length; zz++)
            for (var q = 0; q < out[zones[zz]].length; q++) {
                var xid = baseOf(out[zones[zz]][q])
                if (!core[xid] && !folded[xid]) extra.push(out[zones[zz]][q])
            }
        out.left = ["logo", "workspaces", "specials"]
        out.center = ["music"]
        out.right = ["bgapps"].concat(extra, ["clock", "status", "power"])
        out.rv = 2
    }
    out.caps = l.caps !== false
    var rs = "capsules"
    for (var ri = 0; ri < railStyles.length; ri++) if (railStyles[ri].id === l.rstyle) rs = l.rstyle
    out.rstyle = rs
    out.spMode = l.spMode === "over" ? "over" : "bar"
    out.statusBt = l.statusBt === "hide" ? "hide" : "show"
    // the split rail's two switches (they used to be dropped here, so turning them on never stuck)
    out.islands = l.islands === true
    out.joined = l.joined === true
    out.centerClock = l.centerClock !== false          // the time stays in the exact middle, whatever is beside it
    out.icons = l.icons === "classic" ? "classic" : "solid"
    out.off = {}                                       // split bar: how far each capsule was slid along the edge (px)
    for (var oz = 0; oz < zones.length; oz++) {
        var ov = Math.round(Number(l.off ? l.off[zones[oz]] : 0))
        out.off[zones[oz]] = isNaN(ov) ? 0 : Math.max(-offMax, Math.min(offMax, ov))
    }
    out.edge = num(l.edge, padMax.edge)
    out.gap = num(l.gap, padMax.gap)
    out.clear = num(l.clear, padMax.clear)
    // per-element room: only for elements that are on the bar (a key that was taken off does not leave a stale number behind)
    out.pads = {}
    out.stretch = {}
    var placedNow = {}
    for (var zp = 0; zp < zones.length; zp++) for (var qp = 0; qp < out[zones[zp]].length; qp++) placedNow[out[zones[zp]][qp]] = true
    if (l.pads && typeof l.pads === "object")
        for (var k in l.pads) {
            var kk = parseKey(k)
            var pv = num(l.pads[k], widgetPadMax)
            if (kk && placedNow[keyFor(kk.id, kk.n)] && pv !== null && pv > 0) out.pads[keyFor(kk.id, kk.n)] = pv
        }
    if (l.stretch && typeof l.stretch === "object")
        for (var sk in l.stretch) {
            var sp = parseKey(sk)
            var sv = num(l.stretch[sk], stretchMax)
            if (sp && sp.id === "music" && placedNow[keyFor(sp.id, sp.n)] && sv !== null && sv > 0) out.stretch[keyFor(sp.id, sp.n)] = sv
        }
    return out
}

// the same layout with other zone lists (everything else is carried over)
function build(l, left, center, right) {
    var pads = {}, st = {}
    for (var k in l.pads) pads[k] = l.pads[k]
    for (var k2 in l.stretch) st[k2] = l.stretch[k2]
    return { left: left, center: center, right: right, shape: l.shape, side: l.side, caps: l.caps, islands: l.islands, joined: l.joined, centerClock: l.centerClock, icons: l.icons, off: l.off, rstyle: l.rstyle, spMode: l.spMode, statusBt: l.statusBt, edge: l.edge, gap: l.gap, clear: l.clear, pads: pads, stretch: st, rv: l.rv }
}

function setShape(l, s) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.shape = shapes.indexOf(s) >= 0 ? s : "notch"
    return o
}

// which edge of the screen the bar sits on
function setSide(l, s) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.side = sides.indexOf(s) >= 0 ? s : "top"
    return o
}

// the rail's capsules behind each element (on / off)
function setCaps(l, on) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.caps = on !== false
    return o
}

// the split rail: a pill per element (islands, Lucid's look, off by default) or one pill per zone
function setIslands(l, on) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.islands = on === true
    return o
}

// joined islands on the split rail: neighbouring pills touch
function setJoined(l, on) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.joined = on === true
    return o
}

// the rail's look: capsules | pill | bare | split
function setRStyle(l, s) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.rstyle = "capsules"
    for (var i = 0; i < railStyles.length; i++) if (railStyles[i].id === s) o.rstyle = s
    return o
}

// where the special workspaces (scratch, music ...) show: "bar" = their own icons next to the workspaces (the old way), "over" = on top of the
// workspaces capsule, and only while a special workspace is open (SUPER+S ...)
function setSpMode(l, m) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.spMode = m === "over" ? "over" : "bar"
    return o
}

// the Bluetooth icon in the status stack: "show" | "hide"
function setStatusBt(l, m) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.statusBt = m === "hide" ? "hide" : "show"
    return o
}

// key: edge | gap | clear ; v: px, or null for automatic
function setNum(l, key, v) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    if (padKeys.indexOf(key) >= 0) o[key] = num(v, padMax[key])
    return o
}

// extra space around one element (0 = none)
function setPad(l, key, v) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    var n = num(v, widgetPadMax)
    if (n === null || n <= 0) delete o.pads[key]; else o.pads[key] = n
    return o
}

// the music visualizer's extra length per side (0 = its natural size)
function setStretch(l, key, v) {
    var o = build(l, l.left.slice(), l.center.slice(), l.right.slice())
    var n = num(v, stretchMax)
    if (n === null || n <= 0) delete o.stretch[key]; else o.stretch[key] = n
    return o
}

function padOf(l, key) { return l.pads && l.pads[key] ? l.pads[key] : 0 }
function stretchOf(l, key) { return l.stretch && l.stretch[key] ? l.stretch[key] : 0 }

// what the pull handles of the builder change: the visualizer grows (more / wider-spread bars), every other element gains space around it
function growsItself(key) { return baseOf(key) === "music" }
function roomOf(l, key) { return growsItself(key) ? stretchOf(l, key) : padOf(l, key) }
function roomMax(key) { return growsItself(key) ? stretchMax : widgetPadMax }
function setRoom(l, key, v) { return growsItself(key) ? setStretch(l, key, v) : setPad(l, key, v) }
// extra length per side the bar adds to an element (its space around it plus, for the visualizer, its stretch)
function spareOf(l, key) { return padOf(l, key) + stretchOf(l, key) }

// a typed or dragged per-side room, snapped to the grid and kept in range (max: the element's own limit, widgetPadMax when left out)
function snapPad(v, max) {
    var n = Math.round(Number(v) / padStep) * padStep
    if (isNaN(n)) return 0
    return Math.max(0, Math.min(max === undefined ? widgetPadMax : max, n))
}

// how many grid cells of extra length an element has (both sides together)
function padCells(l, key) { return Math.round(roomOf(l, key) * 2 / gridCell) }

// the numbers the bar really uses (the saved ones, or the automatic ones for this bar height and spacing)
function resolve(l, barH, spacious) {
    // ONE unit of air for the whole bar: every gap between two elements, between the three places and around the middle is the same
    // number, so nothing sits tighter than its neighbour. The ends get one and a half units, the dots inside a widget a little less.
    var u = Math.max(8, Math.round(barH * (spacious ? 0.7 : 0.5)))
    return {
        edge: l.edge !== null ? l.edge : (l.shape === "rail" ? 8 : Math.round(u * 1.5)),
        gap: l.gap !== null ? l.gap : u,                                       // between two elements
        inner: l.gap !== null ? l.gap : Math.max(5, Math.round(barH * 0.2)),   // between the dots / icons of ONE widget
        clear: l.clear !== null ? l.clear : u,                                 // between the places (start / middle / end)
        autoRightGap: u,
        autoMidGap: u
    }
}

// The rail's numbers. CustomBar.qml, BarSlot.qml and the Bar builder's preview all read them, so the preview and the bar agree.
// Learned from Caelestia's side bar: a 40 px capsule in a slightly wider rail, one calm size for every icon, small tight text,
// roomy capsules (12 px of air inside) and a clear gap between capsules.   (barH = 26 / 32 / 40 for low / normal / high)
function railMetrics(barH) {
    var ico = Math.round(barH * 0.6)
    return {
        thick: barH + 16,                                 // the rail across: the capsule and a gutter on each side
        gutter: 4,                                        // capsule to the rail's edge
        capW: barH + 8,                                   // the capsule across (= thick - 2 * gutter)
        capPad: 12,                                       // air inside a capsule, along a left / right rail
        capPadH: 10,                                      // ... along a top / bottom rail
        gap: Math.max(6, Math.round(barH * 0.25)),        // between two capsules
        dotGap: 6,                                        // between workspace dots
        ico: ico,                                         // every icon of the rail except the logo
        logo: Math.round(barH * 0.6),                     // the arch logo keeps its size
        icoCell: ico + 3,                                 // the room one status icon takes (they all take the same)
        icoGap: 4,                                        // between two status icons
        clockPx: Math.max(10, Math.round(barH * 0.46)),   // hours / minutes
        smallPx: Math.max(9, Math.round(barH * 0.36)),    // am / pm, day, month
        powerPx: Math.round(barH * 0.56),
        dotOnW: Math.round(barH * 0.3), dotOnH: Math.round(barH * 0.75),     // the workspace you are on: a tall pill
        dotOcc: Math.round(barH * 0.25), dotOff: Math.round(barH * 0.19)     // one with windows / an empty one: round dots
    }
}

function copy(l) {
    return build(l, l.left.slice(), l.center.slice(), l.right.slice())
}

// is this exact instance key on the bar?
function placed(l, key) {
    for (var z = 0; z < zones.length; z++) if (l[zones[z]].indexOf(key) >= 0) return true
    return false
}

// how many times the catalog element `id` is on the bar
function count(l, id) {
    var n = 0
    for (var z = 0; z < zones.length; z++) for (var i = 0; i < l[zones[z]].length; i++) if (baseOf(l[zones[z]][i]) === id) n++
    return n
}
function hasId(l, id) { return count(l, id) > 0 }

// every instance key on the bar, left to right
function keys(l) { return l.left.concat(l.center, l.right) }

// the key the next copy of `id` would get: the first free one (clock, clock#2, clock#3 ...)
function newKey(l, id) {
    for (var n = 1; n <= maxInstances; n++) if (!placed(l, keyFor(id, n))) return keyFor(id, n)
    return ""
}

// the same layout without this key in the zone lists (its room numbers stay: used by moves)
function detach(l, key) {
    var o = build(l, [], [], [])
    for (var z = 0; z < zones.length; z++) {
        var a = l[zones[z]]
        for (var i = 0; i < a.length; i++) if (a[i] !== key) o[zones[z]].push(a[i])
    }
    return o
}

// take one instance off the bar (and forget its room numbers)
function remove(l, key) {
    var o = detach(l, key)
    delete o.pads[key]
    delete o.stretch[key]
    return o
}

// put an instance at the end of a zone: moves it when that key is already on the bar, otherwise puts it there
function add(l, key, zone) {
    var o = detach(l, key)
    o[zone].push(key)
    return o
}

// put a NEW copy of the catalog element `id` into a zone at position idx (idx counts the zone as it is now). The new key is newKey(l, id).
function insert(l, id, zone, idx) {
    if (!known(id)) return l
    var k = newKey(l, id)
    if (k === "") return l
    return place(l, k, zone, idx)
}

// move the element at position i of a zone one step up (-1) or down (+1) the list
function step(l, zone, i, d) {
    var o = copy(l), a = o[zone], j = i + d
    if (j < 0 || j >= a.length) return o
    var t = a[i]; a[i] = a[j]; a[j] = t
    return o
}

// move the element at position i of a zone to the previous (-1) or next (+1) zone
function hop(l, zone, i, d) {
    var zi = zones.indexOf(zone) + d
    if (zi < 0 || zi >= zones.length) return l
    var key = l[zone][i]
    var o = detach(l, key)
    // keep it near the middle of the screen: first in the zone it joins from the right, last when it joins from the left
    if (d > 0) o[zones[zi]].unshift(key); else o[zones[zi]].push(key)
    return o
}

// drop an instance into a zone at position idx (moves it if it was somewhere else, keeps its room). idx counts the zone WITHOUT the element.
function place(l, key, zone, idx) {
    var o = detach(l, key)
    var a = o[zone]
    var i = Math.max(0, Math.min(a.length, idx))
    a.splice(i, 0, key)
    return o
}

// ---------------------------------------------------------------- symmetry help (used by the builder window)
// width of a list of elements side by side. widthOf(key) = the element's own width, gap = space between two elements.
function zoneWidth(l, ids, widthOf, gap) {
    // an element with no room of its own (e.g. the special workspaces when they show over the workspaces) takes no padding and no gap, as on the bar
    var w = 0, n = 0
    for (var i = 0; i < ids.length; i++) {
        var wi = widthOf(ids[i])
        if (wi <= 0) continue
        n++
        w += wi + 2 * spareOf(l, ids[i])
    }
    return w + Math.max(0, n - 1) * gap
}

// How far apart the left and right sides are, in px (0 = mirrored). The middle is always centred; this is about the two sides matching.
function sideDiff(l, widthOf, gapL, gapR) {
    return zoneWidth(l, l.left, widthOf, gapL) - zoneWidth(l, l.right, widthOf, gapR)
}

// The one move (an element from the wider side to the other side, next to the middle) that brings the sides closest to each other.
// null when the sides already match (within tol px) or no move helps.
function bestMove(l, widthOf, gapL, gapR, tol) {
    var d0 = sideDiff(l, widthOf, gapL, gapR)
    if (Math.abs(d0) <= tol) return null
    var from = d0 > 0 ? "left" : "right", to = d0 > 0 ? "right" : "left"
    var best = null, bd = Math.abs(d0)
    for (var i = 0; i < l[from].length; i++) {
        var id = l[from][i]
        // straight across to the other side, next to the middle (it used to hop only into the CENTRE zone, so the suggested move
        // ("move X to the right") put X in the middle and the sizes it promised never came out)
        var o = detach(l, id)
        if (to === "right") o.right.unshift(id); else o.left.push(id)
        var ad = Math.abs(sideDiff(o, widthOf, gapL, gapR))
        if (ad < bd) { bd = ad; best = { id: id, from: from, to: to, before: Math.abs(d0), after: ad, layout: o } }
    }
    return best
}

// ---------------------------------------------------------------- the clock in the middle, and capsules that move
function setFlag(l, key, v) {
    var o = copy(l)
    o[key] = v
    return o
}
function setOff(l, zone, v) {
    var o = copy(l), off = {}
    for (var i = 0; i < zones.length; i++) off[zones[i]] = l.off && l.off[zones[i]] ? l.off[zones[i]] : 0
    off[zone] = Math.round(v)
    o.off = off
    return o
}
function isSplit(l) { return l.shape === "rail" && l.rstyle === "split" }
// one bar into separate capsules and back. rv: 2 keeps your order (a rail saved without it is re-ordered once, see normalize)
function split(l) {
    var o = copy(l)
    o.shape = "rail"; o.rstyle = "split"; o.rv = 2
    return o
}
function join(l) {
    var o = copy(l)
    o.shape = "notch"; o.rstyle = "capsules"; o.off = { left: 0, center: 0, right: 0 }
    return o
}
// how far the middle place has to move so the clock sits in the middle of the screen. widthOf / gap as in zoneWidth.
function pinShift(l, widthOf, gap) {
    if (l.centerClock === false) return 0
    var at = 0, n = 0, mid = -1
    for (var i = 0; i < l.center.length; i++) {
        var w = widthOf(l.center[i])
        if (w <= 0) continue
        if (n++) at += gap
        var full = w + 2 * spareOf(l, l.center[i])
        if (mid < 0 && baseOf(l.center[i]) === "clock") mid = at + full / 2
        at += full
    }
    return mid < 0 ? 0 : at / 2 - mid
}
// where the three places start along a bar `len` long. wl / wc / wr = their lengths, inset = the room kept at both ends,
// shift = pinShift, off = how far each was slid (capsules never pass each other or the ends; `air` = least space between)
function zonePos(len, inset, wl, wc, wr, shift, off, air) {
    var clamp = function (v, a, b) { return b < a ? a : Math.max(a, Math.min(b, v)) }
    var c = len / 2 - wc / 2 + shift
    var lx = inset, rx = len - inset - wr
    if (off) {
        if (!shift) c = clamp(c + (off.center || 0), inset + (wl ? wl + air : 0), len - inset - (wr ? wr + air : 0) - wc)
        lx = clamp(lx + (off.left || 0), inset, (wc ? c : rx) - air - wl)
        rx = clamp(rx + (off.right || 0), (wc ? c + wc : lx + wl) + air, len - inset - wr)
    }
    return { left: Math.round(lx), center: Math.round(c), right: Math.round(rx) }
}
