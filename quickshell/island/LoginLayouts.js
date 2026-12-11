.pragma library
// The login / lock screen layouts: names, which parts each one draws, and how the settings are read.
// One file for the lock screen (Lock.qml), the login manager (greeter/shell.qml, a copy of this file) and the Login builder.
//   opt.loginLayout   classic | hearth | ledger | constellation | custom   (classic = the look from before, the default; custom = "Your own":
//                     every piece is an item you place, move, restyle and delete freely, see opt.loginItems)
//   opt.loginItems    [ { id, kind, x, y, scale, color, font, italic, caps, bold, opacity, variant, w, text, dir } ]  only used by custom (cleaned by items())
//   opt.loginParts    { clock, date, avatar, session, power, wifi, battery, keyboard, fingerprint }  booleans (only what was touched)
//   opt.loginLook     { clockScale 0.6-1.5, dim 0-0.9 (-1 = the layout's own) }
//   opt.loginSame     true (default): the lock screen uses the same layout / parts / look as the login screen
//   opt.lockLayout / lockParts / lockLook / lockItems   the lock screen's own, used only while loginSame is false
// The greeter never trusts this file's data: scripts/halcyon-greeter.sh sync writes the values and shell.qml checks them again.

var ids = ["classic", "hearth", "ledger", "constellation", "custom"]
var names = { classic: "Classic", hearth: "Hearth", ledger: "Ledger", constellation: "Constellation", custom: "Your own" }
var blurbs = {
    classic: "The look from before: centred clock, picture, name and a pill.",
    hearth: "No card. A huge clock bottom left, one line to type on bottom right.",
    ledger: "A plain monospace form, key hints and an outlined clock.",
    constellation: "People are stars; the password box grows under yours.",
    custom: "A blank screen you arrange: drag every piece where you want it, add or delete pieces, change how each one looks."
}
var partIds = ["clock", "date", "avatar", "session", "power", "wifi", "battery", "keyboard", "fingerprint"]
var partNames = { clock: "Clock", date: "Date", avatar: "Profile picture", session: "Session (desktop)", power: "Sleep / restart / shut down",
                  wifi: "Wi-Fi", battery: "Battery", keyboard: "Keyboard layout", fingerprint: "Fingerprint hint" }
// the parts a layout really draws (the builder offers only these)
var uses = {
    classic: ["clock", "avatar", "session", "power", "wifi", "battery"],
    hearth: ["clock", "date", "session", "power", "wifi", "battery", "keyboard", "fingerprint"],
    ledger: ["clock", "date", "session", "power", "wifi", "battery", "keyboard", "fingerprint"],
    constellation: ["clock", "date", "avatar", "session", "power", "wifi", "battery", "keyboard", "fingerprint"],
    custom: []                                  // the pieces of "Your own" are items, not switches
}
// the older switches (Settings > Login screen): used for the classic layout, and as the start value of a part nobody touched
var legacy = { clock: "greeterClock", avatar: "greeterAvatar", session: "greeterSession", power: "greeterPower", wifi: "greeterWifi", battery: "greeterBattery" }
var defLogin = { clock: true, date: true, avatar: true, session: true, power: true, wifi: false, battery: false, keyboard: true, fingerprint: true }
var defLock = { clock: true, date: true, avatar: true, session: true, power: true, wifi: true, battery: true, keyboard: true, fingerprint: true }
var layoutDim = { classic: 0, hearth: 0.15, ledger: 0.45, constellation: 0.1, custom: 0.1 }

function layoutOf(v) { return ids.indexOf(v) >= 0 ? v : "classic" }
function clamp(v, a, b, d) { v = Number(v); return isFinite(v) ? Math.max(a, Math.min(b, v)) : d }

