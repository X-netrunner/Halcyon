// The launcher's plain-JS logic (quickshell/island/LauncherLogic.js): node tests/launcher-logic.test.js
// It is a QML library (".pragma library"), plain JS otherwise, so it loads here with the pragma line removed.
const fs = require("fs"), path = require("path"), vm = require("vm")
const file = path.join(__dirname, "..", "quickshell", "island", "LauncherLogic.js")
const src = fs.readFileSync(file, "utf8").replace(/^\.pragma library.*$/m, "")
const ctx = {}
vm.createContext(ctx)
vm.runInContext(src + "\nthis.L = { entry, prepare, fuzzyScore, match, search, newUsage, bump, score, clearApps, recents, letterOf, sortAZ, chips, catIdsOf, inCat, usedChips, pack, navigate, nextSection, scrollFor, pinsClean, isPinned, pinAdd, pinRemove, pinMove, pinned, dropSlot, menuRows, newWindowAction, iconPx, tileFor, colsFor, sections }", ctx)
const L = ctx.L

let bad = 0
const eq = (a, b, msg) => { if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; console.log("FAIL " + msg + "\n  got  " + JSON.stringify(a) + "\n  want " + JSON.stringify(b)) } }
const ok = (c, msg) => { if (!c) { bad++; console.log("FAIL " + msg) } }

const app = (id, name, extra) => L.entry(Object.assign({ id, name }, extra || {}))
const names = list => list.map(e => e.name)

// ---- an entry is plain data, whatever the desktop file had
{
  const e = L.entry({ id: "a.desktop", name: "A", genericName: "Gen", comment: "Cmt", keywords: ["x", " y ", ""], categories: "Network;WebBrowser;" })
  eq(e.keywords, ["x", "y"], "keywords are trimmed, empties dropped")
  eq(e.categories, ["Network", "WebBrowser"], "a ';' separated string becomes a list")
  eq(L.entry({ name: "N" }).id, "N", "no id: the name stands in")
  eq(L.entry({ id: "z" }).keywords, [], "no keywords: an empty list")
}

// ---- fuzzy: letters in order, tighter and earlier is better, 0 = no
ok(L.fuzzyScore("frx", "firefox") > 0, "f-r-x is inside firefox")
eq(L.fuzzyScore("xf", "firefox"), 0, "order matters")
ok(L.fuzzyScore("fire", "firefox") > L.fuzzyScore("fiex", "firefox"), "letters together score higher")
ok(L.fuzzyScore("fi", "firefox") > L.fuzzyScore("fx", "firefox"), "earlier and together beats spread out")

// ---- match tiers
{
  const t = (e, q) => L.match(e, q).tier
  const ff = app("firefox", "Firefox", { genericName: "Web Browser", keywords: ["internet", "www"], comment: "Browse the web" })
  const vs = app("code", "Visual Studio Code")
  eq(t(ff, "firefox"), 100, "exact name")
  eq(t(ff, "fire"), 90, "name prefix")
  eq(t(vs, "studio"), 80, "a word of the name starts with it")
  eq(t(vs, "vsc"), 75, "initials")
  eq(t(ff, "efo"), 60, "inside the name")
  eq(t(ff, "brow"), 50, "generic name word prefix")
  eq(t(ff, "www"), 50, "keyword word prefix")
  eq(t(ff, "rowser"), 40, "inside the generic name")
  eq(t(ff, "the web"), 30, "inside the comment")
  ok(t(ff, "frx") >= 10 && t(ff, "frx") <= 25, "fuzzy on the name")
  eq(t(ff, "zzz"), 0, "no match")
  eq(t(ff, "f"), 90, "one letter still prefix-matches")
  ok(t(app("a", "Alpha"), "ah") >= 10, "two letters in order are a fuzzy match (a...h)")
  eq(t(app("b", "Beta"), "x"), 0, "one letter is never fuzzy")
  eq(t(ff, ""), 1, "empty query matches everything weakly")
  eq(t(app("e", "Éditeur"), "é"), 90, "accented first letter still prefix-matches")
}

