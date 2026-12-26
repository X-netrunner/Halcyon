const assert = require("assert")
const adapter = new Function(require("fs").readFileSync(require("path").join(__dirname, "../quickshell/island/LucidBarAdapter.js"), "utf8").replace(/^.pragma.*$/m, "") + ";return { toLucid, lucidLayoutText }")()
const { toLucid } = adapter

const r = toLucid({ left: ["logo", "workspaces", "specials"], center: ["clock", "date", "clock#2"], right: ["status", "wifi", "numlock", "power"] })
assert.deepStrictEqual(r.layout, { left: ["start", "workspaces"], center: ["clock"], right: ["system", "power"] })
assert.deepStrictEqual(r.dropped, ["numlock"])
assert.deepStrictEqual(toLucid(null).layout, { left: [], center: [], right: [] })
console.log("ok   Halcyon bar layout maps to Lucid modules, duplicates merged, unknown elements reported")
