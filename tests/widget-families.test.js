// Tests for the widget style families in quickshell/island/WidgetData.js (plain JS, no Qt needed).
//   node tests/widget-families.test.js
const fs = require("fs"), path = require("path"), vm = require("vm"), assert = require("assert")
const file = path.join(__dirname, "..", "quickshell", "island", "WidgetData.js")
const src = fs.readFileSync(file, "utf8").replace(/^\.pragma library.*$/m, "")
const ctx = {}
vm.createContext(ctx)
vm.runInContext(src + "\nthis.WD = { families, familyKeys, familyDefault, familyOf, familyLook, applyFamily, look, add, find, lookDefaults };", ctx)
const WD = ctx.WD
let n = 0
function t(name, fn) { fn(); n++; console.log("ok  " + name) }

t("ten families: six common, four unique to Halcyon", () => {
  assert.strictEqual(WD.families.length, 10)
  assert.strictEqual(WD.families.filter(f => f.common).length, 6)
  assert.strictEqual(new Set(WD.families.map(f => f.id)).size, 10)
})
t("every family sets every family key it owns to a valid value", () => {
  for (const f of WD.families) {
    const l = WD.familyLook(f.id, null)
    assert.strictEqual(l.family, f.id)
    for (const k of Object.keys(f.look)) assert.ok(WD.familyKeys.includes(k), f.id + "." + k)
    assert.ok(["glass", "solid", "clear", "outline", "pill"].includes(l.surface), f.id)
  }
})
t("one family is fully transparent: no box, no border, no shadow, halo on", () => {
  const l = WD.familyLook("transparent", null)
  assert.strictEqual(l.surface, "clear"); assert.strictEqual(l.op, 0)
  assert.strictEqual(l.border, false); assert.strictEqual(l.shadow, false); assert.strictEqual(l.glow, false)
  assert.strictEqual(l.halo, true)
})
t("the rest of the table holds", () => {
  const g = id => WD.familyLook(id, null)
  assert.strictEqual(g("glass").radius, 22); assert.strictEqual(g("material").radius, 24); assert.strictEqual(g("material").border, false)
  assert.strictEqual(g("flat").radius, 8); assert.strictEqual(g("bento").radius, 18); assert.strictEqual(g("bento").shine, true)
  assert.strictEqual(g("capsule").surface, "pill"); assert.strictEqual(g("capsule").radius, 999)
  assert.strictEqual(g("terminal").font, "mono"); assert.strictEqual(g("terminal").radius, 0)
  assert.strictEqual(g("neon").glow, true); assert.strictEqual(g("neon").shadow, false)
  assert.strictEqual(g("paper").font, "serif"); assert.strictEqual(g("paper").fill, "paper")
})
t("paddings come from the shared scale (8 / 12 / 16 / 24) or the 4 px of the box-less one", () => {
  for (const f of WD.families) assert.ok([4, 8, 12, 16, 24].includes(f.look.pad), f.id + " " + f.look.pad)
})
t("applying a family leaves nothing of the previous one behind", () => {
  let l = WD.familyLook("neon", null)
  assert.strictEqual(l.glow, true)
  l = WD.familyLook("flat", l)
  assert.strictEqual(l.glow, false); assert.strictEqual(l.fill, "theme"); assert.strictEqual(l.shine, false)
  l = WD.familyLook("bento", WD.familyLook("paper", null))
  assert.strictEqual(l.font, "ui"); assert.strictEqual(l.tone, "theme"); assert.strictEqual(l.textTone, "theme")
})
t("applying a family keeps match and groupColours", () => {
  const base = WD.look({ match: true, groupColours: false })
  const l = WD.familyLook("calm", base)
  assert.strictEqual(l.match, true); assert.strictEqual(l.groupColours, false)
})
t("new widgets start as Halcyon Calm; an explicit look still wins", () => {
  assert.strictEqual(WD.familyDefault, "calm")
  assert.strictEqual(WD.add({ items: [] }, "clock").items[0].look.family, "calm")
  assert.strictEqual(WD.add({ items: [] }, "clock", { surface: "solid" }).items[0].look.surface, "solid")
})
t("applyFamily changes only that widget and survives junk", () => {
  let d = WD.add(WD.add({ items: [] }, "clock"), "weather")
  d = WD.applyFamily(d, "w2", "transparent")
  assert.strictEqual(WD.find(d, "w1").look.family, "calm")
  assert.strictEqual(WD.find(d, "w2").look.surface, "clear")
  assert.strictEqual(WD.look({ family: "nope", fill: "x", edge: "y", glow: 3 }).family, "")
  assert.strictEqual(WD.look({ fill: "x" }).fill, "theme"); assert.strictEqual(WD.look({ edge: "y" }).edge, "accent")
  assert.strictEqual(WD.look(null).glow, false)
})
t("old saved looks (without the new keys) still load unchanged", () => {
  const l = WD.look({ surface: "solid", op: 0.94, radius: 16 })
  assert.strictEqual(l.surface, "solid"); assert.strictEqual(l.radius, 16); assert.strictEqual(l.fill, "theme"); assert.strictEqual(l.family, "")
})
console.log("\n" + n + " passed")
