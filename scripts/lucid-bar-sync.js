#!/usr/bin/env node
// Copies the bar builder's layout into Lucid's prefs so the Lucid bar shows the same elements.
// Usage: lucid-bar-sync.js [settings.json] [lucid prefs.json]
const fs = require("fs"), os = require("os"), path = require("path")
const adapter = new Function(require("fs").readFileSync(require("path").join(__dirname, "../quickshell/island/LucidBarAdapter.js"), "utf8").replace(/^.pragma.*$/m, "") + ";return { toLucid, lucidLayoutText }")()
const { toLucid, lucidLayoutText } = adapter

const settingsPath = process.argv[2] || path.join(os.homedir(), ".local/state/island/settings.json")
const prefsPath = process.argv[3] || path.join(os.homedir(), ".config/quickshell/lucidprefs/prefs.json")

const layout = JSON.parse(fs.readFileSync(settingsPath, "utf8")).opt?.barLayout
if (!layout) { console.error("no bar layout saved yet"); process.exit(1) }

let prefs = {}
try { prefs = JSON.parse(fs.readFileSync(prefsPath, "utf8")) } catch (e) {}
prefs.barLayout = lucidLayoutText(layout)
fs.mkdirSync(path.dirname(prefsPath), { recursive: true })
fs.writeFileSync(prefsPath, JSON.stringify(prefs, null, 2))

const { dropped } = toLucid(layout)
if (dropped.length) console.log("no Lucid module for: " + dropped.join(", "))