// ---- search: best match first; usage beats detail inside a tier; hidden and categories filter
{
  const list = [
    app("files", "Files", { categories: ["System", "FileManager"] }),
    app("firefox", "Firefox", { categories: ["Network", "WebBrowser"] }),
    app("fire-tv", "Fire TV", { categories: ["AudioVideo", "Video"] }),
    app("gimp", "GIMP", { categories: ["Graphics"], keywords: ["image", "photo"] }),
    app("steam", "Steam", { categories: ["Game"] })
  ]
  const st = L.newUsage()
  for (let i = 0; i < 5; i++) L.bump(st, "firefox", 0.97)
  const so = id => L.score(st, id, 0.97)
  eq(names(L.search(list, "fi", { scoreOf: so })).slice(0, 3), ["Firefox", "Files", "Fire TV"], "same tier: the one you use most first, then closer match, then name")
  eq(names(L.search(list, "fi", {})), ["Files", "Fire TV", "Firefox"], "no usage: shorter name, then name")
  eq(names(L.search(list, "photo", {})), ["GIMP"], "keywords are searched")
  eq(names(L.search(list, "firefox", { scoreOf: id => id === "files" ? 99 : 0 })), ["Firefox"], "an exact name is not beaten by usage of another")
  eq(names(L.search(list, "", { cat: "games" })), ["Steam"], "a category chip filters")
  eq(names(L.search(list, "fi", { cat: "internet" })), ["Firefox"], "chip and query together")
  eq(names(L.search(list, "fire", { hidden: e => e.id === "fire-tv" })), ["Firefox"], "hidden apps are left out")
  eq(names(L.search(list, "fire", { hidden: e => e.id === "fire-tv", includeHidden: true })).length, 2, "...unless the dot mode asks for them")
  eq(L.search(list, "   ", {}).length, 5, "blank = everything")
}

// ---- usage: same numbers as the launcher always had
{
  const st = L.newUsage()
  L.bump(st, "a", 0.97)
  eq(L.score(st, "a", 0.97), 1, "one launch = 1")
  L.bump(st, "b", 0.97)          // serial 2
  eq(Math.round(L.score(st, "a", 0.97) * 1e6), Math.round(0.97 * 1e6), "one launch of something else later: 0.97")
  L.bump(st, "a", 0.97)          // serial 3: a = 1*0.97^2 + 1
  eq(Math.round(L.score(st, "a", 0.97) * 1e6), Math.round((0.97 * 0.97 + 1) * 1e6), "two launches of a")
  eq(L.score(st, "nope", 0.97), 0, "never launched = 0")
  L.bump(st, "cmd:settings", 0.97)
  L.clearApps(st)
  eq(L.score(st, "a", 0.97), 0, "clear history forgets the apps")
  ok(L.score(st, "cmd:settings", 0.97) > 0, "...but keeps the commands' counts")
}

// ---- recents: what you actually launch, best first, pins not repeated
{
  const list = ["a", "b", "c", "d", "e"].map(x => app(x, x.toUpperCase()))
  const sc = { a: 5, b: 0.01, c: 3, d: 0, e: 3 }
  eq(names(L.recents(list, id => sc[id], 10, {})), ["A", "C", "E"], "unused (and barely used) apps are not recent; ties by name")
  eq(names(L.recents(list, id => sc[id], 2, {})), ["A", "C"], "limit")
  eq(names(L.recents(list, id => sc[id], 10, { a: true })), ["C", "E"], "excluded (pinned) apps are skipped")
  eq(L.recents(list, () => 0, 6, {}), [], "nothing launched yet: nothing recent")
  eq(L.recents(list, id => sc[id], 0, {}), [], "limit 0")
}

// ---- A-Z
{
  eq(L.letterOf("Firefox"), "F", "letter")
  eq(L.letterOf("firefox"), "F", "lower case letter")
  eq(L.letterOf("Éditeur"), "E", "accented letter")
  eq(L.letterOf("7-Zip"), "#", "digit = #")
  eq(L.letterOf("  Zed"), "Z", "leading space")
  eq(L.letterOf(""), "#", "empty = #")
  eq(L.letterOf("Ünal"), "U", "umlaut")
  eq(names(L.sortAZ([app("1", "zed"), app("2", "Alpha"), app("3", "beta"), app("4", "Ägir")])), ["Ägir", "Alpha", "beta", "zed"], "case- and accent-insensitive A-Z (Ä sorts as A)")
}