// who: "login" (the login manager) or "lock" (the lock screen). With loginSame the lock screen reads the login screen's values.
function srcOf(opt, who) { return who === "lock" && opt && opt.loginSame === false ? "lock" : "login" }
function layout(opt, who) { return layoutOf(opt ? opt[srcOf(opt, who) + "Layout"] : "") }
function partOn(opt, who, key) {
    var src = srcOf(opt, who)
    var p = opt ? opt[src + "Parts"] : null
    if (p && typeof p === "object" && typeof p[key] === "boolean") return p[key]
    if (who === "login" && legacy[key] && opt && typeof opt[legacy[key]] === "boolean") return opt[legacy[key]]
    return (who === "lock" ? defLock : defLogin)[key]
}
function parts(opt, who) {
    var o = {}, cu = layout(opt, who) === "custom"      // in "Your own" a piece is shown by having its item: the switches are all on
    for (var i = 0; i < partIds.length; i++) o[partIds[i]] = cu ? true : partOn(opt, who, partIds[i])
    return o
}
function look(opt, who) {
    var l = opt ? opt[srcOf(opt, who) + "Look"] : null
    if (!l || typeof l !== "object") l = {}
    return { clockScale: clamp(l.clockScale, 0.6, 1.5, 1), dim: l.dim === undefined || l.dim < 0 ? -1 : clamp(l.dim, 0, 0.9, -1) }
}
function dimOf(opt, who) { var d = look(opt, who).dim; return d < 0 ? (layoutDim[layout(opt, who)] || 0) : d }
// what to write to change one part: [optKey, value]
function setPart(opt, who, key, on) {
    var src = srcOf(opt, who)
    if (src === "login" && layout(opt, who) === "classic" && legacy[key]) return [legacy[key], on]
    var p = {}, cur = opt ? opt[src + "Parts"] : null
    if (cur && typeof cur === "object") for (var k in cur) if (typeof cur[k] === "boolean") p[k] = cur[k]
    p[key] = on
    return [src + "Parts", p]
}
function setLook(opt, who, key, v) {
    var src = srcOf(opt, who), l = {}, cur = opt ? opt[src + "Look"] : null
    if (cur && typeof cur === "object") for (var k in cur) l[k] = cur[k]
    l[key] = v
    return [src + "Look", l]
}
function usesPart(layoutId, key) { return (uses[layoutOf(layoutId)] || []).indexOf(key) >= 0 }


// ---------------------------------------------------------------------------------------------------------------------------------------
// "Your own": the free layout. A list of ITEMS; each is one piece of the screen at a place (x, y are the item's CENTRE as a share of the
// screen, 0 .. 1) with a look. Everything is checked here (the island) and again by the greeter (which imports this same file) and by the
// python of `halcyon-greeter.sh sync`: an item is only data to draw, it can never name a user, a session, a command or a path.
//   kind       what it is (the fixed list below); the host fills in the real clock / name / picture / password box / power words
//   x, y       0.02 .. 0.98       scale 0.4 .. 3 (times the kind's own size, which follows the screen height)
//   color      text | accent | accent2 | muted          font   sans | serif | mono
//   italic, caps, bold   booleans    opacity 0.2 .. 1
//   variant    password: pill | line     w   password / line width as a share of the screen width (0.1 .. 0.7)
//   text       label only, up to 60 characters (shown as plain text, never as markup)
//   dir        power: row | column
// The password box is the one piece that can never go: a list without one gets it back, so nobody can lock themselves out of the login.

var kinds = ["clock", "date", "greeting", "name", "avatar", "password", "status", "session", "keyboard", "wifi", "battery", "power", "label", "line"]
var kindNames = { clock: "Clock", date: "Date", greeting: "Greeting", name: "Name", avatar: "Profile picture", password: "Password box", status: "Message line",
                  session: "Session (desktop)", keyboard: "Keyboard layout", wifi: "Wi-Fi", battery: "Battery", power: "Sleep / restart / shut down", label: "Your own text", line: "Line" }
