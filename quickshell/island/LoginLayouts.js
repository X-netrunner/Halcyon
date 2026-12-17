.pragma library
// The login / lock screen layouts: names, which parts each one draws, and how the settings are read.
// One file for the lock screen (Lock.qml), the login manager (greeter/shell.qml, a copy of this file) and the Login builder.
//   opt.loginLayout   classic | hearth | ledger | glance | custom   (classic = the look from before, the default; custom = "Your own":
//                     every piece is an item you place, move, restyle and delete freely, see opt.loginItems)
//   opt.loginItems    [ { id, kind, x, y, scale, color, font, italic, caps, bold, opacity, variant, w, text, dir } ]  only used by custom (cleaned by items())
//   opt.loginParts    { clock, date, avatar, session, power, wifi, battery, keyboard, fingerprint }  booleans (only what was touched)
//   opt.loginLook     { clockScale 0.6-1.5, dim 0-0.9 (-1 = the layout's own) }
//   opt.loginSame     true (default): the lock screen uses the same layout / parts / look as the login screen
//   opt.lockLayout / lockParts / lockLook / lockItems   the lock screen's own, used only while loginSame is false
// The greeter never trusts this file's data: scripts/halcyon-greeter.sh sync writes the values and shell.qml checks them again.

var ids = ["classic", "hearth", "ledger", "glance", "custom"]
var names = { classic: "Classic", hearth: "Hearth", ledger: "Ledger", glance: "Glance", custom: "Your own" }
var blurbs = {
    classic: "The look from before: centred clock, picture, name and a pill.",
    hearth: "No card. A huge clock bottom left, one line to type on bottom right.",
    ledger: "A plain monospace form, key hints and an outlined clock.",
    glance: "A big two-tone clock, status chips and a media card. It rests as a glance; typing brings the sign-in forward.",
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
    glance: ["clock", "date", "avatar", "session", "power", "wifi", "battery", "keyboard", "fingerprint"],
    custom: []                                  // the pieces of "Your own" are items, not switches
}
// the older switches (Settings > Login screen): used for the classic layout, and as the start value of a part nobody touched
var legacy = { clock: "greeterClock", avatar: "greeterAvatar", session: "greeterSession", power: "greeterPower", wifi: "greeterWifi", battery: "greeterBattery" }
var defLogin = { clock: true, date: true, avatar: true, session: true, power: true, wifi: false, battery: false, keyboard: true, fingerprint: true }
var defLock = { clock: true, date: true, avatar: true, session: true, power: true, wifi: true, battery: true, keyboard: true, fingerprint: true }
// the sysmode tag ("SYSMODE · STEALTH"): where it sits. "auto" = the spot that is free in the chosen style
var sysPosIds = ["auto", "bottom", "top", "top-left", "top-right", "bottom-left", "bottom-right", "off"]
var sysPosNames = { auto: "By style", bottom: "Bottom", top: "Top", "top-left": "Top left", "top-right": "Top right", "bottom-left": "Bottom left", "bottom-right": "Bottom right", off: "Hidden" }
var sysPosDefault = { classic: "bottom", hearth: "top-left", ledger: "top", glance: "bottom", custom: "bottom" }
var layoutDim = { classic: 0, hearth: 0.15, ledger: 0.45, glance: 0.2, custom: 0.25 }
// the dimming a template brings with it (written into the layout's look when you choose it, so white text stays readable on a bright wallpaper)
var templateDim = { classic: 0.25, hearth: 0.3, ledger: 0.45, glance: 0.2, custom: 0.25 }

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
    return { sysPos: sysPosIds.indexOf(l.sysPos) >= 0 ? l.sysPos : "auto", clockScale: clamp(l.clockScale, 0.6, 1.5, 1), dim: l.dim === undefined || l.dim < 0 ? -1 : clamp(l.dim, 0, 0.9, -1) }
}
function sysPosFor(layoutId, pos) { return pos && pos !== "auto" ? pos : (sysPosDefault[layoutId] || "bottom") }
function sysPos(opt, who) { return sysPosFor(layout(opt, who), look(opt, who).sysPos) }
function dimOf(opt, who) { var d = look(opt, who).dim; return d < 0 ? (layoutDim[layout(opt, who)] || 0) : d }
// what to write to change one part: [optKey, value]
function setPart(opt, who, key, on) {
    var src = srcOf(opt, who)
    if (src === "login" && layout(opt, who) === "classic" && legacy[key] && activeId(opt, who) === "") return [legacy[key], on]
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
    if (r.align === "l" || r.align === "r") o.align = r.align          // x is the piece's left or right edge instead of its middle (the given layouts are laid out that way)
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
// the given layouts are TEMPLATES: choosing one loads it as pieces you can move, resize and change; the first change saves it as a layout of your own
var templateIds = ["classic", "hearth", "ledger", "custom"]
var templateNames = { classic: "Classic", hearth: "Hearth", ledger: "Ledger", custom: "Blank" }
function templateItems(id, lock) { return id === "ledger" ? ledgerItems(lock === true) : starter(id === "classic" ? "centre" : (id === "custom" ? "quiet" : id)) }
// the Ledger layout laid out the way LoginLedger.qml does it (1920 x 1080 as the yardstick): the form starts at 7% across and 20% down, labels in a 11-character column,
// each row as tall as in the real layout; the rows the lock screen cannot show (session, keyboard layout) are left out there
function ledgerItems(lock) {
    var l = [], top = 216, acc = 0, H = 1080, LX = 0.072, VX = 0.127
    var dash = "- - - - - - - - - - - - - - - - - - - - - - - - - - - - - -"
    function row(h, label, kind, patch, opts) {
        var cy = (top + acc + h / 2) / H
        if (label) mk(l, "label", { x: LX, align: "l", y: cy, text: label, font: "mono", color: "muted", scale: 0.6, caps: false })
        var o = { y: cy, font: "mono", caps: false, align: "l" }
        for (var k in patch) o[k] = patch[k]
        if (kind) mk(l, kind, o)
        acc += h
    }
    function sep() { mk(l, "label", { x: LX, align: "l", y: (top + acc + 11) / H, text: dash, font: "mono", color: "muted", scale: 0.6, opacity: 0.45 }); acc += 22 }
    row(30, "time", "date", { x: VX, color: "text", scale: 0.9 })
    sep()
    row(35, "user", "name", { x: VX, color: "text", scale: 0.67 })
    sep()
    if (!lock) { row(30, "session", "session", { x: VX, color: "text", scale: 1.2 }); sep() }
    row(54, "password", "password", { x: VX, w: 0.15, variant: "line" })
    row(27, "", "status", { x: VX, scale: 1.1 })
    sep()
    if (!lock) row(26, "keys", "keyboard", { x: VX, color: "muted", scale: 1.2 })
    row(26, "net", "wifi", { x: VX, color: "muted", scale: 1.2 })
    row(26, "power", "battery", { x: VX, color: "muted", scale: 1.2 })
    mk(l, "power", { x: LX, align: "l", y: 0.93, font: "mono", color: "muted", scale: 0.8 })
    mk(l, "clock", { x: 0.964, align: "r", y: 0.86, font: "mono", color: "muted", scale: 1.75, opacity: 0.5 })
    return l
}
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
    } else if (id === "hearth") {                 // Hearth as pieces (1920 x 1080 as the yardstick): a big italic clock bottom left, one line to type on bottom right, small mono facts top right
        mk(l, "date", { x: 0.044, y: 0.797, align: "l", font: "mono", caps: true, color: "muted", scale: 0.72 })
        mk(l, "clock", { x: 0.042, y: 0.885, align: "l", scale: 1.25, font: "serif", italic: true })
        mk(l, "name", { x: 0.958, y: 0.803, align: "r", color: "accent", font: "mono", caps: true, scale: 0.55 })
        mk(l, "password", { x: 0.958, y: 0.844, align: "r", w: 0.24, variant: "line", font: "mono" })
        mk(l, "status", { x: 0.958, y: 0.886, align: "r", font: "mono", scale: 0.8 })
        mk(l, "power", { x: 0.958, y: 0.916, align: "r", font: "mono", color: "muted", scale: 0.8 })
        mk(l, "session", { x: 0.958, y: 0.05, align: "r", font: "mono", color: "muted", scale: 0.8 })
        mk(l, "keyboard", { x: 0.898, y: 0.05, align: "r", font: "mono", color: "muted", scale: 0.8 })
        mk(l, "wifi", { x: 0.848, y: 0.05, align: "r", font: "mono", color: "muted", scale: 0.8 })
        mk(l, "battery", { x: 0.798, y: 0.05, align: "r", font: "mono", color: "muted", scale: 0.8 })
    } else if (id === "ledger") {                 // Ledger as pieces: the same form: labels on the left, values beside them, dashed rules, key hints, a big clock bottom right
        return ledgerItems(false)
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


// ---------------------------------------------------------------------------------------------------------------------------------------
// The lock screen's motion and colours (all read by Lock.qml and the Login builder's preview; the login manager keeps its own soft defaults)
//   opt.typePulse  { style soft|beat|glow|ring|off, strength 0.2-1.5, reach 0.3-2.5, speed 0.4-2.5 }     what leaves the password box when you type
//   opt.lockSky    { dots 0-120 (drifting dots), moving -1 (auto, from Resource use) | 0-150 (moving stars), speed 0.25-4, size 0.5-2.5,
//                    shooting bool, constellation bool (your picture / the shield or dragon) }
//   opt.lockTheme  system | dark | light | auto   the white and black of the lock screen: the desktop's, always dark, always light, or by the wallpaper
var pulseStyles = ["soft", "beat", "glow", "ring", "off"]
var pulseColors = ["accent", "text"]
var pulseColorNames = { accent: "Accent colour", text: "White / black" }
var pulseNames = { soft: "Soft glow", beat: "Heartbeat", glow: "Flash", ring: "Thin ring", off: "None" }
function pulse(opt) {
    var r = opt && opt.typePulse && typeof opt.typePulse === "object" ? opt.typePulse : {}
    return { style: pulseStyles.indexOf(r.style) >= 0 ? r.style : "soft", strength: clamp(r.strength, 0.2, 1.5, 1),
             reach: clamp(r.reach, 0.3, 2.5, 1), speed: clamp(r.speed, 0.4, 2.5, 1), color: r.color === "text" ? "text" : "accent" }
}
function setPulse(opt, key, v) {
    var o = pulse(opt); o[key] = v
    return ["typePulse", o]
}
function sky(opt) {
    var r = opt && opt.lockSky && typeof opt.lockSky === "object" ? opt.lockSky : {}
    return { dots: Math.round(clamp(r.dots, 0, 120, 34)), moving: r.moving === undefined || Number(r.moving) < 0 ? -1 : Math.round(clamp(r.moving, 0, 150, 0)),
             speed: clamp(r.speed, 0.25, 8, 1), size: clamp(r.size, 0.5, 2.5, 1),
             shooting: r.shooting !== false, constellation: r.constellation !== false }
}
function setSky(opt, key, v) {
    var o = sky(opt); o[key] = v
    return ["lockSky", o]
}
var themeIds = ["system", "dark", "light", "auto"]
var themeNames = { system: "Same as desktop", dark: "Dark", light: "Light", auto: "Auto (wallpaper)" }
function theme(opt) { return opt && themeIds.indexOf(opt.lockTheme) >= 0 ? opt.lockTheme : "system" }

// ---------------------------------------------------------------------------------------------------------------------------------------
// GLANCE: the options of the Glance layout (LoginGlance.qml) and the motion it moves with.
//   opt.loginGlance / opt.lockGlance   { style centre|split|minimal, chips chips|icons, power bar|round|off, clock stacked|inline,
//                                        media bool, notes bool, rest 5-120 (seconds of quiet before the day comes back), message (up to 60 characters) }
// Only decoration: names from fixed lists, two booleans, one clamped number and one short plain text. Never a user, a session, a command or a path.
var glanceStyles = ["centre", "split", "minimal"]
var glanceStyleNames = { centre: "Centre", split: "Split", minimal: "Minimal" }
var glanceChipModes = ["chips", "icons"]
var glanceChipNames = { chips: "Chips with words", icons: "Icons (words on hover)" }
var glancePowerModes = ["bar", "round", "off"]
var glancePowerNames = { bar: "A bar", round: "Round buttons", off: "None" }
var glanceClockModes = ["stacked", "inline"]
var glanceClockNames = { stacked: "Two lines", inline: "One line" }
function glance(opt, who) {
    var r = opt && opt[srcOf(opt, who) + "Glance"] && typeof opt[srcOf(opt, who) + "Glance"] === "object" ? opt[srcOf(opt, who) + "Glance"] : {}
    return { style: glanceStyles.indexOf(r.style) >= 0 ? r.style : "centre",
             chips: glanceChipModes.indexOf(r.chips) >= 0 ? r.chips : "chips",
             power: glancePowerModes.indexOf(r.power) >= 0 ? r.power : "bar",
             clock: glanceClockModes.indexOf(r.clock) >= 0 ? r.clock : "stacked",
             media: r.media !== false, notes: r.notes !== false,
             rest: Math.round(clamp(r.rest, 5, 120, 25)),
             message: cleanText(r.message) }
}
function setGlance(opt, who, key, v) {
    var o = glance(opt, who); o[key] = v
    return [srcOf(opt, who) + "Glance", o]
}

// Motion. Movement and size changes use a spring that slips a little past its place and settles (`spring`, `springSoft`); fades and colours never
// overshoot (`fx`). All of it is scaled by the palette's own motion number, so Settings > Motion (and Gaming mode) still rule.
var spring = [0.38, 1.21, 0.22, 1, 1, 1]            // the expressive spatial curve (the one Pal.qml used before it was toned down)
var springSoft = [0.34, 1.1, 0.28, 1, 1, 1]         // the same, for large things (a clock, a card)
var fx = [0.34, 0.8, 0.34, 1, 1, 1]                 // fades, colours: no overshoot
var accel = [0.3, 0, 0.8, 0.15, 1, 1]               // leaving
// a real damped spring from 0 to 1 over t = 0 .. 1 (about 7 % past 1 at t = 0.45, then settled). Used where a stagger needs one value per piece.
function springOut(t) { if (!(t > 0)) return 0; if (t >= 1) return 1; return 1 - Math.exp(-6 * t) * Math.cos(7 * t) }
// a duration scaled by the palette's motion number (the greeter's palette has no dMed / dSlow, so they are made here from the same tokens)
function ms(pal, base) { var m = pal && pal.motion !== undefined ? pal.motion : 1; return Math.round(base * m) }

// ---------------------------------------------------------------------------------------------------------------------------------------
// Your layouts: a saved layout is a snapshot of a layout the engine already knows { id u1.., name, base (classic|hearth|ledger|custom), parts, look, items }.
// Choosing one writes its base / parts / look / items into the normal loginLayout / loginParts / loginLook / loginItems (so the lock screen, the
// login manager and the python sync need nothing new) and remembers which one is active (opt.loginActive / opt.lockActive). Changing a ready-made
// layout (classic, hearth, ledger) makes a new saved layout at once; changing a saved one updates it. Library: opt.loginSaved, at most 12.
var maxSaved = 12
function cleanName(t, fb) {
    if (typeof t !== "string") return fb
    t = t.replace(/[\u0000-\u001f\u007f<>\\]/g, "").trim().slice(0, 24)
    return t === "" ? fb : t
}
function cleanParts(r) {
    var o = {}
    if (r && typeof r === "object") for (var i = 0; i < partIds.length; i++) if (typeof r[partIds[i]] === "boolean") o[partIds[i]] = r[partIds[i]]
    return o
}
function cleanLook(r) {
    var o = {}
    if (r && typeof r === "object") {
        if (r.clockScale !== undefined) o.clockScale = clamp(r.clockScale, 0.6, 1.5, 1)
        if (r.dim !== undefined) o.dim = Number(r.dim) < 0 ? -1 : clamp(r.dim, 0, 0.9, -1)
    }
    return o
}
function saved(opt) {
    var raw = opt && Array.isArray(opt.loginSaved) ? opt.loginSaved : [], out = [], used = {}
    for (var i = 0; i < raw.length && out.length < maxSaved; i++) {
        var r = raw[i]
        if (!r || typeof r !== "object" || typeof r.id !== "string" || !/^u[0-9]{1,4}$/.test(r.id) || used[r.id]) continue
        used[r.id] = true
        var base = layoutOf(r.base)
        out.push({ id: r.id, name: cleanName(r.name, "My layout"), base: base, parts: cleanParts(r.parts), look: cleanLook(r.look),
                   items: base === "custom" ? cleanItems(r.items, false) : [] })
    }
    return out
}
function savedOf(opt, id) { var l = saved(opt); for (var i = 0; i < l.length; i++) if (l[i].id === id) return l[i]; return null }
function activeId(opt, who) {                      // the saved layout in use on that screen ("" = a ready-made one)
    var id = opt ? opt[srcOf(opt, who) + "Active"] : ""
    return typeof id === "string" && savedOf(opt, id) ? id : ""
}
function newSavedId(opt) {
    var l = saved(opt), used = {}
    for (var i = 0; i < l.length; i++) used[l[i].id] = true
    for (var n = 1; n < 10000; n++) if (!used["u" + n]) return "u" + n
    return "u1"
}
function uniqueName(opt, want) {
    var l = saved(opt), used = {}
    for (var i = 0; i < l.length; i++) used[l[i].name] = true
    if (!used[want]) return want
    for (var n = 2; n < 100; n++) if (!used[want + " " + n]) return want + " " + n
    return want
}
// the state of one screen as a record (with `over` = { Parts, Look, Items } replacing what is in opt: the change that is about to be written)
function snapshot(opt, who, id, name, over) {
    var src = srcOf(opt, who), o = over || {}
    var base = layout(opt, who)
    var parts = o.Parts !== undefined ? o.Parts : (opt ? opt[src + "Parts"] : {})
    var look = o.Look !== undefined ? o.Look : (opt ? opt[src + "Look"] : {})
    var items = o.Items !== undefined ? o.Items : (opt ? opt[src + "Items"] : null)
    if (base === "classic" && src === "login" && (!parts || typeof parts !== "object" || Object.keys(parts).length === 0)) {
        // the classic login screen's part switches live in the older settings: copy what they say now
        var p = {}
        for (var k in legacy) if (opt && typeof opt[legacy[k]] === "boolean") p[k] = opt[legacy[k]]
        parts = p
    }
    return { id: id, name: name, base: base, parts: cleanParts(parts), look: cleanLook(look), items: base === "custom" ? cleanItems(items, false) : [] }
}
function withRecord(opt, rec) {                    // the library with this record added or replaced
    var l = saved(opt), done = false
    for (var i = 0; i < l.length; i++) if (l[i].id === rec.id) { l[i] = rec; done = true }
    if (!done && l.length < maxSaved) l.push(rec)
    return l
}
function withoutRecord(opt, id) { return saved(opt).filter(function (r) { return r.id !== id }) }