// ---- categories -> chips
{
  const ff = app("ff", "Firefox", { categories: ["Network", "WebBrowser", "GTK"] })
  const gm = app("gm", "Game", { categories: ["Game", "ArcadeGame"] })
  const none = app("n", "Plain")
  eq(L.catIdsOf(ff), ["internet"], "Network + WebBrowser = Internet once")
  eq(L.catIdsOf(gm), ["games"], "Game")
  eq(L.catIdsOf(none), [], "no category = only in All")
  const multi = app("m", "Multi", { categories: ["AudioVideo", "Network", "Development"] })
  eq(L.catIdsOf(multi).slice().sort(), ["dev", "internet", "media"], "an app can sit in several chips")
  ok(L.catIdsOf(multi).length === 3, "three chips for three categories")
  eq(L.usedChips([ff, gm, none]).map(c => c.id), ["all", "internet", "games"], "empty chips are hidden, All leads, order is fixed")
  eq(L.usedChips([]).map(c => c.id), ["all"], "no apps: only All")
  eq(L.usedChips([ff, gm, none])[0].n, 3, "All counts every app")
  ok(L.inCat(ff, "all") && L.inCat(ff, "internet") && !L.inCat(ff, "games"), "inCat")
  eq(L.catIdsOf(app("x", "X", { categories: ["Education"] })), ["office"], "Education is under Office")
  eq(L.catIdsOf(app("y", "Y", { categories: ["TerminalEmulator", "System"] })), ["system"], "Terminal = System")
}

// ---- pack: rows, headers, a flat list, pixel offsets
const secs = [
  { key: "pins", title: "Pinned", items: ["p1", "p2", "p3"].map(x => app(x, x)) },
  { key: "az:A", title: "A", letter: "A", items: ["a1", "a2", "a3", "a4", "a5"].map(x => app(x, x)) },
  { key: "az:B", title: "B", letter: "B", items: ["b1"].map(x => app(x, x)) },
  { key: "none", title: "X", items: [] }
]
const PK = { cols: 3, tileH: 80, headH: 24, gap: 8 }
const lay = L.pack(secs, PK)
{
  eq(lay.flat.length, 9, "every tile is in the flat list, empty sections are dropped")
  eq(lay.rows.map(r => r.kind), ["head", "tiles", "head", "tiles", "tiles", "head", "tiles"], "head, tiles ... per section")
  eq(lay.rows.map(r => r.y), [0, 24, 104, 136, 216, 296, 328], "y offsets: the first title has no gap above, later ones have 8 (inside the title row)")
  eq(lay.height, 408, "total height")
  eq(lay.secStarts, [0, 3, 8], "first flat index of every section")
  eq(lay.letters.map(l => [l.letter, l.y, l.flat]), [["A", 104, 3], ["B", 296, 8]], "the letter index points at its title row")
  eq(lay.flat.map(f => f.col).join(""), "012" + "012" + "01" + "0", "columns")
  eq(lay.rows[4].count, 2, "a short last row")
  eq(lay.byKey["h:az:A"].y, 104, "a row is found by its key")
  eq(Object.keys(lay.byKey).length, lay.rows.length, "every row has its own key")
  eq(L.pack([], PK).flat.length, 0, "nothing in, nothing out")
  eq(L.pack(secs, { cols: 0, tileH: 80, headH: 24 }).cols, 1, "cols is at least one")
  const list = L.pack(secs, { cols: 1, tileH: 48, headH: 24, gap: 8 })
  eq(list.rows.filter(r => r.kind === "tiles").length, 9, "a list is one tile per row")
  const noTitle = L.pack([{ key: "r", items: [app("x", "x")] }], PK)
  eq(noTitle.rows.map(r => r.kind), ["tiles"], "no title, no header row (search results)")
}