var multi = { label: true, line: true }          // every other kind can be on the screen once
var loginOnly = { session: true, keyboard: true }  // the lock screen has no desktop and no keyboard layouts to show
var maxItems = 24
var fontIds = ["sans", "serif", "mono"]
var colorIds = ["text", "accent", "accent2", "muted"]
var kindBase = { clock: 120, date: 18, greeting: 30, name: 24, status: 14, session: 13, keyboard: 13, wifi: 13, battery: 13, power: 14, label: 26 }
var kindDef = {
    clock:    { x: 0.5, y: 0.30, font: "sans", color: "text" },
    date:     { x: 0.5, y: 0.40, font: "mono", color: "muted", caps: true },
    greeting: { x: 0.5, y: 0.20, font: "serif", color: "text", italic: true },
    name:     { x: 0.5, y: 0.56, font: "sans", color: "accent" },
    avatar:   { x: 0.5, y: 0.46, font: "sans", color: "accent" },
    password: { x: 0.5, y: 0.64, font: "mono", color: "text", variant: "pill", w: 0.26 },
    status:   { x: 0.5, y: 0.70, font: "sans", color: "muted" },
    session:  { x: 0.92, y: 0.06, font: "mono", color: "accent", caps: true },
    keyboard: { x: 0.80, y: 0.06, font: "mono", color: "muted" },
    wifi:     { x: 0.70, y: 0.06, font: "mono", color: "muted" },
    battery:  { x: 0.60, y: 0.06, font: "mono", color: "muted" },
    power:    { x: 0.5, y: 0.93, font: "sans", color: "muted", dir: "row" },
    label:    { x: 0.5, y: 0.12, font: "serif", color: "text", text: "Welcome back" },
    line:     { x: 0.5, y: 0.75, font: "sans", color: "muted", w: 0.2 }
}
function isKind(k) { return typeof k === "string" && kinds.indexOf(k) >= 0 }
function cleanText(t) {
    if (typeof t !== "string") return ""
    return t.replace(/[\u0000-\u001f\u007f<>\\]/g, "").slice(0, 60)
}
function fresh(kind, id) {                       // a new item with the kind's own start values
    var d = kindDef[kind] || {}
    var o = { id: id, kind: kind, x: d.x === undefined ? 0.5 : d.x, y: d.y === undefined ? 0.5 : d.y, scale: 1, color: d.color || "text", font: d.font || "sans",
              italic: d.italic === true, caps: d.caps === true, bold: false, opacity: 1 }
    if (kind === "password") { o.variant = d.variant; o.w = d.w }
    if (kind === "line") o.w = d.w
    if (kind === "label") o.text = d.text
    if (kind === "power") o.dir = d.dir
    return o
}
// one item from untrusted data: null if it is not a real item (the caller drops it)
function cleanItem(r) {
    if (!r || typeof r !== "object" || !isKind(r.kind)) return null
    var o = fresh(r.kind, typeof r.id === "string" && /^[a-z0-9]{1,12}$/.test(r.id) ? r.id : "")
    o.x = clamp(r.x, 0.02, 0.98, o.x); o.y = clamp(r.y, 0.02, 0.98, o.y)
    o.scale = clamp(r.scale, 0.4, 3, 1); o.opacity = clamp(r.opacity, 0.2, 1, 1)
    if (colorIds.indexOf(r.color) >= 0) o.color = r.color
    if (fontIds.indexOf(r.font) >= 0) o.font = r.font
    if (typeof r.italic === "boolean") o.italic = r.italic
    if (typeof r.caps === "boolean") o.caps = r.caps
    if (typeof r.bold === "boolean") o.bold = r.bold
    if (o.kind === "password") { if (r.variant === "pill" || r.variant === "line") o.variant = r.variant; o.w = clamp(r.w, 0.1, 0.7, o.w) }
    if (o.kind === "line") o.w = clamp(r.w, 0.02, 0.7, o.w)
    if (o.kind === "label") o.text = (typeof r.text === "string") ? cleanText(r.text) : o.text
    if (o.kind === "power" && (r.dir === "row" || r.dir === "column")) o.dir = r.dir
    return o
}
function newId(list) {
    var used = {}
    for (var i = 0; i < list.length; i++) used[list[i].id] = true
    for (var n = 1; n < 1000; n++) if (!used["i" + n]) return "i" + n
    return "i" + Math.floor(Math.random() * 1e6)
}
// the whole list from untrusted data: real items only, one of each single kind, at most maxItems (the password box is added on top if it was missing), ids unique, ALWAYS exactly one password box.
// `lock` drops the pieces the lock screen cannot show. An empty or missing list is the first starter.
function cleanItems(raw, lock) {
    var out = [], seen = {}, ids2 = {}
    if (Array.isArray(raw)) {
        for (var i = 0; i < raw.length && out.length < maxItems; i++) {
            var o = cleanItem(raw[i])
            if (!o) continue
            if (!multi[o.kind] && seen[o.kind]) continue
            if (lock && loginOnly[o.kind]) continue
            seen[o.kind] = true
            if (o.id === "" || ids2[o.id]) o.id = newId(out)
            ids2[o.id] = true
            out.push(o)
        }
    }
    if (out.length === 0 && !Array.isArray(raw)) return starter("centre")
    if (!seen.password) { var pw = fresh("password", newId(out)); out.push(pw) }
    return out
}
// what the host reads: the right list for the screen (the lock screen's own only while loginSame is false)
function items(opt, who) { return cleanItems(opt ? opt[srcOf(opt, who) + "Items"] : undefined, who === "lock") }
function setItems(opt, who, list) { return [srcOf(opt, who) + "Items", list] }
function hasKind(list, kind) { for (var i = 0; i < list.length; i++) if (list[i].kind === kind) return true; return false }
function canAdd(list, kind, lock) {
    if (!isKind(kind) || list.length >= maxItems) return false
    if (lock && loginOnly[kind]) return false
    return multi[kind] === true || !hasKind(list, kind)
}
function addItem(list, kind) {                   // a new list with one more item of `kind` (the same list when it cannot be added)
    if (!canAdd(list, kind, false)) return list
    var o = fresh(kind, newId(list))
    // a second label / line starts a little lower so it is not hidden behind the first
    var n = 0; for (var i = 0; i < list.length; i++) if (list[i].kind === kind) n++
    if (multi[kind] && n > 0) o.y = Math.min(0.9, o.y + 0.06 * n)
    for (var t = 0; t < 8; t++) {                 // not on top of another piece: slide down until there is room
        var hit = false
        for (var j = 0; j < list.length; j++) if (Math.abs(list[j].x - o.x) < 0.06 && Math.abs(list[j].y - o.y) < 0.035) hit = true
        if (!hit) break
        o.y = Math.min(0.96, o.y + 0.05)
    }
    return list.concat([o])
}
function removeItem(list, id) {                  // the password box cannot be removed
    var out = []
    for (var i = 0; i < list.length; i++) if (list[i].id !== id || list[i].kind === "password") out.push(list[i])
    return out
}
function patchItem(list, id, patch) {            // one item changed (the result is cleaned again)
    var out = []
    for (var i = 0; i < list.length; i++) {
        if (list[i].id !== id) { out.push(list[i]); continue }
        var o = {}
        for (var k in list[i]) o[k] = list[i][k]
        for (var p in patch) o[p] = patch[p]
        var c = cleanItem(o); out.push(c ? c : list[i])
    }
    return out
}
// ready-made arrangements to start from (Login builder > Pieces > Start from)
var starterIds = ["centre", "corner", "quiet", "wide"]
var starterNames = { centre: "Centred", corner: "Corner clock", quiet: "Just the box", wide: "Left and right" }
function mk(list, kind, patch) { var o = fresh(kind, "s" + (list.length + 1)); for (var k in patch) o[k] = patch[k]; list.push(cleanItem(o)); return list }
function starter(id) {
    var l = []
    if (id === "corner") {
        mk(l, "clock", { x: 0.16, y: 0.84, scale: 1.25, font: "serif", italic: true })
        mk(l, "date", { x: 0.16, y: 0.72 })
        mk(l, "name", { x: 0.84, y: 0.62, color: "accent", font: "mono", caps: true, scale: 0.8 })
        mk(l, "password", { x: 0.84, y: 0.68, w: 0.24, variant: "line" })
        mk(l, "status", { x: 0.84, y: 0.73 })
        mk(l, "power", { x: 0.84, y: 0.80 })
        mk(l, "session", { x: 0.90, y: 0.06 })
        mk(l, "wifi", { x: 0.78, y: 0.06 })
        mk(l, "battery", { x: 0.70, y: 0.06 })
    } else if (id === "quiet") {
        mk(l, "password", { x: 0.5, y: 0.5, w: 0.24 })
        mk(l, "status", { x: 0.5, y: 0.56 })
    } else if (id === "wide") {
        mk(l, "clock", { x: 0.28, y: 0.40, scale: 1.4 })
        mk(l, "date", { x: 0.28, y: 0.52 })
        mk(l, "avatar", { x: 0.72, y: 0.30 })
        mk(l, "name", { x: 0.72, y: 0.42 })
        mk(l, "password", { x: 0.72, y: 0.50, w: 0.24 })
        mk(l, "status", { x: 0.72, y: 0.56 })
        mk(l, "power", { x: 0.72, y: 0.64 })
        mk(l, "session", { x: 0.92, y: 0.06 })
    } else {                                      // centre: the classic idea, in pieces you can move
        mk(l, "clock", { x: 0.5, y: 0.24, scale: 1 })
        mk(l, "date", { x: 0.5, y: 0.34 })
        mk(l, "avatar", { x: 0.5, y: 0.48 })
        mk(l, "name", { x: 0.5, y: 0.58 })
        mk(l, "password", { x: 0.5, y: 0.66, w: 0.24 })
        mk(l, "status", { x: 0.5, y: 0.72 })
        mk(l, "power", { x: 0.5, y: 0.93 })
        mk(l, "session", { x: 0.92, y: 0.06 })
    }
    return l
}
