.pragma library
.import "BarLayout.js" as BL

// The bar builder's brains: pure functions over a layout (BarLayout.js). Nothing here draws or saves anything.
//   health()   what is wrong with a layout, each with the layout that fixes it
//   tidy()     the same elements, sorted into the places and order they usually go
//   balance()  moves elements until the two sides are about as long as each other
//   addSmart() a new element where it usually goes
//   presets, share codes, the command list's search
// `ctx` = { widthOf(key), screen (px along the bar), barH, spacious }

// id: [place, order inside the place]
var homes = {
    logo: ["left", 0], workspaces: ["left", 1], specials: ["left", 2],
    music: ["center", 0], clock: ["center", 1], date: ["center", 2],
    focus: ["right", 0], caffeine: ["right", 1], bgapps: ["right", 2], stats: ["right", 3], numlock: ["right", 4],
    wifi: ["right", 5], bluetooth: ["right", 6], battery: ["right", 7], status: ["right", 8], power: ["right", 9]
}
var pinned = { logo: 1, workspaces: 1, specials: 1, power: 1 }     // balance never carries these across
var spare = ["date", "stats", "numlock", "bgapps", "caffeine", "focus", "music", "specials", "logo", "power"]   // given up first when the bar does not fit
var slack = 24                                                     // sides closer than this count as even

function homeOf(l, id) {
    var h = homes[id] || ["right", 5]
    // on a rail the clock and date sit at the bottom, above the status capsule
    if (l.shape === "rail" && (id === "clock" || id === "date")) return ["right", id === "clock" ? 7.5 : 7.6]
    return h
}
function same(a, b) { return JSON.stringify(BL.normalize(a)) === JSON.stringify(BL.normalize(b)) }
function zoneOf(l, key) {
    for (var z = 0; z < BL.zones.length; z++) if (l[BL.zones[z]].indexOf(key) >= 0) return BL.zones[z]
    return ""
}

function addSmart(l, id) {
    var h = homeOf(l, id), a = l[h[0]], i = 0
    while (i < a.length && homeOf(l, BL.baseOf(a[i]))[1] <= h[1]) i++
    return BL.insert(l, id, h[0], i)
}

function tidy(l) {
    var bins = { left: [], center: [], right: [] }, all = BL.keys(l)
    for (var i = 0; i < all.length; i++) {
        var h = homeOf(l, BL.baseOf(all[i]))
        bins[h[0]].push({ k: all[i], o: h[1], i: i })
    }
    var pick = function (z) { return bins[z].sort(function (a, b) { return a.o - b.o || a.i - b.i }).map(function (e) { return e.k }) }
    return BL.build(l, pick("left"), pick("center"), pick("right"))
}

// how long the whole bar is. The middle is centred on the screen, so the longer side counts twice.
function need(l, ctx) {
    var s = BL.resolve(l, ctx.barH, ctx.spacious)
    var side = Math.max(BL.zoneWidth(l, l.left, ctx.widthOf, s.gap), BL.zoneWidth(l, l.right, ctx.widthOf, s.gap))
    var mid = BL.zoneWidth(l, l.center, ctx.widthOf, s.gap)
    var ears = l.shape === "notch" ? Math.round(ctx.barH * 0.42) : 0
    return 2 * side + mid + 2 * Math.abs(BL.pinShift(l, ctx.widthOf, s.gap)) + 2 * (s.clear + s.edge + ears)
}
function uneven(l, ctx) {
    var s = BL.resolve(l, ctx.barH, ctx.spacious)
    return Math.abs(tilt(l, ctx))
}
// left minus right. With the clock held in the middle, what stands beside it counts with its side.
function tilt(l, ctx) {
    var s = BL.resolve(l, ctx.barH, ctx.spacious)
    return BL.sideDiff(l, ctx.widthOf, s.gap, s.gap) - 2 * BL.pinShift(l, ctx.widthOf, s.gap)
}