// ---- navigate: arrows over the grid
{
  eq(L.navigate(lay, 0, "right"), 1, "right")
  eq(L.navigate(lay, 8, "right"), 8, "right at the end stays")
  eq(L.navigate(lay, 0, "left"), 0, "left at the start stays")
  eq(L.navigate(lay, 2, "right"), 3, "right wraps onto the next row / section, in reading order")
  eq(L.navigate(lay, 1, "down"), 4, "down from pinned col 1 goes to the next section's same column")
  eq(L.navigate(lay, 4, "down"), 7, "down inside a section")
  eq(L.navigate(lay, 7, "down"), 8, "down onto a short row clamps the column")
  eq(L.navigate(lay, 8, "down"), 8, "down at the end stays")
  eq(L.navigate(lay, 6, "up"), 3, "up inside a section")
  eq(L.navigate(lay, 3, "up"), 0, "up crosses a title row into the section above")
  eq(L.navigate(lay, 1, "up"), 1, "up at the top stays")
  eq(L.navigate(lay, 8, "up"), 6, "up from b1 skips its title and lands on the short row above (col 0)")
  eq(L.navigate(lay, -1, "down"), 0, "no selection: start at the first")
  eq(L.navigate(L.pack([], PK), 0, "down"), -1, "empty view: no selection")
}

// ---- sections: Tab
{
  eq(L.nextSection(lay, 0, 1), 3, "Tab: next section")
  eq(L.nextSection(lay, 4, 1), 8, "Tab from the middle of a section")
  eq(L.nextSection(lay, 8, 1), 0, "Tab wraps")
  eq(L.nextSection(lay, 0, -1), 8, "Shift+Tab wraps back")
  eq(L.nextSection(lay, 4, -1), 0, "Shift+Tab from the middle of a section: the section before")
  eq(L.nextSection(L.pack([], PK), 0, 1), -1, "no sections")
}

// ---- scrolling to the selection
{
  eq(L.scrollFor(lay, 0, 0, 200, 8), 0, "already in view")
  eq(L.scrollFor(lay, 8, 0, 200, 8), 208, "scroll down so the last row shows with room (and no further than the end)")
  eq(L.scrollFor(lay, 3, 300, 100, 8), 96, "scroll up: the title row above the first row stays in view")
  eq(L.scrollFor(lay, 3, 0, 140, 8), 84, "scrolling down to the first row of a section keeps its title in view when there is room")
  eq(L.scrollFor(lay, 0, 50, 200, 8), 0, "never above 0")
  ok(L.scrollFor(lay, 8, 0, 1000, 8) === 0, "a view taller than the content does not scroll")
}

// ---- pins
{
  eq(L.pinsClean(["a", "", "b", "a", null]), ["a", "b"], "pins: no empties, no repeats")
  eq(L.pinsClean(undefined), [], "no pins")
  eq(L.pinAdd(["a"], "b"), ["a", "b"], "pin adds at the end")
  eq(L.pinAdd(["a", "b"], "a"), ["a", "b"], "pinning twice does nothing")
  eq(L.pinRemove(["a", "b", "c"], "b"), ["a", "c"], "unpin")
  eq(L.pinMove(["a", "b", "c", "d"], 3, 0), ["d", "a", "b", "c"], "move to the front")
  eq(L.pinMove(["a", "b", "c", "d"], 0, 2), ["b", "c", "a", "d"], "move forward")
  eq(L.pinMove(["a", "b"], 5, 0), ["a", "b"], "a wrong index changes nothing")
  eq(L.pinMove(["a", "b", "c"], 0, 99), ["b", "c", "a"], "a target past the end clamps")
  ok(L.isPinned(["a"], "a") && !L.isPinned(["a"], "b"), "isPinned")
  const byId = { a: app("a", "A"), c: app("c", "C") }
  eq(names(L.pinned(byId, ["c", "gone", "a"], null)), ["C", "A"], "uninstalled pins are not drawn (but stay saved) and order is kept")
  eq(names(L.pinned(byId, ["c", "a"], { c: true })), ["A"], "hidden pins are not drawn")
}

