.pragma library

// The plain-JS part of the app launcher (Launcher.qml, AppsView.qml, AppMenu.qml). No Qt types in here, so
// `node tests/launcher-logic.test.js` runs all of it.
//
//   entries   [{ id, name, generic, comment, keywords: [..], categories: [..], ref }]   (entry() builds one from a desktop entry)
//   usage     { u: { id: { s, n } }, serial }   a decayed launch count (bump / score); the same numbers the launcher always used
//   layout    pack() output: rows of tiles and section headers with their pixel offsets, plus a flat list of the tiles

// ---------------------------------------------------------------- one desktop entry as plain data

function strList(v) {
    var out = []
    if (v === undefined || v === null) return out
    if (typeof v === "string") return v.split(/[;,]/).map(function (x) { return x.trim() }).filter(Boolean)
    for (var i = 0; i < v.length; i++) if (v[i] !== undefined && v[i] !== null && String(v[i]).trim() !== "") out.push(String(v[i]).trim())
    return out
}

function entry(a) {
    return {
        id: String(a.id || a.name || ""),
        name: String(a.name || ""),
        generic: String(a.genericName || ""),
        comment: String(a.comment || ""),
        keywords: strList(a.keywords),
        categories: strList(a.categories),
        ref: a
    }
}

// lower-cased search text per entry, built once per list
function prepare(e) {
    if (e._p) return e
    e._p = {
        name: e.name.toLowerCase(),
        generic: e.generic.toLowerCase(),
        kw: e.keywords.join(" ").toLowerCase(),
        comment: e.comment.toLowerCase()
    }
    return e
}

// ---------------------------------------------------------------- matching

// letters of q appear in s in order; returns 0 (no) or a small score, higher when the letters sit together and early
function fuzzyScore(q, s) {
    if (q === "") return 1
    var j = 0, run = 0, best = 0, first = -1, score = 0
    for (var i = 0; i < s.length && j < q.length; i++) {
        if (s[i] === q[j]) {
            if (first < 0) first = i
            run++
            score += run
            if (run > best) best = run
            j++
        } else run = 0
    }
    if (j < q.length) return 0
    return Math.max(1, Math.round(score - first * 0.5))
}

function words(s) { return s.split(/[^a-z0-9]+/).filter(Boolean) }

function initials(s) {
    var w = words(s), out = ""
    for (var i = 0; i < w.length; i++) out += w[i][0]
    return out
}

// a tier from 0 (no match) to 100 and a detail number for ties inside the tier
//   100 the name is exactly q   90 the name starts with q   80 a word of the name starts with q   75 q is the initials ("vsc")
//   60 q is inside the name     50 a keyword / generic name starts with it    40 it is inside one    30 inside the comment
//   10..25 the letters of q are in the name in order (needs 2+ letters)
function match(e, q) {
    prepare(e)
    var p = e._p
    if (q === "") return { tier: 1, detail: 0 }
    if (p.name === q) return { tier: 100, detail: 0 }
    if (p.name.indexOf(q) === 0) return { tier: 90, detail: -p.name.length }
    var nw = words(p.name)
    for (var i = 0; i < nw.length; i++) if (nw[i].indexOf(q) === 0) return { tier: 80, detail: -i * 100 - p.name.length }
    if (q.length >= 2 && initials(p.name).indexOf(q) === 0) return { tier: 75, detail: -p.name.length }
    var at = p.name.indexOf(q)
    if (at >= 0) return { tier: 60, detail: -at }
    var side = [p.generic, p.kw]
    for (var k = 0; k < side.length; k++) {
        var sw = words(side[k])
        for (var m = 0; m < sw.length; m++) if (sw[m].indexOf(q) === 0) return { tier: 50, detail: -k }
    }
    for (var k2 = 0; k2 < side.length; k2++) if (side[k2].indexOf(q) >= 0) return { tier: 40, detail: -k2 }
    if (q.length >= 2 && p.comment.indexOf(q) >= 0) return { tier: 30, detail: 0 }
    if (q.length >= 2) {
        var f = fuzzyScore(q, p.name)
        if (f > 0) return { tier: 10 + Math.min(15, f), detail: f }
    }
    return { tier: 0, detail: 0 }
}

