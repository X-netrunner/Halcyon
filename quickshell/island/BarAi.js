.pragma library
.import "BarLayout.js" as BL
.import "BarSmart.js" as BS

// The bar builder's local model. The model only picks actions from the fixed list below; the pixel arithmetic is done by
// BarSmart / BarLayout, and every number is clamped there. Nothing the model writes is run or saved as it is.

var places = ["left", "center", "right"]
var verbs = ["autofit", "room", "add", "remove", "move", "spacing", "split", "join", "icons", "center_clock", "tidy", "balance"]

var schema = {
    type: "object",
    properties: {
        actions: { type: "array", maxItems: 8, items: { type: "object", properties: {
            "do": { type: "string", "enum": verbs },
            element: { type: "string" },
            place: { type: "string", "enum": places },
            what: { type: "string", "enum": ["gap", "edge", "clear"] },
            px: { type: "number" },
            value: { type: "string" }
        }, required: ["do"] } },
        why: { type: "string" }
    },
    required: ["actions", "why"]
}

function system() {
    return "You arrange a desktop status bar. Reply with JSON only: {\"actions\":[...],\"why\":\"one short sentence\"}.\n"
        + "Actions:\n"
        + "autofit: clock in the exact centre and both sides evened out (use it for 'balance it', 'make it look better')\n"
        + "room {element, px}: extra length on EACH side of an element, 0 to 64 (music: 0 to 160, makes the visualizer longer)\n"
        + "add {element, place?} / remove {element} / move {element, place}\n"
        + "spacing {what: gap|edge|clear, px}: gap = between elements, edge = bar ends, clear = around the middle\n"
        + "split / join: separate capsules, or one bar\n"
        + "icons {value: solid|classic}\n"
        + "center_clock {value: on|off}\n"
        + "tidy / balance\n"
        + "Keep the clock centred unless asked not to. Do only what was asked, with as few actions as possible."
}

function describe(l, ctx) {
    var side = function (z) { return l[z].map(function (k) { return BL.baseOf(k) + "(" + Math.round(ctx.widthOf(k)) + "px" + (BL.roomOf(l, k) ? ",room " + BL.roomOf(l, k) : "") + ")" }).join(" ") || "-" }
    return "left: " + side("left") + "\ncenter: " + side("center") + "\nright: " + side("right")
        + "\nbar: " + (BL.isSplit(l) ? "split" : l.shape) + " on the " + l.side + " edge, screen " + Math.round(ctx.screen) + "px"
        + "\nimbalance (left minus right): " + Math.round(BS.tilt(l, ctx)) + "px"
        + "\nelement names: " + BL.catalog.map(function (c) { return c.id }).join(", ")
}

function request(model, l, ctx, text) {
    return { model: model, stream: false, think: false, format: schema, keep_alive: "30s", options: { temperature: 0.1 },
             messages: [{ role: "system", content: system() }, { role: "user", content: describe(l, ctx) + "\n\nRequest: " + String(text).slice(0, 400) }] }
}

function parse(content) {
    var s = String(content || "").replace(/<think>[\s\S]*?<\/think>/g, "")
    var a = s.indexOf("{"), b = s.lastIndexOf("}")
    if (a < 0 || b <= a) return null
    try {
        var o = JSON.parse(s.substring(a, b + 1))
        return Array.isArray(o.actions) ? o : null
    } catch (e) { return null }
}

// -> { layout, done: [what was done] }. Anything that does not make sense is skipped.
function run(l, actions, ctx) {
    var o = l, done = []
    var find = function (id) { return BL.keys(o).filter(function (k) { return BL.baseOf(k) === id })[0] }
    var did = function (next, text) { if (!BS.same(next, o)) { o = next; done.push(text) } }
    // autofit goes first, so a size or place that was asked for by name is not undone by it
    var list = actions.slice(0, 8).sort(function (x, y) { return (x && x["do"] === "autofit" ? 0 : 1) - (y && y["do"] === "autofit" ? 0 : 1) })
    for (var i = 0; i < list.length; i++) {
        var a = list[i] || {}, verb = a["do"]
        var id = String(a.element || "").toLowerCase(), key = find(id), known = BL.catalog.some(function (c) { return c.id === id })
        var name = known ? BL.shortOf(id) : ""
        var px = Number(a.px), hasPx = a.px !== undefined && !isNaN(px)
        var place = places.indexOf(a.place) >= 0 ? a.place : ""
        if (verb === "autofit") did(BS.autoFit(o, ctx), "fitted around the clock")
        else if (verb === "room" && key && hasPx) { var v = BL.snapPad(px, BL.roomMax(key)); did(BL.setRoom(o, key, v), name + " room " + v + " px") }
        else if (verb === "add" && known && !key) did(place ? BL.insert(o, id, place, o[place].length) : BS.addSmart(o, id), "added " + name)
        else if (verb === "remove" && key) did(BL.remove(o, key), "removed " + name)
        else if (verb === "move" && key && place) did(BL.place(o, key, place, o[place].length), "moved " + name + " " + place)
        else if (verb === "spacing" && BL.padKeys.indexOf(a.what) >= 0 && hasPx) did(BL.setNum(o, a.what, px), a.what + " spacing " + BL.num(px, BL.padMax[a.what]) + " px")
        else if (verb === "split") did(BL.split(o), "split into capsules")
        else if (verb === "join") did(BL.join(o), "joined into one bar")
        else if (verb === "icons" && (a.value === "solid" || a.value === "classic")) did(BL.setFlag(o, "icons", a.value), a.value + " icons")
        else if (verb === "center_clock") did(BL.setFlag(o, "centerClock", a.value !== "off"), a.value === "off" ? "clock moves with the middle" : "clock centred")
        else if (verb === "tidy") did(BS.tidy(o), "tidied")
        else if (verb === "balance") did(BS.balance(o, ctx), "balanced")
    }
    return { layout: o, done: done }
}

// for a 6 GB card: the biggest installed chat model that still fits beside the desktop, else the smallest there is
function pickModel(list) {
    var chat = (list || []).filter(function (m) { return !/embed|whisper|rerank|guard/i.test(m.name) })
    if (!chat.length) return ""
    var fit = chat.filter(function (m) { return m.size <= 5.3e9 }).sort(function (a, b) { return b.size - a.size })
    return fit.length ? fit[0].name : chat.sort(function (a, b) { return a.size - b.size })[0].name
}