// ---- dropping a dragged pin
{
  const o = { cols: 3, cellW: 100, tileH: 80, top: 24, count: 7 }
  eq(L.dropSlot(10, 30, o), 0, "top left")
  eq(L.dropSlot(250, 30, o), 2, "top right")
  eq(L.dropSlot(150, 120, o), 4, "second row, middle")
  eq(L.dropSlot(250, 200, o), 6, "last row clamps to the last pin")
  eq(L.dropSlot(-50, -50, o), 0, "outside above-left clamps")
  eq(L.dropSlot(999, 999, o), 6, "outside below-right clamps")
  eq(L.dropSlot(10, 10, { cols: 3, cellW: 100, tileH: 80, top: 24, count: 0 }), -1, "no pins, no slot")
}

// ---- the app's tiny menu
{
  const mgr = [
    { id: "kill", label: "Force quit", danger: true, confirm: true },
    { id: "uninstall", label: "Uninstall", danger: true, confirm: false },
    { id: "debug", label: "Run with debug output" },
    { id: "hide", label: "Hide from launcher" }
  ]
  const acts = [{ name: "New Window", id: "new-window", ref: "r1" }, { name: "New Private Window", id: "private", ref: "r2" }, { name: "Compose", id: "compose", ref: "r3" }]
  const nw = L.newWindowAction(acts)
  eq(nw && nw.id, "new-window", "the desktop's own New Window action is found; a private window is not 'new window'")
  const ids = rows => rows.map(r => r.id)
  const base = L.menuRows({ pinned: false, running: false, actions: [], mgr: [], newWindow: null })
  eq(ids(base), ["__open", "__pin"], "an app with nothing else: Open, Pin")
  eq(ids(L.menuRows({ pinned: true, running: false, actions: [], mgr: [], newWindow: null })), ["__open", "__unpin"], "pinned: Unpin")
  const full = L.menuRows({ pinned: false, running: true, actions: acts, mgr, newWindow: nw, moreOpen: false })
  eq(ids(full), ["__open", "__pin", "__newwin", "__act:1", "__act:2", "hide", "uninstall", "__more"], "tiny menu: main rows first, the rest folded under More")
  eq(full.find(r => r.id === "__newwin").ref, "r1", "Open new window uses the app's own action")
  eq(full.find(r => r.id === "uninstall").confirm, true, "uninstall always asks twice")
  eq(full.find(r => r.id === "uninstall").danger, true, "uninstall is red")
  eq(full.find(r => r.id === "hide").label, "Hide from menu", "hide label")
  const more = L.menuRows({ pinned: false, running: true, actions: [], mgr, newWindow: null, moreOpen: true })
  eq(ids(more), ["__open", "__pin", "__newwin", "hide", "uninstall", "__more", "kill", "debug"], "More lists what is left, nothing is lost")
  eq(more.find(r => r.id === "__more").label, "Less", "More turns into Less")
  eq(ids(L.menuRows({ pinned: false, running: true, actions: [], mgr: [], newWindow: null })), ["__open", "__pin", "__newwin"], "a running app can open another window")
  eq(ids(L.menuRows({ pinned: false, running: false, actions: [], mgr: [{ id: "unhide", label: "Show in launcher" }], newWindow: null })), ["__open", "__pin", "unhide"], "a hidden app offers Show")
  eq(L.menuRows({ pinned: false, running: false, actions: [], mgr: [{ id: "unhide" }], newWindow: null })[2].label, "Show in menu", "unhide label")
  eq(L.newWindowAction([]), null, "no actions")
  eq(L.newWindowAction(undefined), null, "no actions list")
  eq(L.newWindowAction([{ name: "New Incognito Window", id: "x" }]), null, "incognito is not a plain new window")
}

