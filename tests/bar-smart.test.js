// The bar builder's brains (quickshell/island/BarSmart.js): node tests/bar-smart.test.js
const fs = require("fs"), path = require("path"), vm = require("vm")
const dir = path.join(__dirname, "..", "quickshell", "island")
const load = (f) => fs.readFileSync(path.join(dir, f), "utf8").replace(/^\.(pragma|import).*$/gm, "")
const blc = vm.createContext({})
vm.runInContext(load("BarLayout.js"), blc)
const bsc = vm.createContext({ BL: blc })
vm.runInContext(load("BarSmart.js"), bsc)
const aic = vm.createContext({ BL: blc, BS: bsc })
vm.runInContext(load("BarAi.js"), aic)
const BL = blc, BS = bsc, AI = aic

let bad = 0
const ok = (c, msg) => { if (!c) { bad++; console.log("FAIL " + msg) } }
const eq = (a, b, msg) => ok(JSON.stringify(a) === JSON.stringify(b), msg + "\n  got  " + JSON.stringify(a) + "\n  want " + JSON.stringify(b))

const widths = { logo: 30, workspaces: 140, specials: 80, music: 60, clock: 80, date: 90, stats: 220, status: 90, wifi: 20, bluetooth: 20, battery: 40, caffeine: 20, numlock: 36, focus: 60, bgapps: 36, power: 30 }
const ctx = { widthOf: k => widths[BL.baseOf(k)], screen: 1920, barH: 32, spacious: false }
const mk = (left, center, right, extra) => BL.normalize(Object.assign({ left, center, right }, extra))
const ids = l => BS.health(l, ctx).map(e => e.id)

eq(BL.normalize({ left: [], center: [], right: [], islands: true, joined: true }).islands, true, "islands survives a save")
eq(BL.normalize({ left: [], center: [], right: [], islands: true, joined: true }).joined, true, "joined survives a save")

const messy = mk(["clock", "power"], ["workspaces"], ["status", "logo", "stats"])
const t = BS.tidy(messy)
eq([t.left, t.center, t.right], [["logo", "workspaces"], ["clock"], ["stats", "status", "power"]], "tidy sorts into the usual places")
eq(BS.tidy(t), t, "tidy twice changes nothing")
eq(BL.keys(t).sort(), BL.keys(messy).sort(), "tidy keeps every element")

eq(BS.addSmart(mk(["workspaces"], [], ["power"]), "status").right, ["status", "power"], "status goes before power")
eq(BS.addSmart(mk([], [], ["status"], { shape: "rail", rv: 2 }), "clock").right, ["clock", "status"], "on a rail the clock sits above status")

eq(ids(BL.defaults()).filter(i => i === "overflow" || i === "status"), [], "the default layout has no problems")
ok(ids(mk([], [], [])).join() === "empty", "empty bar is flagged")
ok(ids(mk([], ["clock"], ["status", "wifi", "battery"])).includes("status"), "wifi and battery next to status are flagged")
ok(!ids(mk([], ["clock"], ["status", "bluetooth"], { statusBt: "hide" })).includes("status"), "bluetooth is fine when status hides it")

const huge = mk(["workspaces", "stats", "stats#2", "stats#3", "date"], ["clock", "music"], ["stats#4", "stats#5", "status"], { gap: 60 })
ok(ids(huge).includes("overflow"), "a bar longer than the screen is flagged")
const fixed = BS.fixAll(huge, ctx)
ok(BS.need(fixed, ctx) <= ctx.screen, "fix all makes it fit")
ok(BL.hasId(fixed, "workspaces") && BL.hasId(fixed, "status") && BL.hasId(fixed, "clock"), "the essentials survive")

const lop = mk(["workspaces"], ["clock"], ["stats", "date", "bgapps", "status"])
ok(BS.uneven(BS.balance(lop, ctx), ctx) < BS.uneven(lop, ctx), "balance evens the sides")
ok(BS.balance(lop, ctx).left.includes("workspaces"), "balance leaves workspaces where they are")