// the matches, best first. Same tier: the one you use more comes first, then the closer match, then the name.
// opts: { scoreOf(id) -> number, hidden(e) -> bool, includeHidden, cat (a chip id or "all") }
function search(entries, query, opts) {
    opts = opts || {}
    var q = String(query || "").trim().toLowerCase()
    var scoreOf = opts.scoreOf || function () { return 0 }
    var out = []
    for (var i = 0; i < entries.length; i++) {
        var e = entries[i]
        if (!opts.includeHidden && opts.hidden && opts.hidden(e)) continue
        if (opts.cat && opts.cat !== "all" && !inCat(e, opts.cat)) continue
        var m = match(e, q)
        if (m.tier === 0) continue
        out.push({ e: e, tier: m.tier, detail: m.detail, s: scoreOf(e.id) })
    }
    out.sort(function (x, y) {
        return (y.tier - x.tier) || (y.s - x.s) || (y.detail - x.detail) || x.e.name.localeCompare(y.e.name)
    })
    return out.map(function (o) { return o.e })
}

// ---------------------------------------------------------------- usage (decayed launch count)

function newUsage() { return { u: {}, serial: 0 } }

function bump(st, id, decay) {
    st.serial++
    var u = st.u[id]
    st.u[id] = { s: (u ? u.s * Math.pow(decay, st.serial - u.n) : 0) + 1, n: st.serial }
}

function score(st, id, decay) {
    var u = st.u[id]
    return u ? u.s * Math.pow(decay, st.serial - u.n) : 0
}

// "Clear history": forget the apps' launch counts; the commands' ("cmd:<id>") stay, they are choices more than history
function clearApps(st) {
    for (var id in st.u) if (id.indexOf("cmd:") !== 0) delete st.u[id]
}

// the apps you launch most, lately counting more: only ones used at all (score above `min`), best first.
// exclude = { id: true } (pinned apps are not repeated here)
function recents(entries, scoreOf, limit, exclude, min) {
    exclude = exclude || {}
    min = min === undefined ? 0.02 : min
    var out = []
    for (var i = 0; i < entries.length; i++) {
        var e = entries[i]
        if (exclude[e.id]) continue
        var s = scoreOf(e.id)
        if (s > min) out.push({ e: e, s: s })
    }
    out.sort(function (x, y) { return (y.s - x.s) || x.e.name.localeCompare(y.e.name) })
    return out.slice(0, Math.max(0, limit)).map(function (o) { return o.e })
}

// ---------------------------------------------------------------- A-Z

function letterOf(name) {
    var c = String(name || "").trim().charAt(0).toUpperCase()
    if (c === "") return "#"
    var base = c.normalize ? c.normalize("NFD").charAt(0) : c       // É -> E
    return (base >= "A" && base <= "Z") ? base : "#"
}

function sortAZ(entries) {
    return entries.slice().sort(function (x, y) { return x.name.localeCompare(y.name, undefined, { sensitivity: "base" }) })
}

// ---------------------------------------------------------------- categories (the .desktop Categories= key -> a few chips)

var chips = [
    { id: "internet", label: "Internet", keys: ["Network", "WebBrowser", "Email", "InstantMessaging", "Chat", "IRCClient", "FileTransfer", "P2P", "Feed", "News", "RemoteAccess", "Telephony", "VideoConference", "Dialup", "HamRadio"] },
    { id: "media", label: "Media", keys: ["AudioVideo", "Audio", "Video", "Player", "Recorder", "Music", "TV", "Midi", "Mixer", "Sequencer", "Tuner", "AudioVideoEditing", "DiscBurning", "Sound"] },
    { id: "graphics", label: "Graphics", keys: ["Graphics", "2DGraphics", "3DGraphics", "RasterGraphics", "VectorGraphics", "Photography", "Viewer", "Scanning", "OCR", "Publishing"] },
    { id: "games", label: "Games", keys: ["Game", "ArcadeGame", "BoardGame", "CardGame", "LogicGame", "RolePlaying", "Shooter", "Simulation", "SportsGame", "StrategyGame", "ActionGame", "AdventureGame", "BlocksGame", "KidsGame"] },
    { id: "dev", label: "Dev", keys: ["Development", "IDE", "Debugger", "Profiling", "RevisionControl", "WebDevelopment", "GUIDesigner", "Building", "Translation", "ProjectManagement"] },
    { id: "office", label: "Office", keys: ["Office", "WordProcessor", "Spreadsheet", "Presentation", "Calendar", "ContactManagement", "Database", "Dictionary", "Chart", "Finance", "FlowChart", "PDA", "Education", "Science", "Math", "Engineering", "Languages", "Literature", "Geography", "Art", "History"] },
    { id: "tools", label: "Tools", keys: ["Utility", "Accessibility", "Archiving", "Compression", "Calculator", "Clock", "TextEditor", "TextTools", "FileTools"] },
    { id: "system", label: "System", keys: ["System", "Settings", "Monitor", "Security", "PackageManager", "TerminalEmulator", "FileManager", "Filesystem", "HardwareSettings", "DesktopSettings", "Printing", "Emulator"] }
]

