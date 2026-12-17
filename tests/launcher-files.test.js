// The launcher's own QML files keep the project's rules (checked without Qt): node tests/launcher-files.test.js
//   - no inline `component X: ...` (a reusable piece is its own .qml file)
//   - no hard-coded colours (every colour comes from the palette: pal.*, or Qt.alpha / Qt.tint of it)
//   - text stays sharp: no raw `Text {` (LText.qml sets QtRendering, VeryHigh quality and no hinting), no Text.Outline, and LText itself has those settings
//   - the launcher's choices are saved through opt (setOptRequested), not their own files, and Launcher.qml has no inline component either
const fs = require("fs"), path = require("path")
const dir = path.join(__dirname, "..", "quickshell", "island")
const mine = ["LText", "AppTile", "AppsRow", "AppsView", "LetterIndex", "AppMenu", "LauncherGear", "CmdCatTabs"]
let bad = 0
const fail = m => { bad++; console.log("FAIL " + m) }
const strip = s => s.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "")
const read = n => fs.readFileSync(path.join(dir, n + ".qml"), "utf8")

for (const n of mine.concat(["Launcher"])) {
  const raw = read(n)
  const s = strip(raw)
  if (/\bcomponent\s+\w+\s*:/.test(s)) fail(n + ".qml: an inline component (put it in its own file)")
  if (n === "Launcher") continue
  if (/#[0-9a-fA-F]{3,8}\b/.test(s)) fail(n + ".qml: a hard-coded colour (use pal.*)")
  if (/color\s*:\s*"(?!transparent")[a-z]+"/i.test(s)) fail(n + ".qml: a named colour (use pal.*)")
  if (/Qt\.(rgba|hsla|hsva)\s*\(/.test(s)) fail(n + ".qml: a colour made from numbers (use pal.*)")
  if (n !== "LText" && /(^|[\s{;])Text\s*\{/.test(s)) fail(n + ".qml: a raw Text (use LText, it has the sharp settings)")
  if (/Text\.Outline|style\s*:\s*Text\.(Outline|Raised|Sunken)/.test(s)) fail(n + ".qml: Text.Outline / a text style on text over a box")
}
const lt = strip(read("LText"))
for (const need of ["renderType: Text.QtRendering", "renderTypeQuality: Text.VeryHighRenderTypeQuality", "font.hintingPreference: Font.PreferNoHinting"])
  if (!lt.includes(need)) fail("LText.qml lacks " + need)

// reused components, not copies
const all = mine.map(read).join("\n")
for (const t of ["Glass", "Chip", "CalmIconBtn", "Toggle", "SDrop", "Tip"]) if (!new RegExp("(^|[\\s{;])" + t + "\\s*\\{").test(all + read("Launcher"))) fail("the launcher does not use " + t)

// settings go through opt: the gear only asks (changed), Launcher.qml relays it (setOptRequested), the shell calls setOpt
const L = strip(read("Launcher")), H = strip(read("SpotlightHost")), S = strip(["shell.qml", "OptDefaults.js"].map(f => fs.readFileSync(path.join(dir, f), "utf8")).join("\n"))   // opt's defaults live in OptDefaults.js
if (!/onChanged:\s*\(k, v\)\s*=>\s*root\.setOptRequested\(k, v\)/.test(L)) fail("Launcher.qml: the gear's choices are not relayed with setOptRequested")
if (!/onSetOptRequested:\s*\(k, v\)\s*=>\s*root\.setOptRequested\(k, v\)/.test(H)) fail("SpotlightHost.qml does not relay setOptRequested")
if ((S.match(/onSetOptRequested:\s*\(k, v\)\s*=>\s*root\.setOpt\(k, v\)/g) || []).length !== 2) fail("shell.qml: both launchers (glass window and island) must send setOptRequested to setOpt")
for (const k of ["launcherPins", "launcherIcons", "launcherRecents", "launcherBrowse"])
  if (!new RegExp("\\b" + k + "\\s*:").test(S)) fail("shell.qml: opt has no default for " + k)
if (/launcher-pins|launcher-view|launcher-settings/.test(L + H)) fail("the launcher keeps its own settings file")

// the old behaviour is still there
for (const k of ["mode === \"cmd\"", "mode === \"calc\"", "aiMode", "mode === \"install\"", "pendingQuery", "openGames", "toggleFav", "histStep", "closeRequested", "commandRequested", "launch-times.log", "launcher-hidden"])
  if (!L.includes(k) && !read("Launcher").includes(k)) fail("Launcher.qml lost " + k)

console.log(bad ? bad + " problem(s)" : "launcher files: no inline components, no hard-coded colours, sharp text, settings through opt")
process.exit(bad ? 1 : 0)