// Clock in the dead centre, then the two sides of it evened out: the visualizer goes to the shorter side and grows into the
// difference; what it cannot take is shared as a little extra room (at most 12 px a side) on the shorter side.
function autoFit(l, ctx) {
    var o = BL.setFlag(l, "centerClock", true)
    o.stretch = {}; o.pads = {}
    if (!BL.hasId(o, "clock")) o = BL.insert(o, "clock", "center", o.center.length)
    var clock = BL.keys(o).filter(function (k) { return BL.baseOf(k) === "clock" })[0]
    if (zoneOf(o, clock) !== "center") o = BL.place(o, clock, "center", o.center.length)
    var music = BL.keys(o).filter(function (k) { return BL.baseOf(k) === "music" })[0]
    if (music && zoneOf(o, music) === "center") {
        var bare = BL.detach(o, music), at = bare.center.indexOf(clock)     // place() counts the zone without the element
        o = BL.place(o, music, "center", tilt(bare, ctx) < 0 ? at : at + 1)
    }
    var d = tilt(o, ctx)
    var shortSide = d < 0 ? -1 : 1     // -1: the left is shorter
    var sideOf = function (k) {
        var z = zoneOf(o, k)
        if (z !== "center") return z === "left" ? -1 : 1
        return o.center.indexOf(k) < o.center.indexOf(clock) ? -1 : (k === clock ? 0 : 1)
    }
    var fits = function (c) { return ctx.screen <= 0 || need(c, ctx) <= ctx.screen }
    if (music && sideOf(music) === shortSide) {
        var v = BL.snapPad(Math.abs(d) / 2, BL.stretchMax)
        while (v > 0 && !fits(BL.setStretch(o, music, v))) v -= BL.padStep
        o = BL.setStretch(o, music, v)
    }
    var short = BL.keys(o).filter(function (k) { return sideOf(k) === shortSide && BL.baseOf(k) !== "music" && ctx.widthOf(k) > 0 })
    for (var round = 0; round < 3; round++)
        for (var i = 0; i < short.length; i++) {
            if (uneven(o, ctx) <= 8) return o
            var c = BL.setPad(o, short[i], BL.padOf(o, short[i]) + BL.padStep)
            if (uneven(c, ctx) < uneven(o, ctx) && fits(c)) o = c
        }
    return o
}

function balance(l, ctx) {
    var cur = l
    for (var step = 0; step < 12; step++) {
        var s = BL.resolve(cur, ctx.barH, ctx.spacious)
        var d = tilt(cur, ctx)
        if (Math.abs(d) <= slack) break
        var from = d > 0 ? "left" : "right", to = d > 0 ? "right" : "left"
        var best = null, bd = Math.abs(d)
        for (var i = 0; i < cur[from].length; i++) {
            var key = cur[from][i]
            if (pinned[BL.baseOf(key)]) continue
            var o = BL.detach(cur, key)
            if (to === "right") o.right.unshift(key); else o.left.push(key)
            var nd = Math.abs(tilt(o, ctx))
            if (nd < bd) { bd = nd; best = o }
        }
        if (!best) break
        cur = best
    }
    return cur
}

function withoutKeys(l, keys) {
    var o = l
    for (var i = 0; i < keys.length; i++) o = BL.remove(o, keys[i])
    return o
}

// make it fit: automatic spacing and no extra room first, then give up the least needed elements one by one
function slim(l, ctx) {
    var o = BL.build(l, l.left.slice(), l.center.slice(), l.right.slice())
    o.edge = null; o.gap = null; o.clear = null; o.pads = {}; o.stretch = {}
    for (var i = 0; i < spare.length && need(o, ctx) > ctx.screen; i++) {
        var ks = BL.keys(o)
        for (var j = ks.length - 1; j >= 0 && need(o, ctx) > ctx.screen; j--)
            if (BL.baseOf(ks[j]) === spare[i]) o = BL.remove(o, ks[j])
    }
    return o
}

function names(keys) {
    var seen = {}, out = []
    for (var i = 0; i < keys.length; i++) { var n = BL.shortOf(keys[i]); if (!seen[n]) { seen[n] = 1; out.push(n) } }
    return out.join(", ")
}