function catIdsOf(e) {
    if (e._cats) return e._cats
    var set = {}, out = []
    for (var i = 0; i < e.categories.length; i++) {
        var c = e.categories[i]
        for (var j = 0; j < chips.length; j++)
            if (!set[chips[j].id] && chips[j].keys.indexOf(c) >= 0) { set[chips[j].id] = true; out.push(chips[j].id) }
    }
    e._cats = out
    return out
}

function inCat(e, id) { return id === "all" || catIdsOf(e).indexOf(id) >= 0 }

// the chips that have at least one app, in the fixed order, always led by All: [{ id, label, n }]
function usedChips(entries) {
    var n = {}
    for (var i = 0; i < entries.length; i++) {
        var ids = catIdsOf(entries[i])
        for (var j = 0; j < ids.length; j++) n[ids[j]] = (n[ids[j]] || 0) + 1
    }
    var out = [{ id: "all", label: "All", n: entries.length }]
    for (var k = 0; k < chips.length; k++) if (n[chips[k].id]) out.push({ id: chips[k].id, label: chips[k].label, n: n[chips[k].id] })
    return out
}

// ---------------------------------------------------------------- the grid

// sections: [{ key, title, letter?, items: [entry] }]  ->  { rows, flat, height, secStarts, letters }
//   rows   [{ key, kind: "head"|"tiles", title, sec, y, h, start, count }]   start = the flat index of the row's first tile; byKey finds a row by its key
//   flat   [{ e, sec, row, col }]            every tile in reading order (this is what the selection indexes)
//   o      { cols, tileH, headH, gap }       cols = tiles per row (1 = a list); headH = a section title row; gap = space above a title
function pack(sections, o) {
    var cols = Math.max(1, o.cols | 0), tileH = o.tileH, headH = o.headH, gap = o.gap || 0
    var rows = [], flat = [], y = 0, secStarts = [], letters = [], byKey = {}
    for (var s = 0; s < sections.length; s++) {
        var sec = sections[s]
        if (!sec.items || sec.items.length === 0) continue
        secStarts.push(flat.length)
        if (sec.letter) letters.push({ letter: sec.letter, row: rows.length, y: y, flat: flat.length })
        if (sec.title !== undefined && sec.title !== "") {
            var gh = (rows.length > 0 ? gap : 0) + headH
            var hr = { key: "h:" + sec.key, kind: "head", title: sec.title, sec: s, y: y, h: gh, start: flat.length, count: 0 }
            rows.push(hr); byKey[hr.key] = hr
            y += gh
        }
        for (var i = 0; i < sec.items.length; i += cols) {
            var n = Math.min(cols, sec.items.length - i), r = rows.length
            var tr = { key: "t:" + sec.key + ":" + i, kind: "tiles", title: "", sec: s, y: y, h: tileH, start: flat.length, count: n }
            rows.push(tr); byKey[tr.key] = tr
            for (var c = 0; c < n; c++) flat.push({ e: sec.items[i + c], sec: s, row: r, col: c })
            y += tileH
        }
    }
    return { rows: rows, flat: flat, height: y, secStarts: secStarts, letters: letters, cols: cols, byKey: byKey }
}

