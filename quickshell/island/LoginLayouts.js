.pragma library
.import "LoginCustom.js" as LC
// The login / lock screen layouts: names, which parts each one draws, and how the settings are read.
// One file for the lock screen (Lock.qml), the login manager (greeter/shell.qml, a copy of this file) and the Login builder.
//   opt.loginLayout   classic | hearth | ledger | constellation | custom        (classic = the look from before, the default)
//   opt.loginParts    { clock, date, avatar, session, power, wifi, battery, keyboard, fingerprint }  booleans (only what was touched)
//   opt.loginLook     { clockScale 0.6-1.5, dim 0-0.9 (-1 = the layout's own) }
//   opt.loginSame     true (default): the lock screen uses the same layout / parts / look as the login screen
//   opt.lockLayout / lockParts / lockLook   the lock screen's own, used only while loginSame is false
// The greeter never trusts this file's data: scripts/halcyon-greeter.sh sync writes the values and shell.qml checks them again.

var ids = ["classic", "hearth", "ledger", "constellation", "custom"]
var names = { classic: "Classic", hearth: "Hearth", ledger: "Ledger", constellation: "Constellation", custom: "Custom" }
var blurbs = {
    classic: "The look from before: centred clock, picture, name and a pill.",
    hearth: "No card. A huge clock bottom left, one line to type on bottom right.",
    ledger: "A plain monospace form, key hints and an outlined clock.",
    constellation: "People are stars; the password box grows under yours.",
    custom: "Yours: place, show, hide and restyle every piece, like widgets. Open Elements and drag in the preview."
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
    custom: []                                   // the Custom layout has its own Elements list (LoginCustom.js)
}
// the older switches (Settings > Login screen): used for the classic layout, and as the start value of a part nobody touched
var legacy = { clock: "greeterClock", avatar: "greeterAvatar", session: "greeterSession", power: "greeterPower", wifi: "greeterWifi", battery: "greeterBattery" }
var defLogin = { clock: true, date: true, avatar: true, session: true, power: true, wifi: false, battery: false, keyboard: true, fingerprint: true }
var defLock = { clock: true, date: true, avatar: true, session: true, power: true, wifi: true, battery: true, keyboard: true, fingerprint: true }
var layoutDim = { classic: 0, hearth: 0.15, ledger: 0.45, constellation: 0.1, custom: 0.1 }

function layoutOf(v) { return ids.indexOf(v) >= 0 ? v : "classic" }
function clamp(v, a, b, d) { return (typeof v === "number" && isFinite(v)) ? Math.max(a, Math.min(b, v)) : d }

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
function parts(opt, who) { var o = {}; for (var i = 0; i < partIds.length; i++) o[partIds[i]] = partOn(opt, who, partIds[i]); return o }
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

// the Custom layout's pieces for a screen, already checked (LoginCustom.js), and what to write to change one
function custom(opt, who) { return LC.norm(opt ? opt[srcOf(opt, who) + "Custom"] : null) }
function setElement(opt, who, id, patch) {
    var src = srcOf(opt, who), cur = custom(opt, who), e = {}, k
    for (k in cur[id]) e[k] = cur[id][k]
    for (k in patch) e[k] = patch[k]
    cur[id] = e
    return [src + "Custom", cur]
}