// [{ id, level: "bad" | "warn" | "tip", title, detail, action, layout }], worst first
function health(l, ctx) {
    var out = [], ks = BL.keys(l)
    var add = function (id, level, title, detail, action, layout) {
        if (layout && same(layout, l)) return
        out.push({ id: id, level: level, title: title, detail: detail, action: action, layout: layout })
    }
    if (ks.length === 0) {
        add("empty", "bad", "The bar is empty", "Nothing will show on it.", "Restore default", BL.defaults(l.shape === "rail" ? "rail" : ""))
        return out
    }
    var long = need(l, ctx)
    if (ctx.screen > 0 && long > ctx.screen) {
        var cut = slim(l, ctx)
        var gone = ks.filter(function (k) { return !BL.placed(cut, k) })
        add("overflow", "bad", "Too long for this screen", Math.round(long - ctx.screen) + " px over, so elements would overlap. The fix resets spacing" + (gone.length ? " and takes off " + names(gone) : "") + ".", "Make it fit", cut)
    }
    if (BL.hasId(l, "status")) {
        var twice = ks.filter(function (k) {
            var id = BL.baseOf(k)
            return id === "wifi" || id === "battery" || (id === "bluetooth" && l.statusBt !== "hide")
        })
        if (twice.length) add("status", "warn", "Shown twice", "The Status element already has " + names(twice) + ".", "Remove extras", withoutKeys(l, twice))
    }
    var seen = {}, copies = []
    for (var i = 0; i < ks.length; i++) { var id = BL.baseOf(ks[i]); if (seen[id]) copies.push(ks[i]); else seen[id] = 1 }
    if (copies.length) add("copies", "tip", "Duplicates", names(copies) + " is on the bar more than once. Keep them if that is on purpose.", "Keep one", withoutKeys(l, copies))
    if (l.spMode === "over" && BL.hasId(l, "specials") && !BL.hasId(l, "workspaces"))
        add("nows", "warn", "Special workspaces have nowhere to show", "They are set to appear over Workspaces, which is not on the bar.", "Add Workspaces", addSmart(l, "workspaces"))
    if (!BL.hasId(l, "clock")) add("clock", "tip", "No clock", "The bar does not tell the time.", "Add clock", addSmart(l, "clock"))
    if (l.gap !== null && l.gap < 5) {
        var g = BL.setNum(l, "gap", null)
        add("cramped", "tip", "Elements are squeezed", "Only " + l.gap + " px between them.", "Automatic spacing", g)
    }
    var d = uneven(l, ctx)
    if (d > 80) {
        var b = balance(l, ctx)
        if (uneven(b, ctx) < d - 30) add("uneven", "tip", "Lopsided", "One side is " + Math.round(d) + " px longer than the other.", "Balance", b)
    }
    return out
}

// apply every warning and error (tips are a matter of taste)
function fixAll(l, ctx) {
    var cur = l
    for (var n = 0; n < 8; n++) {
        var list = health(cur, ctx).filter(function (e) { return e.level !== "tip" })
        if (!list.length) break
        cur = list[list.length - 1].layout      // overflow last: the other fixes may already have made room
    }
    return cur
}

// ---------------------------------------------------------------- ready-made layouts: the elements only; shape, edge and look stay yours
var presets = [
    { id: "clean",   name: "Clean",     hint: "Workspaces, clock, status",             left: ["workspaces"], center: ["clock"], right: ["status"] },
    { id: "daily",   name: "Everyday",  hint: "Music in the middle, the usual around it", left: ["logo", "workspaces", "specials"], center: ["music", "clock"], right: ["bgapps", "focus", "caffeine", "status", "power"] },
    { id: "work",    name: "Deep work", hint: "Focus timer in the middle, few distractions", left: ["workspaces"], center: ["focus", "clock"], right: ["caffeine", "status"] },
    { id: "monitor", name: "Monitor",   hint: "Live CPU, RAM and temperature",         left: ["logo", "workspaces", "specials"], center: ["clock", "date"], right: ["bgapps", "stats", "status", "power"] }
]
function applyPreset(l, id) {
    for (var i = 0; i < presets.length; i++) {
        var p = presets[i]
        if (p.id !== id) continue
        var o = BL.build(l, p.left.slice(), p.center.slice(), p.right.slice())
        o.pads = {}; o.stretch = {}
        return l.shape === "rail" ? tidy(o) : o
    }
    return l
}

// ---------------------------------------------------------------- share codes: a whole layout as one line of text
var codeTag = "halcyon-bar:"
function encode(l) { return codeTag + JSON.stringify(BL.normalize(l)) }
function decode(text) {
    var s = String(text || "").trim()
    if (s.indexOf(codeTag) !== 0 || s.length > 8000) return null
    try {
        var o = JSON.parse(s.substring(codeTag.length))
        if (!o || !Array.isArray(o.left) || !Array.isArray(o.center) || !Array.isArray(o.right)) return null
        var n = BL.normalize(o)
        return BL.keys(n).length ? n : null
    } catch (e) { return null }
}

// ---------------------------------------------------------------- the command list
// every word typed has to be in the command; commands that start with the first word come first
function search(cmds, text) {
    var words = String(text || "").toLowerCase().split(/\s+/).filter(function (w) { return w !== "" })
    if (!words.length) return cmds.slice()
    var hit = [], rest = []
    for (var i = 0; i < cmds.length; i++) {
        var hay = (cmds[i].title + " " + (cmds[i].words || "")).toLowerCase()
        if (words.every(function (w) { return hay.indexOf(w) >= 0 })) (hay.indexOf(words[0]) === 0 ? hit : rest).push(cmds[i])
    }
    return hit.concat(rest)
}