// the selection after Up / Down / Left / Right. cur = a flat index. Up and Down keep the column (clamped to a short last row).
function navigate(layout, cur, dir) {
    var n = layout.flat.length
    if (n === 0) return -1
    if (cur < 0 || cur >= n) return 0
    var f = layout.flat[cur]
    if (dir === "left") return Math.max(0, cur - 1)
    if (dir === "right") return Math.min(n - 1, cur + 1)
    var want = dir === "down" ? 1 : -1
    for (var r = f.row + want; r >= 0 && r < layout.rows.length; r += want) {
        var row = layout.rows[r]
        if (row.kind !== "tiles") continue
        return row.start + Math.min(f.col, row.count - 1)
    }
    return cur            // nothing further that way
}

// Tab / Shift+Tab: the first tile of the next / previous section (wraps)
function nextSection(layout, cur, d) {
    var st = layout.secStarts
    if (st.length === 0) return -1
    var at = 0
    for (var i = 0; i < st.length; i++) if (st[i] <= cur) at = i
    return st[(at + d + st.length) % st.length]
}

// the scroll position that shows the row of flat index f (with a little room), never beyond the content
function scrollFor(layout, f, viewTop, viewH, pad, headBefore) {
    if (f < 0 || f >= layout.flat.length) return viewTop
    var row = layout.rows[layout.flat[f].row]
    var top = row.y, bottom = row.y + row.h
    // the title row above the tile row belongs to the first row of its section: keep it in view
    if (headBefore !== false && layout.flat[f].row > 0 && layout.rows[layout.flat[f].row - 1].kind === "head") top = layout.rows[layout.flat[f].row - 1].y
    var t = viewTop
    if (top - pad < t) t = top - pad
    else if (bottom + pad > t + viewH) t = bottom + pad - viewH
    return Math.max(0, Math.min(Math.max(0, layout.height - viewH), t))
}

// ---------------------------------------------------------------- pins (desktop ids, in the order you want them)

function pinsClean(pins) {
    var seen = {}, out = []
    if (!pins || !pins.length) return out
    for (var i = 0; i < pins.length; i++) {
        var id = String(pins[i] || "")
        if (id !== "" && !seen[id]) { seen[id] = true; out.push(id) }
    }
    return out
}

function isPinned(pins, id) { return pinsClean(pins).indexOf(id) >= 0 }

function pinAdd(pins, id) {
    var p = pinsClean(pins)
    if (p.indexOf(id) < 0 && id) p.push(id)
    return p
}

function pinRemove(pins, id) { return pinsClean(pins).filter(function (x) { return x !== id }) }

function pinMove(pins, from, to) {
    var p = pinsClean(pins)
    if (from < 0 || from >= p.length) return p
    to = Math.max(0, Math.min(p.length - 1, to))
    var x = p.splice(from, 1)[0]
    p.splice(to, 0, x)
    return p
}

// the pinned apps that are installed, in pin order (an uninstalled app stays in the saved list but is not drawn)
function pinned(byId, pins, hidden) {
    var out = []
    var p = pinsClean(pins)
    for (var i = 0; i < p.length; i++) {
        var e = byId[p[i]]
        if (e && !(hidden && hidden[p[i]])) out.push(e)
    }
    return out
}

// where a dragged pin lands: the slot under the pointer, from the pointer's place inside the pinned block.
//   o { cols, cellW, tileH, top (y of the first tile row), count (pins drawn) }
function dropSlot(x, y, o) {
    if (o.count <= 0) return -1
    var col = Math.max(0, Math.min(o.cols - 1, Math.floor(x / o.cellW)))
    var rowsN = Math.ceil(o.count / o.cols)
    var row = Math.max(0, Math.min(rowsN - 1, Math.floor((y - o.top) / o.tileH)))
    return Math.min(o.count - 1, row * o.cols + col)
}

// ---------------------------------------------------------------- the app's tiny menu

// What the right-click menu lists.
//   o { pinned, hidden, running, actions: [{ name, ref }] (the .desktop's own actions), mgr: [{ id, label, desc, danger, confirm }] (app-manager.py),
//       newWindow: an action (or null), moreOpen }
// A row: { id, label, danger, confirm, ref?, more? }.  The first rows are the ones you came for; the rest is behind "More".
var MAIN_MGR = { uninstall: true, hide: true, unhide: true }