for (const p of BS.presets) {
    const l = BS.applyPreset(BL.defaults(), p.id)
    eq(BL.normalize(l).left.concat(l.center, l.right).length, p.left.length + p.center.length + p.right.length, "preset " + p.id + " keeps all its elements")
    ok(!BS.health(l, ctx).some(e => e.level !== "tip"), "preset " + p.id + " has no problems")
}

const d = BL.defaults()
eq(BS.decode(BS.encode(d)), BL.normalize(d), "a share code round-trips")
for (const junk of ["", "hello", "halcyon-bar:{", "halcyon-bar:{}", 'halcyon-bar:{"left":[],"center":[],"right":[]}', "halcyon-bar:null"])
    eq(BS.decode(junk), null, "junk code refused: " + junk)

const cmds = [{ title: "Add Clock" }, { title: "Balance the sides", words: "clock" }, { title: "Tidy the order" }]
eq(BS.search(cmds, "add cl").map(c => c.title), ["Add Clock"], "search needs every word")
eq(BS.search(cmds, "").length, 3, "empty search lists all")

// the clock stays in the middle and auto fit evens the two sides of it
const off = k => { const c = BS.autoFit(k, ctx); return [c, BS.uneven(c, ctx)] }
const [f, left] = off(mk(["workspaces"], ["music", "clock"], ["bgapps", "stats", "status"]))
ok(f.center.includes("clock") && left < BS.uneven(mk(["workspaces"], ["music", "clock"], ["bgapps", "stats", "status"]), ctx), "auto fit evens the sides")
ok(BL.stretchOf(f, "music") > 0, "the visualizer grows into the gap")
ok(BS.need(f, ctx) <= ctx.screen, "auto fit stays on the screen")
const g = BS.autoFit(mk(["clock"], [], ["status"]), ctx)
ok(g.center.includes("clock"), "auto fit brings the clock to the middle")
eq(BL.pinShift(mk([], ["clock"], []), ctx.widthOf, 16), 0, "a lone clock needs no shift")
eq(BL.pinShift(mk([], ["music", "clock"], []), ctx.widthOf, 16), -38, "music before the clock moves the row left")
// capsules never cross
const z = BL.zonePos(1000, 10, 200, 100, 200, 0, { left: 900, center: 0, right: -900 }, 20)
ok(z.left + 200 + 20 <= z.center && z.center + 100 + 20 <= z.right, "slid capsules stop before they meet")
eq(BL.zonePos(1000, 10, 200, 100, 200, 0, null, 20), { left: 10, center: 450, right: 790 }, "a joined bar is where it was")
const sp = BL.split(BL.defaults())
eq([sp.shape, sp.rstyle, BL.normalize(sp).left], ["rail", "split", BL.defaults().left], "splitting keeps the order")
// the model's answer is only ever a list of known actions
const r = AI.run(BL.normalize(BL.defaults()), [{ do: "room", element: "music", px: 9999 }, { do: "rm -rf" }, { do: "add", element: "nonsense" }, { do: "split" }], ctx)
eq([BL.stretchOf(r.layout, "music"), BL.isSplit(r.layout), r.done.length], [160, true, 2], "numbers are clamped and junk is skipped")
const r2 = AI.run(BL.normalize(BL.defaults()), [{ do: "room", element: "music", px: 48 }, { do: "autofit" }], ctx)
eq(BL.stretchOf(r2.layout, "music"), 48, "a size asked for by name survives auto fit")
eq(AI.parse("hello"), null, "a chatty answer is refused")
ok(AI.parse('<think>{}</think> {"actions":[],"why":""}') !== null, "thinking text is ignored")
eq(AI.pickModel([{ name: "nomic-embed", size: 1e8 }, { name: "a:14b", size: 9e9 }, { name: "b:7b", size: 4.7e9 }, { name: "c:1b", size: 1e9 }]), "b:7b", "the biggest model that fits")

console.log(bad ? bad + " failed" : "bar-smart: ok")
process.exit(bad ? 1 : 0)