// ---- sizes
{
  eq(L.iconPx("s"), 40, "small")
  eq(L.iconPx("l"), 64, "large")
  eq(L.iconPx("bogus"), 48, "unknown = medium")
  const t = L.tileFor("m", "grid")
  eq(t, { icon: 48, cellW: 88, tileH: 88 }, "medium grid tile")
  ok(Number.isInteger(t.cellW) && Number.isInteger(t.tileH), "whole pixels")
  eq(L.tileFor("l", "list").icon, 40, "a list: large icons are 40")
  eq([L.tileFor("s", "list").icon, L.tileFor("m", "list").icon], [32, 32], "a list: small and medium icons are 32")
  eq(L.tileFor("m", "list").tileH, 48, "a list row is 48 px for 32 px icons")
  eq(L.colsFor(528, 88), 6, "six tiles in 528")
  eq(L.colsFor(10, 88), 1, "at least one")
  for (const k of ["s", "m", "l"]) {
    const x = L.tileFor(k, "grid")
    ok((x.tileH - x.icon) % 4 === 0 && x.cellW % 4 === 0, k + ": paddings stay on the 4 px scale")
  }
}

// ---- the default view
{
  const mk = (id, name, cats) => app(id, name, { categories: cats || [] })
  const list = [mk("z", "Zed"), mk("a", "Alpha"), mk("b", "Beta"), mk("c", "Calc"), mk("d", "Delta"), mk("h", "Hidden")]
  const sc = { c: 4, d: 2, z: 1 }
  const base = { pins: ["b", "gone"], scoreOf: id => sc[id] || 0, hidden: e => e.id === "h", cat: "all", showRecents: true, recentN: 2 }
  const s = L.sections(list, base)
  eq(s.map(x => x.key), ["pins", "recent", "az:A", "az:B", "az:C", "az:D", "az:Z"], "Pinned, Recent, then A-Z (hidden apps left out)")
  eq(names(s[0].items), ["Beta"], "an uninstalled pin is skipped")
  eq(names(s[1].items), ["Calc", "Delta"], "recents by use, limited")
  eq(s[2].items[0].name, "Alpha", "A-Z lists everything, pinned apps included")
  eq(s.some(x => x.items.some(e => e.id === "h")), false, "hidden apps are not listed")
  eq(L.sections(list, Object.assign({}, base, { showRecents: false })).map(x => x.key)[1], "az:A", "recents off")
  eq(L.sections(list, Object.assign({}, base, { includeHidden: true })).some(x => x.items.some(e => e.id === "h")), true, "the dot mode lists hidden apps")
  const games = L.sections([mk("g", "Game", ["Game"]), mk("o", "Other")], Object.assign({}, base, { pins: [], cat: "games" }))
  eq(games.map(x => x.key), ["az:G"], "a chip: one A-Z list, no Pinned / Recent")
  eq(L.sections(list, Object.assign({}, base, { pins: [] })).map(x => x.key)[0], "recent", "no pins: no Pinned section")
  eq(L.sections([], base), [], "no apps")
  const pre = L.sortAZ(list)
  eq(L.sections(list, Object.assign({}, base, { sorted: pre })).map(x => x.key), s.map(x => x.key), "a list that is sorted once gives the same sections")
  eq(L.sections(list, Object.assign({}, base, { sorted: pre, cat: "games" })).length, 0, "...and a chip with no apps gives nothing")
  eq(L.sections([mk("n", "7-Zip")], Object.assign({}, base, { pins: [] }))[0].letter, "#", "digits go under #")
}

// ---- 600 apps stay quick
{
  const big = []
  for (let i = 0; i < 600; i++) big.push(app("app" + i, "Application " + String.fromCharCode(65 + (i % 26)) + i, { keywords: ["kw" + i], categories: ["Utility"] }))
  const t0 = Date.now()
  for (let k = 0; k < 20; k++) { L.search(big, "app", {}); L.search(big, "xq9", {}); L.sections(big, { pins: [], scoreOf: () => 0 }) }
  const per = (Date.now() - t0) / 60
  ok(per < 25, "600 apps: a search / a full A-Z list takes " + per.toFixed(1) + " ms (limit 25)")
  const lay2 = L.pack(L.sections(big, { pins: [], scoreOf: () => 0 }), { cols: 6, tileH: 88, headH: 24, gap: 8 })
  eq(lay2.flat.length, 600, "all 600 are in the layout")
}

console.log(bad ? bad + " problem(s)" : "launcher logic: matching, ranking, usage, recents, A-Z, chips, grid, pins, menu rows and sizes all behave")
process.exit(bad ? 1 : 0)