function menuRows(o) {
    var rows = [{ id: "__open", label: "Open" }]
    rows.push({ id: o.pinned ? "__unpin" : "__pin", label: o.pinned ? "Unpin" : "Pin" })
    var nw = o.newWindow
    if (nw) rows.push({ id: "__newwin", label: "Open new window", ref: nw.ref })
    else if (o.running) rows.push({ id: "__newwin", label: "Open new window" })
    var acts = o.actions || []
    for (var i = 0; i < acts.length; i++) {
        if (nw && acts[i] === nw) continue
        rows.push({ id: "__act:" + i, label: acts[i].name, ref: acts[i].ref })
    }
    var mgr = o.mgr || [], rest = []
    var hide = null, unin = null
    for (var k = 0; k < mgr.length; k++) {
        if (mgr[k].id === "hide" || mgr[k].id === "unhide") hide = mgr[k]
        else if (mgr[k].id === "uninstall") unin = mgr[k]
        else rest.push(mgr[k])
    }
    if (hide) rows.push({ id: hide.id, label: hide.id === "hide" ? "Hide from menu" : "Show in menu", danger: false, confirm: false, mgr: true })
    if (unin) rows.push({ id: unin.id, label: unin.label, danger: true, confirm: true, mgr: true })
    if (rest.length > 0) {
        rows.push({ id: "__more", label: o.moreOpen ? "Less" : "More", more: true })
        if (o.moreOpen) for (var r = 0; r < rest.length; r++) rows.push({ id: rest[r].id, label: rest[r].label, danger: !!rest[r].danger, confirm: !!rest[r].confirm, mgr: true })
    }
    return rows
}

// the one of an app's own actions that opens another window (browsers: "New Window"), if there is one
function newWindowAction(actions) {
    var a = actions || []
    for (var i = 0; i < a.length; i++) if (/new[\s_-]*(private[\s_-]*)?(window|instance)/i.test(String(a[i].name) + " " + String(a[i].id || ""))
                                          && !/private|incognito/i.test(String(a[i].name) + " " + String(a[i].id || ""))) return a[i]
    return null
}

// ---------------------------------------------------------------- sizes

var iconSizes = { s: 40, m: 48, l: 64 }

function iconPx(key) { return iconSizes[key] || iconSizes.m }

// the tile for one icon size: { icon, cellW, tileH }. Whole pixels, spacing from the shared scale (4 8 12 16 24).
function tileFor(key, view) {
    var px = iconPx(key)
    if (view === "list") { var li = px > 48 ? 40 : 32; return { icon: li, cellW: 0, tileH: li + 16 } }
    return { icon: px, cellW: px + 40, tileH: px + 8 + 16 + 16 }          // icon, 8 gap, one 16 px line of text, 8 above and below
}

// tiles per row for a given inner width
function colsFor(innerW, cellW) { return Math.max(1, Math.floor(innerW / cellW)) }

// ---------------------------------------------------------------- the whole default view

// What the empty search shows. opts { pins, scoreOf, hidden(e), cat, showRecents, recentN, includeHidden }
//   -> sections [{ key, title, letter?, items }]
function sections(entries, opts) {
    var vis = entries.filter(function (e) { return opts.includeHidden || !(opts.hidden && opts.hidden(e)) })
    var byId = {}
    for (var i = 0; i < vis.length; i++) byId[vis[i].id] = vis[i]
    var out = []
    var cat = opts.cat || "all"
    var pins = []
    if (cat === "all") {
        pins = pinned(byId, opts.pins, null)
        if (pins.length) out.push({ key: "pins", title: "Pinned", items: pins })
        if (opts.showRecents !== false) {
            var ex = {}
            pins.forEach(function (p) { ex[p.id] = true })
            var rc = recents(vis, opts.scoreOf || function () { return 0 }, opts.recentN || 6, ex)
            if (rc.length) out.push({ key: "recent", title: "Recent", items: rc })
        }
    }
    var shown = {}
    for (var vi = 0; vi < vis.length; vi++) shown[vis[vi].id] = true
    var az = (opts.sorted || sortAZ(vis)).filter(function (e) { return shown[e.id] && inCat(e, cat) })
    var cur = null
    for (var k = 0; k < az.length; k++) {
        var l = letterOf(az[k].name)
        if (!cur || cur.letter !== l) { cur = { key: "az:" + l, title: l, letter: l, items: [] }; out.push(cur) }
        cur.items.push(az[k])
    }
    return out
}
