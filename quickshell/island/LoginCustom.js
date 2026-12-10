.pragma library
// The CUSTOM login layout: eleven pieces the user places, shows, hides and restyles (Login builder > Elements). This file is the one list of the pieces,
// their start values and the ONE check every host runs on what it is given (the lock screen, the greeter on theme.json, the builder): a piece that is not in
// the list is dropped, a number is clamped, a font / colour must be one of three words, a switch must be a real boolean. Nothing here can name a user,
// a session, a command or a path.
var ids = ["clock", "date", "avatar", "name", "field", "status", "session", "power", "wifi", "battery", "keyboard"]
var labels = { clock: "Clock", date: "Date", avatar: "Profile picture", name: "User name", field: "Password box", status: "Status line (hints, errors)",
               session: "Session (desktop)", power: "Sleep / restart / shut down", wifi: "Wi-Fi", battery: "Battery", keyboard: "Keyboard layout" }
var loginOnly = ["session", "keyboard"]          // the lock screen has no desktop to choose and no keyboard layouts
// what can be changed on each piece: s size, font, col colour, o opacity, up capitals, it italic, v the box style
var props = { clock: ["s", "font", "col", "o", "it"], date: ["s", "font", "col", "o", "up"], avatar: ["s", "o"], name: ["s", "font", "col", "o", "up"],
              field: ["s", "v", "o"], status: ["s", "font", "o"], session: ["s", "font", "col", "o", "up"], power: ["s", "font", "o", "up"],
              wifi: ["s", "font", "col", "o"], battery: ["s", "font", "col", "o"], keyboard: ["s", "font", "col", "o"] }
var fonts = ["ui", "serif", "mono"]
var cols = ["text", "accent", "muted"]
var DEF = {
    clock:    { on: true,  x: 0.5,  y: 0.2,  s: 1, font: "serif", col: "text",   o: 1, up: false, it: false, v: "pill" },
    date:     { on: true,  x: 0.5,  y: 0.31, s: 1, font: "ui",    col: "muted",  o: 1, up: false, it: false, v: "pill" },
    avatar:   { on: true,  x: 0.5,  y: 0.46, s: 1, font: "ui",    col: "text",   o: 1, up: false, it: false, v: "pill" },
    name:     { on: true,  x: 0.5,  y: 0.58, s: 1, font: "ui",    col: "text",   o: 1, up: false, it: false, v: "pill" },
    field:    { on: true,  x: 0.5,  y: 0.66, s: 1, font: "ui",    col: "text",   o: 1, up: false, it: false, v: "pill" },
    status:   { on: true,  x: 0.5,  y: 0.73, s: 1, font: "ui",    col: "muted",  o: 1, up: false, it: false, v: "pill" },
    session:  { on: true,  x: 0.12, y: 0.93, s: 1, font: "mono",  col: "accent", o: 1, up: true,  it: false, v: "pill" },
    power:    { on: true,  x: 0.88, y: 0.93, s: 1, font: "ui",    col: "muted",  o: 1, up: false, it: false, v: "pill" },
    wifi:     { on: false, x: 0.84, y: 0.06, s: 1, font: "mono",  col: "muted",  o: 1, up: false, it: false, v: "pill" },
    battery:  { on: false, x: 0.94, y: 0.06, s: 1, font: "mono",  col: "muted",  o: 1, up: false, it: false, v: "pill" },
    keyboard: { on: false, x: 0.12, y: 0.06, s: 1, font: "mono",  col: "muted",  o: 1, up: false, it: false, v: "pill" }
}
function clamp(v, a, b, d) { return (typeof v === "number" && isFinite(v)) ? Math.max(a, Math.min(b, v)) : d }
function one(id, raw) {
    var d = DEF[id], r = (raw && typeof raw === "object") ? raw : {}
    return {
        on: typeof r.on === "boolean" ? r.on : d.on,
        x: clamp(r.x, 0, 1, d.x), y: clamp(r.y, 0, 1, d.y),
        s: clamp(r.s, id === "field" ? 0.6 : 0.4, id === "field" ? 2.5 : 4, d.s),
        font: fonts.indexOf(r.font) >= 0 ? r.font : d.font,
        col: cols.indexOf(r.col) >= 0 ? r.col : d.col,
        o: clamp(r.o, 0.2, 1, d.o),
        up: typeof r.up === "boolean" ? r.up : d.up,
        it: typeof r.it === "boolean" ? r.it : d.it,
        v: (r.v === "pill" || r.v === "line") ? r.v : d.v
    }
}
function def(id) { return one(id, null) }
function norm(raw) {
    var o = {}, r = (raw && typeof raw === "object") ? raw : {}
    for (var i = 0; i < ids.length; i++) o[ids[i]] = one(ids[i], r[ids[i]])
    return o
}
