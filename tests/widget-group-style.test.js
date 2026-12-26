// Group style: changing the style of one linked widget changes the others in its group (as far as they have that style).
//   node tests/widget-group-style.test.js
const fs = require("fs"), path = require("path"), vm = require("vm"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "..", "quickshell", "island", "WidgetData.js"), "utf8").replace(/^\.pragma library.*$/m, "")
const ctx = {}
vm.createContext(ctx)
vm.runInContext(src + "\nthis.WD = { add, find, setLink, setStyle, setLook, styleList, styleOf };", ctx)
const WD = ctx.WD
const style = (d, uid) => WD.styleOf(WD.find(d, uid))
let n = 0
function t(name, fn) { fn(); n++; console.log("ok  " + name) }

function trio() {
  let d = { items: [] }
  d = WD.add(d, "temp"); d = WD.add(d, "cpu"); d = WD.add(d, "gpu"); d = WD.add(d, "clock")
  const [a, b, c, k] = d.items.map(i => i.uid)
  d = WD.setLink(d, b, a, "below", 8)
  d = WD.setLink(d, c, b, "below", 8)
  return { d, a, b, c, k }
}

t("the group follows the style picked on any member", () => {
  let { d, a, b, c, k } = trio()
  d = WD.setStyle(d, a, "bar")
  assert.deepStrictEqual([style(d, a), style(d, b), style(d, c)], ["bar", "bar", "bar"])
  d = WD.setStyle(d, c, "number")
  assert.deepStrictEqual([style(d, a), style(d, b), style(d, c)], ["number", "number", "number"])
  assert.notStrictEqual(style(d, k), "number", "a widget that is not in the group is not touched")
})

t("a member with its own choice, or without that style, keeps its own", () => {
  let { d, a, b, c } = trio()
  d = WD.setLook(d, b, "groupStyle", false)
  d = WD.setStyle(d, a, "bar")
  assert.strictEqual(style(d, a), "bar")
  assert.strictEqual(style(d, c), "bar")
  assert.notStrictEqual(style(d, b), "bar", "this one opted out")
  let g = trio()
  g.d = WD.setStyle(g.d, g.a, "history")      // cpu, gpu and temp all have "history"
  assert.strictEqual(style(g.d, g.b), "history")
})

t("with the option off on the widget being changed, only it changes", () => {
  let { d, a, b } = trio()
  d = WD.setLook(d, a, "groupStyle", false)
  d = WD.setStyle(d, a, "bar")
  assert.strictEqual(style(d, a), "bar")
  assert.notStrictEqual(style(d, b), "bar")
})
console.log(n + " passed")
