// Opening Settings at one group (>ask's guide, "Blocked apps"): the right page, its side card, staged. node tests/settings-jump.test.js
// Runs the functions from Settings.qml against a small stand-in; how it looks must be checked on screen.
const fs = require("fs"), path = require("path"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "../quickshell/island/Settings.qml"), "utf8")
const fn = name => {
  const i = src.indexOf("    function " + name + "(")
  assert(i >= 0, name + " not found")
  return src.slice(i, src.indexOf("\n    }\n", i) + 6)
}
const make = new Function(`
  var collapsed = {}, section = "x", query = "blur", stagedId = "", open = false, pendingGroup = "", cleared = 0, _page = "Often used", flyId = ""
  const groups = { "Often used": ["often"], "Appearance": ["look", "looks"], "System": ["versions"] }
  // as in QML: a new page closes the open card
  Object.defineProperty(this, "page", { configurable: true, set(v) { if (v !== _page) { _page = v; flyId = "" } } })
  const s = this
  const flyGrow = { take() {} }   // the card's grow-from-row transform: looks only
  function pageOf(id) { for (var p in groups) if (groups[p].includes(id)) return p; return "Often used" }
  function setAll() {}
  function jumped() { cleared++ }
  ${["openCard", "unfoldOnly", "show"].map(fn).join("\n").replace(/\bpage = /g, "s.page = ").replace(/pageGroupsNow/g, "now()")}
  function now() { return (groups[_page] || []).map(id => ({ id })) }
  return { show, setOpen: v => { open = v }, state: () => ({ page: _page, flyId, stagedId, query, cleared, pendingGroup }) }
`)
const w = make.call({})
w.show("look")
assert.strictEqual(w.state().pendingGroup, "look", "a closed window keeps the group until it is built")
w.setOpen(true)
w.show("versions")
assert.deepStrictEqual([w.state().page, w.state().flyId, w.state().stagedId, w.state().query], ["System", "versions", "versions", ""])
w.show("looks")
assert.deepStrictEqual([w.state().page, w.state().flyId, w.state().stagedId], ["Appearance", "looks", "looks"])
w.show("often")
assert.deepStrictEqual([w.state().page, w.state().flyId, w.state().stagedId], ["Often used", "", ""], "Often used has no card")
w.show("nothing-like-this")
assert.strictEqual(w.state().flyId, "", "an unknown group opens no empty card")
console.log("settings jump: page, card and dim for a group all behave")
