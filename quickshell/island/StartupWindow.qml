import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// The Startup & processes window (`>startup`, Settings > Startup & background > "Open startup & processes", IPC `startup`).
// A dimmed overlay with one card on it, the same way the wallpaper gallery and the bar builder are opened. Style: "Rail".
//
//   Rail (left, icons only):  Startup, Processes, Health, Tips, Unused (tooltips beside the icons); a dot on Health while Halcyon is over its
//                             RAM or CPU limit, a count on Tips and Unused when they have items; the close button on top, Halcyon's RAM at the bottom.
//   Startup:    a stacked bar of memory by startup item, then one row per item: dot, name, source, memory, switch. CPU, process count and the
//               processes it runs (with End) show when the row opens (hover or click, one at a time). The switch turns an item on / off for
//               the next login (and starts / stops it at once where that is safe).
//   Processes:  every process of yours, biggest first (memory or CPU), the startup item it belongs to, an End button on hover.
//   Health:     Halcyon as a whole (its own parts together) against the RAM and CPU limits from Settings > Performance & memory; when it is
//               over, the likely causes and what to do about each one (buttons where one click is safe).
//   Tips:       startup items that are not earning their place (Turn off / Keep).
//   Unused:     what you barely use: programs not opened for a while, Flatpak apps and background services (docker, tailscaled ...), with a
//               verdict from the local AI (`halcyon-ai.py unused`). Nothing is removed here: the button types the command into the console,
//               you press Enter there.
//   Right click a row (Startup, Processes): choose the network that program may use. Keys: / searches, Tab next view, F5 refreshes, Esc closes.
//
// The data comes from scripts/startup-view.py, polled every 5 s ONLY while the window is open; when it closes the numbers are
// dropped and the window is unloaded, so it costs nothing while you are not looking at it.
Item {
    id: root

    property var pal
    property bool open: false
    property bool movingStars: true      // Settings > Look > Moving stars: Settings still sets it, the Rail style draws no stars
    property real limRam: 600            // Settings > Performance & memory > Halcyon RAM limit (MB, all Halcyon parts together)
    property real limCpu: 10             // ... CPU limit (% of the whole processor)
    property bool adaptive: false        // Settings > Performance & memory > Limits: Adaptive. The limits are then learned by startup-view.py (adapt-sample), see effRam / effCpu
    signal closed()
    signal presetPicked(string mode)     // the Health tab's "Switch to Low / Medium resource use" button (Settings applies it)
    signal consoleRequested(string cmd)  // the Unused tab's Remove / Turn off: the command is typed into the console, not run

    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/startup-view.py"
    readonly property var empty: ({ items: [], procs: [], suggest: [], ncpu: 1, n_procs: 0, session_mb: 0, startup_mb: 0, total_mb: 0, avail_mb: 0, health: ({ findings: [] }) })
    property var info: empty
    property bool loaded: false
    property string tab: "startup"            // startup | procs | health | tips | unused

    // ---- Unused: halcyon-ai.py unused (cached for a day there; Scan again = --refresh). Only read while this tab is open.
    readonly property string aiScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-ai.py"
    property var unused: null                 // { items, summary, ai_note, at, days }
    property int unusedDays: 14
    property bool unusedFresh: false          // the next scan ignores the cache
    property string unusedErr: ""
    function scanUnused(fresh) {
        if (unusedProc.running) return
        unusedFresh = fresh === true
        unusedErr = ""
        unusedProc.running = true
    }
    onUnusedDaysChanged: if (tab === "unused") scanUnused(false)
    Process {
        id: unusedProc
        command: ["python3", root.aiScript, "unused", "--json", "--days", String(root.unusedDays)].concat(root.unusedFresh ? ["--refresh"] : [])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    if (d.items) root.unused = d
                    else root.unusedErr = d.error || "The scan did not finish."
                } catch (e) { root.unusedErr = "The scan did not finish." }
            }
        }
    }
    function verdictTone(v) { return v === "remove" ? root.pal.good : v === "keep" ? root.pal.muted : root.pal.warn }
    property string filter: "all"             // startup tab: all | running | off
    property string sortBy: "mem"             // processes tab: mem | cpu
    property var busyIds: ({})
    property string note: ""
    property string query: ""
    property var cpuMemo: ({})                // smoothed CPU per item / process (see smoothCpu)
    property int cpuStreak: 0                 // readings in a row with Halcyon over its CPU limit: one reading is often just a burst
    readonly property int ncpu: Math.max(1, info.ncpu || 1)
    readonly property var shownTips: info.suggest || []                 // the search box: filters whichever list is showing

    // ---------------------------------------------------------------- the Rail look: small pieces
    // Motion: every animation reads pal.dFast / pal.dMed, which are 0 when Settings > Motion is reduced; `still` also switches the Behaviors off.
    // Fades, colours and size changes use pal.curveFx (no overshoot): nothing bounces.
    readonly property bool still: !pal || pal.dFast <= 0





    // (the usage bar with a limit tick, SwMeter, is its own file: SwMeter.qml)



    // ---------------------------------------------------------------- colours, rows that open, the memory bar
    // The calm palette of the segments, only from pal colours (blends of good, warn, muted and text). A startup item keeps its colour
    // (a hash of its id), so it does not change when the list is sorted again.
    readonly property var swatch: [
        pal.good,
        pal.warn,
        pal.muted,
        Qt.tint(pal.good, pal.mutedFaint),
        Qt.tint(pal.warn, pal.mutedFaint),
        Qt.tint(pal.muted, pal.textDim)
    ]
    readonly property color dimDot: pal.mutedFaint
    function colorOf(id) {
        var h = 0, s = String(id)
        for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 9973
        return swatch[h % swatch.length]
    }
    // process name of a startup item -> its colour (the Processes tab colours a process like the item it belongs to)
    readonly property var ownerColor: {
        var m = ({}), all = info.items || []
        for (var i = 0; i < all.length; i++) m[all[i].name] = colorOf(all[i].id)
        return m
    }
    function ramShort(mb) { return mb >= 1024 ? (mb / 1024).toFixed(1) + "G" : Math.round(mb) + "M" }
    function procsOf(csv) {              // the processes (of the biggest 80 the script lists) that belong to one startup item
        var set = ({}), ids = String(csv || "").split(","), out = [], all = info.procs || []
        for (var i = 0; i < ids.length; i++) if (ids[i] !== "") set[ids[i]] = true
        for (var j = 0; j < all.length; j++) if (set[String(all[j].pid)]) out.push(all[j])
        return out
    }

    ListModel { id: barModel; dynamicRoles: true }
    property var barKeys: []
    readonly property var barRows: {
        var out = [], all = info.items || []
        for (var i = 0; i < all.length; i++) if (all[i].count > 0 && all[i].mem > 0) out.push({ id: all[i].id, name: all[i].name, mem: all[i].mem })
        return out
    }
    readonly property real barSum: { var s = 0, r = barRows; for (var i = 0; i < r.length; i++) s += r[i].mem; return s }
    readonly property real barScale: Math.max(1, effRam, barSum)         // the bar runs to the RAM limit, or further when the items add up to more
    onBarRowsChanged: syncModel(barModel, barKeys, barRows, "id")
    property string hotId: ""                // a segment of the bar or a row is under the pointer: its row / segment is highlighted

    // Only one row is open at a time. A click keeps a row open (click again to close it); otherwise the row the pointer rests on opens.
    // The pointer has to MOVE and then rest for a moment: a list that re-flows under a pointer that does not move must not keep opening rows.
    property string pinnedKey: ""
    property string hoverKey: ""
    property string hoveredRow: ""
    property point lastPt: Qt.point(-1, -1)
    readonly property string openKey: pinnedKey !== "" ? pinnedKey : hoverKey
    property string healthOpen: ""           // Health: "" = the first cause is open, a key = that one, "-" = none
    function pointerMoved(p) {
        if (Math.abs(p.x - lastPt.x) + Math.abs(p.y - lastPt.y) < 0.5) return
        lastPt = p
        dwellT.restart()
    }
    function rowHover(key, on) {
        if (on) { hoveredRow = key; hotId = key; leaveT.stop() }
        else { if (hoveredRow === key) hoveredRow = ""; if (hotId === key) hotId = ""; leaveT.restart() }
    }
    Timer { id: dwellT; interval: 240; onTriggered: if (root.hoveredRow !== "") root.hoverKey = root.hoveredRow }
    Timer { id: leaveT; interval: 220; onTriggered: if (root.hoveredRow === "") root.hoverKey = "" }
    onTabChanged: {
        pinnedKey = ""; hoverKey = ""; hoveredRow = ""; hotId = ""; healthOpen = ""
        if (tab === "unused" && unused === null) scanUnused(false)
    }

    // ---------------------------------------------------------------- numbers
    function fmt(mb) {
        if (mb >= 1024) return (mb / 1024).toFixed(2) + " GB"
        return (mb < 10 ? mb.toFixed(1) : Math.round(mb)) + " MB"
    }
    function kindLabel(k) {
        return k === "halcyon" ? "Halcyon" : k === "service" ? "Service" : k === "autostart" ? "Autostart" : k === "hypr" ? "hypr-user.lua" : k
    }
    function runningOf(it) { return it.count > 0 }
    // CPU as the script measures it is "percent of ONE core" over a 0.4 s snapshot: a helper process that happens to run at that
    // moment (power-manager starts nvidia-smi / powerprofilesctl every poll) can read above 100. Every refresh is blended into a
    // running average (60 % old, 40 % new), so a one-off burst fades and a steady load shows its true size after a few seconds.
    function smoothCpu(d) {
        var memo = root.cpuMemo, next = {}
        function f(k, v) {
            var o = memo[k], sv = (o === undefined) ? v : o * 0.6 + v * 0.4
            next[k] = sv
            return Math.round(sv * 10) / 10
        }
        var i
        for (i = 0; i < (d.items || []).length; i++) d.items[i].cpu = f("i" + d.items[i].id, d.items[i].cpu)
        for (i = 0; i < (d.procs || []).length; i++) d.procs[i].cpu = f("p" + d.procs[i].pid, d.procs[i].cpu)
        root.cpuMemo = next
    }
    function pct(v) { return v.toFixed(1) + "%" }                       // a share of the whole processor
    function ofCore(v) { return (v < 10 ? v.toFixed(1) : Math.round(v)) + "% core" }   // the same, as a part of one core

    function hit(q, parts) { return q === "" || parts.join(" ").toLowerCase().indexOf(q) >= 0 }
    readonly property var shownItems: {
        var out = [], all = info.items || [], q = query.trim().toLowerCase()
        for (var i = 0; i < all.length; i++) {
            var it = all[i], run = it.count > 0
            if (filter === "running" && !run) continue
            if (filter === "off" && run) continue
            if (!hit(q, [it.name, it.desc || "", kindLabel(it.kind)])) continue
            out.push(it)
        }
        return out
    }
    readonly property int runningCount: {
        var n = 0, all = info.items || []
        for (var i = 0; i < all.length; i++) if (all[i].count > 0) n++
        return n
    }
    readonly property var shownProcs: {
        var out = [], all = info.procs || [], q = query.trim().toLowerCase()
        for (var i = 0; i < all.length; i++) if (hit(q, [all[i].name, all[i].cmd || "", all[i].owner || "", String(all[i].pid)])) out.push(all[i])
        if (sortBy === "cpu") out.sort(function (a, b) { return b.cpu - a.cpu || b.mem - a.mem })
        return out
    }
    // ---------------------------------------------------------------- memory history (Health tab): one reading per poll, kept only in
    // this window's memory while it is open (about 10 minutes), so a step up can be matched to the part that caused it
    property var hist: []                     // [{ total: MB, by: { itemId: MB } }]
    readonly property int histMax: 120
    function pushHist(d) {
        var by = {}, tot = 0, all = d.items || []
        for (var i = 0; i < all.length; i++) if (all[i].kind === "halcyon") { by[all[i].id] = all[i].mem; tot += all[i].mem }
        var h = hist.length >= histMax ? hist.slice(1) : hist.slice()
        h.push({ total: tot, by: by })
        hist = h
    }
    // the Halcyon parts that grew most since the first reading: [{ name, from, to, d }]
    readonly property var growers: {
        if (hist.length < 2) return []
        var first = hist[0].by, out = [], all = info.items || []
        for (var i = 0; i < all.length; i++) {
            var it = all[i]
            if (it.kind !== "halcyon" || first[it.id] === undefined) continue
            var dm = it.mem - first[it.id]
            if (dm >= 1) out.push({ name: it.name, from: first[it.id], to: it.mem, d: dm })
        }
        out.sort(function (a, b) { return b.d - a.d })
        return out.slice(0, 4)
    }
    // ---------------------------------------------------------------- Halcyon against its limits
    // "Halcyon" = its own parts together (Hyprland, the island with everything it starts, the helpers: the items marked Halcyon in the list).
    readonly property real halRam: { var m = 0, all = info.items || []; for (var i = 0; i < all.length; i++) if (all[i].kind === "halcyon") m += all[i].mem; return m }
    readonly property real halCpu: { var c = 0, all = info.items || []; for (var i = 0; i < all.length; i++) if (all[i].kind === "halcyon") c += all[i].cpu; return c / ncpu }
    // the limits that count: the learned ones once Adaptive has watched long enough, otherwise the manual ones from Settings
    readonly property var ad: info.adaptive || ({})
    readonly property bool learned: adaptive && ad.state === "ready"
    readonly property real effRam: learned ? Number(ad.ram_limit) : limRam
    readonly property real effCpu: learned ? Number(ad.cpu_limit) : limCpu
    readonly property bool overRam: loaded && halRam > effRam
    readonly property bool overCpu: loaded && cpuStreak >= 2
    readonly property bool overAny: overRam || overCpu
    readonly property string healthState: overAny ? "over" : (loaded && (halRam > effRam * 0.85 || halCpu > effCpu * 0.85) ? "near" : "ok")
    readonly property color healthTone: healthState === "over" ? root.pal.bad : (healthState === "near" ? root.pal.warn : root.pal.good)
    // what the Health tab lists: the RAM causes while RAM is over, the CPU causes once CPU has been over twice in a row
    readonly property var shownFindings: {
        var out = [], f = (info.health && info.health.findings) || []
        for (var i = 0; i < f.length; i++) {
            if (f[i].kind === "ram" && !overRam) continue
            if (f[i].kind === "cpu" && !overCpu) continue
            // the lists inside a card travel as JSON text: a ListModel turns a nested array into a nested model, which a Repeater cannot read as plain strings
            var cj = JSON.stringify(f[i].causes || []), aj = JSON.stringify(f[i].actions || [])
            out.push({ key: f[i].kind + ":" + f[i].id, kind: f[i].kind, id: f[i].id, name: f[i].name, value: f[i].value, share: f[i].share,
                       detail: f[i].detail || "", causesJson: cj, actionsJson: aj, sig: cj + "|" + aj })
        }
        return out
    }

    // ---------------------------------------------------------------- data (only while open)
    // The two lists are ListModels that are brought up to date IN PLACE (rows are moved, changed, added, removed, never rebuilt),
    // so a refresh every 5 s does not make rows flash, lose their hover or jump the scroll position.
    ListModel { id: itemModel; dynamicRoles: true }
    ListModel { id: procModel; dynamicRoles: true }
    ListModel { id: tipModel; dynamicRoles: true }
    ListModel { id: findModel; dynamicRoles: true }
    property var findKeys: []
    // like syncModel, but the lists inside a card (causes, actions) are only replaced when they really changed, so the buttons do not flicker
    function syncFindings(rows) {
        for (var i = 0; i < rows.length; i++) {
            var k = rows[i].key, j = findKeys.indexOf(k, i)
            if (j < 0) { findModel.insert(i, rows[i]); findKeys.splice(i, 0, k) }
            else {
                if (j !== i) { findModel.move(j, i, 1); findKeys.splice(i, 0, findKeys.splice(j, 1)[0]) }
                if (findModel.get(i).sig !== rows[i].sig) findModel.set(i, rows[i])
                else { findModel.setProperty(i, "value", rows[i].value); findModel.setProperty(i, "share", rows[i].share); findModel.setProperty(i, "detail", rows[i].detail) }
            }
        }
        while (findKeys.length > rows.length) { findModel.remove(findKeys.length - 1); findKeys.pop() }
    }
    onShownFindingsChanged: syncFindings(shownFindings)
    property var itemKeys: []
    property var procKeys: []
    property var tipKeys: []
    function syncModel(model, keys, rows, key) {
        for (var i = 0; i < rows.length; i++) {
            var k = rows[i][key], j = keys.indexOf(k, i)
            if (j < 0) { model.insert(i, rows[i]); keys.splice(i, 0, k) }
            else {
                if (j !== i) { model.move(j, i, 1); keys.splice(i, 0, keys.splice(j, 1)[0]) }
                model.set(i, rows[i])
            }
        }
        while (keys.length > rows.length) { model.remove(keys.length - 1); keys.pop() }
    }
    onShownItemsChanged: syncModel(itemModel, itemKeys, shownItems, "id")
    onShownProcsChanged: syncModel(procModel, procKeys, shownProcs, "pid")
    onShownTipsChanged: syncModel(tipModel, tipKeys, shownTips, "id")

    Process {
        id: poll
        command: ["python3", root.script, "list", "--ram", String(Math.round(root.limRam)), "--cpu", String(root.limCpu)].concat(root.adaptive ? ["--auto"] : [])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    root.smoothCpu(d)
                    var hc = 0
                    for (var hi = 0; hi < (d.items || []).length; hi++) if (d.items[hi].kind === "halcyon") hc += d.items[hi].cpu
                    var lc = (root.adaptive && d.adaptive && d.adaptive.state === "ready") ? Number(d.adaptive.cpu_limit) : root.limCpu
                    root.cpuStreak = (hc / Math.max(1, d.ncpu || 1)) > lc ? root.cpuStreak + 1 : 0
                    root.info = d
                    root.pushHist(d)
                    root.loaded = true
                    root.busyIds = ({})
                } catch (e) {}
            }
        }
    }
    Timer { id: ticker; interval: 5000; running: root.open; repeat: true; triggeredOnStart: true; onTriggered: if (!poll.running) poll.running = true }
    onNoteChanged: if (note !== "") noteT.restart()
    Timer { id: noteT; interval: 9000; onTriggered: root.note = "" }
    Timer { id: again; interval: 1300; onTriggered: if (!poll.running) poll.running = true }
    function refresh() { if (!poll.running) poll.running = true }

    function setToggle(it, on) {
        var b = Object.assign({}, busyIds); b[it.id] = true; busyIds = b
        Quickshell.execDetached(["python3", script, "toggle", it.toggle.mode, it.toggle.key, on ? "1" : "0"])
        note = it.toggle.login ? it.name + ": applies the next time you log in." : ""
        again.restart()
    }
    function itemById(id) {
        var all = info.items || []
        for (var i = 0; i < all.length; i++) if (all[i].id === id) return all[i]
        return null
    }
    function turnOff(id) {
        var it = itemById(id)
        if (!it || !it.toggle) return
        var b = Object.assign({}, busyIds); b[id] = true; busyIds = b
        Quickshell.execDetached(["python3", script, "toggle", it.toggle.mode, it.toggle.key, "0"])
        note = it.name + (it.toggle.mode === "xdg" ? ": will not start at the next login. It keeps running until you end it (Processes tab) or log out."
                          : it.toggle.login ? ": turned off from the next login on." : ": turned off.")
        again.restart()
    }
    function keepTip(id) {
        Quickshell.execDetached(["python3", script, "keep", id])
        again.restart()
    }
    function runAction(a) {
        if (a.t === "preset") { presetPicked(a.v); note = "Resource use set to " + a.v + ". The numbers settle in a few seconds."; again.restart() }
        else if (a.t === "toggle") turnOff(a.id)
        else if (a.t === "end") endProc({ pid: a.pid, name: a.name || "the process" })
    }
    function endProc(p) {
        Quickshell.execDetached(["python3", script, "end", String(p.pid)])
        note = "Asked " + p.name + " (" + p.pid + ") to quit."
        again.restart()
    }

    // ---------------------------------------------------------------- network per program (right click a row)
    // The row's menu lists "Default", "Off" and every network that is connected right now (Wi-Fi, Ethernet, VPN ...). The change
    // itself is done by scripts/procnet-root.py through pkexec (the password window): it puts the program (and what it starts) in a
    // control group that nftables + a routing rule send out through that one interface, or block.
    readonly property string netScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/procnet-root.py"
    property var netMenu: null                // { name, pids: "12,13", net, kind: "proc" | "item", locked, x, y }
    property var netCmd: []
    property string netWhat: ""
    property string netLabelNow: ""
    readonly property var nets: info.nets || []
    function kindName(k) { return k === "wifi" ? "Wi-Fi" : k === "ethernet" ? "Ethernet" : k === "vpn" ? "VPN" : "Network" }
    function netName(iface) {
        for (var i = 0; i < nets.length; i++) if (nets[i].name === iface) return kindName(nets[i].kind)
        return iface
    }
    function netTagText(net) {
        if (net === "off") return "NO NETWORK"
        if (net.indexOf("if:") === 0) return netName(net.slice(3)).toUpperCase() + " ONLY"
        return net === "" ? "" : "MIXED"
    }
    readonly property var netChoices: {
        var out = [
            { id: "default", k: "default", iface: "", title: "Default", sub: "The system picks the network", up: true },
            { id: "off", k: "off", iface: "", title: "Off", sub: "No network for this program", up: true }
        ]
        for (var i = 0; i < nets.length; i++) {
            var n = nets[i]
            out.push({ id: "if:" + n.name, k: "if", iface: n.name,
                       title: kindName(n.kind) + (n.ssid ? "  ·  " + n.ssid : ""),
                       sub: n.up ? (n.name + (n.ip ? "  ·  " + n.ip : "")) : (n.name + "  ·  not connected"), up: n.up })
        }
        return out
    }
    function openNetMenu(m, x, y) {
        m.x = x; m.y = y
        root.netMenu = m
    }
    function setNet(c) {
        var m = netMenu
        netMenu = null
        if (!m || m.pids === "") return
        if (netProc.running) { note = "Still applying the last change ..."; return }
        var a = ["pkexec", "python3", netScript, "set"]
        if (c.k === "if") a = a.concat(["if", c.iface])
        else a.push(c.k)
        netCmd = a.concat(m.pids.split(","))
        netWhat = m.name
        netLabelNow = c.k === "if" ? kindName((nets.filter(function (n) { return n.name === c.iface })[0] || {}).kind) : c.k
        note = "Asking for permission ..."
        netProc.running = true
    }
    function netDone(code, err) {
        var line = (err || "").trim().split("\n").pop()
        if (code === 0) {
            note = netLabelNow === "default" ? netWhat + " uses the normal network again."
                 : netLabelNow === "off" ? netWhat + " has no network now."
                 : netWhat + " now uses " + netLabelNow + " only. Connections that were already open may reconnect."
        }
        else if (code === 126 || code === 127) note = "Not changed: the password window was closed or no password window (polkit agent) is running."
        else if (code === 3) note = "Not changed: " + netWhat + " is gone, or it cannot be moved."
        else note = "Not changed" + (line !== "" ? ": " + line : ".")
        again.restart()
    }
    Process {
        id: netProc
        command: root.netCmd
        stderr: StdioCollector { id: netErr }
        onExited: code => { root.netCode = code; netDoneT.restart() }       // the error text can still be on its way when the exit comes
    }
    property int netCode: 0
    Timer { id: netDoneT; interval: 250; onTriggered: root.netDone(root.netCode, netErr.text) }

    // ---------------------------------------------------------------- the window
    opacity: open ? 1 : 0
    layer.enabled: opacity > 0.01 && opacity < 0.99      // fades as one, not piece by piece
    visible: opacity > 0.01
    focus: open
    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    onOpenChanged: {
        if (open) { note = ""; Qt.callLater(function () { root.forceActiveFocus() }) }
        else { unused = null; unusedErr = ""; info = empty; hist = []; loaded = false; busyIds = ({}); cpuMemo = ({}); cpuStreak = 0; netMenu = null; query = ""; pinnedKey = ""; hoverKey = ""; hoveredRow = ""; hotId = "" }       // let go of the numbers: nothing is kept while it is closed
    }
    Component.onCompleted: if (open) Qt.callLater(function () { root.forceActiveFocus() })
    readonly property var activeSearch: tab === "procs" ? searchProcs : searchStartup
    Keys.onPressed: function (e) {
        if (e.key === Qt.Key_Escape) {
            if (root.netMenu !== null) root.netMenu = null
            else if (activeSearch.input.activeFocus && activeSearch.input.text !== "") activeSearch.input.text = ""
            else root.closed()
            e.accepted = true
        }
        else if (e.key === Qt.Key_Slash && (tab === "startup" || tab === "procs") && !activeSearch.input.activeFocus) { activeSearch.input.forceActiveFocus(); e.accepted = true }
        else if (e.key === Qt.Key_Tab) { root.tab = root.tab === "startup" ? "procs" : root.tab === "procs" ? "health" : root.tab === "health" ? "tips" : root.tab === "tips" ? "unused" : "startup"; e.accepted = true }
        else if (e.key === Qt.Key_F5) { root.refresh(); e.accepted = true }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.pal.bg, 0.45)
        MouseArea { anchors.fill: parent; onClicked: root.closed() }
    }

    Glass {
        id: card
        pal: root.pal
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 1040)
        height: Math.min(parent.height - 80, 780)
        radius: 18
        opacityBody: root.pal.solid ? 1 : 0.78
        jellyOn: false
        antialiasing: true
        scale: root.open ? 1 : 0.96
        Behavior on scale { enabled: !root.still; NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }

        MouseArea { anchors.fill: parent; onPressed: m => { root.forceActiveFocus(); m.accepted = true } }

        // ---------------------------------------------------------------- the rail: icons only
        Item {
            id: rail
            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: 56
            Rectangle { anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.topMargin: 18; anchors.bottomMargin: 18; width: 1; color: root.pal.fill }
            SwRailBtn { pal: root.pal; still: root.still; id: closeBtn; anchors.top: parent.top; anchors.topMargin: 14; x: 8; glyph: 0xF0156; label: "Close"; onClicked: root.closed() }
            GlidePill { id: railPill; pal: root.pal; still: root.still; radius: 12; color: Qt.alpha(root.pal.accent, 0.14) }
            Column {
                anchors.top: closeBtn.bottom; anchors.topMargin: 22
                x: 8
                spacing: 6
                SwRailBtn { pal: root.pal; still: root.still; glide: railPill; glyph: 0xF0425; label: "Startup"; active: root.tab === "startup"; onClicked: root.tab = "startup" }
                SwRailBtn { pal: root.pal; still: root.still; glide: railPill; glyph: 0xF061A; label: "Processes"; active: root.tab === "procs"; onClicked: root.tab = "procs" }
                SwRailBtn { pal: root.pal; still: root.still; glide: railPill; glyph: 0xF05F6; label: "Health"; active: root.tab === "health"; flag: root.overAny; onClicked: root.tab = "health" }
                SwRailBtn { pal: root.pal; still: root.still; glide: railPill; glyph: 0xF0335; label: "Tips"; active: root.tab === "tips"; count: root.shownTips.length; onClicked: root.tab = "tips" }
                SwRailBtn { pal: root.pal; still: root.still; glide: railPill; glyph: 0xF003C; label: "Unused"; active: root.tab === "unused"; count: root.unused ? (root.unused.items || []).length : 0; onClicked: root.tab = "unused" }
            }
            SwSmall { pal: root.pal;
                anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.loaded
                text: root.ramShort(root.halRam)
                color: root.overRam ? root.pal.bad : root.pal.muted
                font.features: ({ "tnum": 1 })
            }
        }

        // ---------------------------------------------------------------- the content
        ColumnLayout {
            anchors.left: rail.right; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
            anchors.margins: 20
            spacing: 10

            Item {
                id: panes
                Layout.fillWidth: true
                Layout.fillHeight: true

                SkeletonRows {
                    pal: root.pal
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    count: 5
                    loading: !root.loaded && root.tab !== "unused"
                }

                // ============================================================ Startup
                SwPane { pal: root.pal; still: root.still; current: root.tab;
                    tabId: "startup"
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        // memory by startup item: one segment each, the bar runs to the RAM limit
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            Rectangle {
                                id: barTrack
                                width: parent.width; height: 14; radius: 7
                                color: root.pal.fill
                                clip: true
                                Row {
                                    height: parent.height
                                    spacing: 2
                                    Repeater {
                                        model: barModel
                                        delegate: Rectangle {
                                            id: seg
                                            required property var model
                                            property bool grown: false
                                            readonly property real full: Math.max(2, (barTrack.width - 2 * Math.max(0, barModel.count - 1)) * seg.model.mem / root.barScale)
                                            width: seg.grown ? seg.full : 0
                                            height: 14; radius: 7
                                            color: root.colorOf(seg.model.id)
                                            opacity: root.hotId === "" || root.hotId === seg.model.id ? 1 : 0.4
                                            Behavior on width { enabled: !root.still; SwNum { pal: root.pal;} }
                                            Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } }
                                            Component.onCompleted: seg.grown = true
                                            MouseArea {
                                                id: segMa
                                                anchors.fill: parent; anchors.topMargin: -4; anchors.bottomMargin: -4
                                                hoverEnabled: true
                                                onEntered: root.hotId = seg.model.id
                                                onExited: if (root.hotId === seg.model.id) root.hotId = ""
                                            }
                                            Tip { pal: root.pal; target: seg; text: seg.model.name + "  ·  " + root.fmt(seg.model.mem); shown: segMa.containsMouse }
                                        }
                                    }
                                }
                            }
                            SwSmall { pal: root.pal;
                                anchors.left: parent.left; anchors.top: barTrack.bottom; anchors.topMargin: 8
                                text: root.loaded ? "Halcyon " + root.fmt(root.halRam) + " of " + root.fmt(root.effRam) : ""
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            SwSearch { pal: root.pal; still: root.still; query: root.query; onQueryEdited: q => root.query = q; id: searchStartup; placeholder: "Search startup items" }
                            Item { Layout.fillWidth: true }
                            SwChip { pal: root.pal; still: root.still; label: "All"; on: root.filter === "all"; onClicked: root.filter = "all" }
                            SwChip { pal: root.pal; still: root.still; label: "Running"; on: root.filter === "running"; onClicked: root.filter = "running" }
                            SwChip { pal: root.pal; still: root.still; label: "Off"; on: root.filter === "off"; onClicked: root.filter = "off" }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            ListView {
                                id: itemList
                                anchors.fill: parent
                                clip: true
                                spacing: 0
                                RubberBand { pal: root.pal }
                                model: itemModel
                                delegate: Item {
                                    id: row
                                    required property var model
                                    readonly property string rowKey: model.id
                                    readonly property bool running: model.count > 0
                                    readonly property bool opened: root.openKey === rowKey
                                    readonly property var kids: opened ? root.procsOf(model.pids_csv) : []
                                    width: ListView.view ? ListView.view.width - 8 : 0
                                    height: head.height + fold.height + 1

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: (rowHv.hovered || root.hotId === row.rowKey || row.opened ? root.pal.wash1 : root.pal.wash0)
                                        Behavior on color { enabled: !root.still; SwCol { pal: root.pal;} }
                                    }
                                    SwHover { id: rowHv; key: row.rowKey; onPointerAt: p => root.pointerMoved(p); onRowHovered: (k, on) => root.rowHover(k, on) }

                                    Item {
                                        id: head
                                        width: parent.width; height: 56
                                        MouseArea {
                                            PressTint { pal: root.pal; area: parent }
                                            hoverEnabled: true
                                            anchors.fill: parent
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            onClicked: m => {
                                                if (m.button === Qt.RightButton) {      // right click: which network this item may use
                                                    var q = head.mapToItem(card, m.x, m.y)
                                                    root.openNetMenu({ name: row.model.name, pids: row.model.pids_csv || "", net: row.model.net || "", kind: "item", locked: false }, q.x, q.y)
                                                } else root.pinnedKey = root.pinnedKey === row.rowKey ? "" : row.rowKey
                                            }
                                        }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10; anchors.rightMargin: 10
                                            spacing: 12
                                            SwDot { Layout.alignment: Qt.AlignVCenter; color: row.running ? root.colorOf(row.model.id) : root.dimDot }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 2
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8
                                                    SwText { pal: root.pal;
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: row.model.name
                                                        font.weight: Font.Medium
                                                        opacity: row.running || !row.model.off ? 1 : 0.55
                                                    }
                                                    NetTag { pal: root.pal; tagText: root.netTagText(row.model.net || ""); net: row.model.net || "" }
                                                }
                                                SwSmall { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; text: root.kindLabel(row.model.kind) }
                                            }
                                            SwNums { pal: root.pal; Layout.preferredWidth: 84; text: row.running ? root.fmt(row.model.mem) : "—"; opacity: row.running ? 1 : 0.55 }
                                            Item {
                                                Layout.preferredWidth: 48; Layout.preferredHeight: 24
                                                SwSwitch {
                                                    pal: root.pal; still: root.still
                                                    anchors.centerIn: parent
                                                    visible: row.model.toggle !== null && row.model.toggle !== undefined && !row.model.core && !row.model.missing
                                                    on: row.model.toggle ? row.model.toggle.on : false
                                                    busy: root.busyIds[row.model.id] === true
                                                    onToggled: root.setToggle(row.model, !row.model.toggle.on)
                                                }
                                                SwSmall { pal: root.pal;
                                                    anchors.centerIn: parent
                                                    visible: row.model.toggle === null || row.model.toggle === undefined || row.model.core || row.model.missing
                                                    text: row.model.missing ? "missing" : (row.model.core ? "core" : "")
                                                }
                                            }
                                        }
                                    }

                                    // what opens: CPU, how many processes, which processes (with End)
                                    Item {
                                        id: fold
                                        y: head.height
                                        width: parent.width
                                        height: row.opened ? foldCol.implicitHeight + 14 : 0
                                        clip: true
                                        opacity: row.opened ? 1 : 0
                                        Behavior on height { enabled: !root.still; SwNum { pal: root.pal;} }
                                        Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } }
                                        ColumnLayout {
                                            id: foldCol
                                            x: 30
                                            width: parent.width - 30 - 10
                                            spacing: 8
                                            SwSmall { pal: root.pal; Layout.fillWidth: true; visible: !!row.model.desc; elide: Text.ElideRight; text: row.model.desc || "" }
                                            RowLayout {
                                                spacing: 24
                                                RowLayout {
                                                    spacing: 8
                                                    SwSmall { pal: root.pal; text: "CPU" }
                                                    SwSmall { pal: root.pal; color: root.pal.text; text: row.running ? root.pct(row.model.cpu / root.ncpu) + "  ·  " + root.ofCore(row.model.cpu) : "—" }
                                                }
                                                RowLayout {
                                                    spacing: 8
                                                    SwSmall { pal: root.pal; text: "Processes" }
                                                    SwSmall { pal: root.pal; color: root.pal.text; text: row.running ? String(row.model.count) : "—" }
                                                }
                                            }
                                            Repeater {
                                                model: row.kids.slice(0, 6)
                                                delegate: RowLayout {
                                                    id: kid
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    spacing: 12
                                                    SwSmall { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; color: root.pal.text; text: kid.modelData.name }
                                                    SwSmall { pal: root.pal; text: "PID " + kid.modelData.pid }
                                                    SwSmall { pal: root.pal; Layout.preferredWidth: 64; horizontalAlignment: Text.AlignRight; font.features: ({ "tnum": 1 }); text: root.fmt(kid.modelData.mem) }
                                                    Item {
                                                        Layout.preferredWidth: 48; Layout.preferredHeight: 24
                                                        SwChip { pal: root.pal; still: root.still; anchors.centerIn: parent; visible: !kid.modelData.protected; label: "End"; onClicked: root.endProc(kid.modelData) }
                                                        SwSmall { pal: root.pal; anchors.centerIn: parent; visible: kid.modelData.protected; text: "core" }
                                                    }
                                                }
                                            }
                                            SwSmall { pal: root.pal; visible: row.kids.length > 6; text: "+ " + (row.kids.length - 6) + " more (Processes tab)" }
                                        }
                                    }
                                    Rectangle { height: 1; color: root.pal.fill; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 10; anchors.rightMargin: 10 }
                                }
                            }
                            SwThumb { pal: root.pal; view: itemList }
                            SwSmall { pal: root.pal;
                                anchors.centerIn: parent
                                visible: root.loaded && root.shownItems.length === 0
                                text: root.query !== "" ? "Nothing matches “" + root.query + "”" : "Nothing matches this filter"
                            }
                        }
                    }
                }

                // ============================================================ Processes
                SwPane { pal: root.pal; still: root.still; current: root.tab;
                    tabId: "procs"
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            SwSearch { pal: root.pal; still: root.still; query: root.query; onQueryEdited: q => root.query = q; id: searchProcs; placeholder: "Search processes" }
                            Item { Layout.fillWidth: true }
                            SwChip { pal: root.pal; still: root.still; label: root.sortBy === "mem" ? "Sort: Memory" : "Sort: CPU"; onClicked: root.sortBy = root.sortBy === "mem" ? "cpu" : "mem" }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            ListView {
                                id: procList
                                anchors.fill: parent
                                clip: true
                                spacing: 0
                                RubberBand { pal: root.pal }
                                model: procModel
                                delegate: Item {
                                    id: prow
                                    required property var model
                                    width: ListView.view ? ListView.view.width - 8 : 0
                                    height: 57
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: (procHv.hovered ? root.pal.wash1 : root.pal.wash0)
                                        Behavior on color { enabled: !root.still; SwCol { pal: root.pal;} }
                                    }
                                    HoverHandler { id: procHv }
                                    MouseArea {      // right click: which network this process may use
                                        PressTint { pal: root.pal; area: parent }
                                        hoverEnabled: true
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: m => { var q = prow.mapToItem(card, m.x, m.y); root.openNetMenu({ name: prow.model.name, pids: String(prow.model.pid), net: prow.model.net || "", kind: "proc", locked: prow.model.protected === true, pid: prow.model.pid }, q.x, q.y) }
                                    }
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10; anchors.rightMargin: 10
                                        spacing: 12
                                        SwDot { Layout.alignment: Qt.AlignVCenter; color: prow.model.owner !== "" && root.ownerColor[prow.model.owner] !== undefined ? root.ownerColor[prow.model.owner] : root.dimDot }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 2
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                SwText { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; text: prow.model.name; font.weight: Font.Medium }
                                                NetTag { pal: root.pal; tagText: root.netTagText(prow.model.net || ""); net: prow.model.net || "" }
                                            }
                                            SwSmall { pal: root.pal;
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: (prow.model.owner !== "" ? prow.model.owner : "you") + (root.sortBy === "cpu" ? "  ·  CPU " + root.pct(prow.model.cpu / root.ncpu) : "")
                                            }
                                        }
                                        SwSmall { pal: root.pal; text: "PID " + prow.model.pid; opacity: procHv.hovered ? 1 : 0; Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } } }
                                        SwNums { pal: root.pal; Layout.preferredWidth: 84; text: root.fmt(prow.model.mem) }
                                        Item {
                                            Layout.preferredWidth: 48; Layout.preferredHeight: 28
                                            SwChip { pal: root.pal; still: root.still;
                                                anchors.centerIn: parent
                                                visible: !prow.model.protected
                                                opacity: procHv.hovered ? 1 : 0
                                                enabled: procHv.hovered
                                                Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } }
                                                label: "End"
                                                onClicked: root.endProc(prow.model)
                                            }
                                            SwSmall { pal: root.pal; anchors.centerIn: parent; visible: prow.model.protected; text: "core" }
                                        }
                                    }
                                    Rectangle { height: 1; color: root.pal.fill; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 10; anchors.rightMargin: 10 }
                                }
                            }
                            SwThumb { pal: root.pal; view: procList }
                            SwSmall { pal: root.pal;
                                anchors.centerIn: parent
                                visible: root.loaded && root.shownProcs.length === 0
                                text: root.query !== "" ? "Nothing matches “" + root.query + "”" : "Nothing to show here"
                            }
                        }
                    }
                }

                // ============================================================ Health
                SwPane { pal: root.pal; still: root.still; current: root.tab;
                    tabId: "health"
                    Flickable {
                        id: healthView
                        anchors.fill: parent
                        clip: true
                        contentWidth: width
                        contentHeight: healthCol.implicitHeight
                        RubberBand { pal: root.pal }
                        Column {
                            id: healthCol
                            width: healthView.width - 8
                            spacing: 18

                            Row {
                                spacing: 10
                                SwDot { anchors.verticalCenter: parent.verticalCenter; color: root.loaded ? root.healthTone : root.pal.muted }
                                SwText { pal: root.pal;
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.weight: Font.Medium
                                    text: !root.loaded ? "Reading…"
                                          : root.healthState === "over" ? "Halcyon is over its " + (root.overRam && root.overCpu ? "RAM and CPU limits" : root.overRam ? "RAM limit" : "CPU limit")
                                          : root.healthState === "near" ? "Halcyon is close to a limit" : "Halcyon is within its limits"
                                }
                            }
                            SwMeter {
                                pal: root.pal; still: root.still
                                width: parent.width
                                label: "Memory"
                                value: root.halRam; limit: root.effRam
                                valueText: root.loaded ? root.fmt(root.halRam) : "—"
                                limitText: root.fmt(root.effRam)
                                tone: root.overRam ? root.pal.bad : (root.halRam > root.effRam * 0.85 ? root.pal.warn : root.pal.good)
                            }
                            SwMeter {
                                pal: root.pal; still: root.still
                                width: parent.width
                                label: "CPU"
                                value: root.halCpu; limit: root.effCpu
                                valueText: root.loaded ? root.pct(root.halCpu) : "—"
                                limitText: root.effCpu + "%"
                                tone: root.overCpu ? root.pal.bad : (root.halCpu > root.effCpu * 0.85 ? root.pal.warn : root.pal.good)
                            }

                            // Halcyon's memory over the last minutes: which part made it step up
                            Column {
                                width: parent.width
                                spacing: 8
                                Item {
                                    width: parent.width; height: 16
                                    SwSmall { pal: root.pal; anchors.left: parent.left; text: "Memory over time" }
                                    SwSmall { pal: root.pal; anchors.right: parent.right; text: root.hist.length < 2 ? "collecting…" : "last " + Math.max(1, Math.round(root.hist.length * 5 / 60)) + " min" }
                                }
                                Canvas {
                                    id: histCv
                                    width: parent.width
                                    height: 96
                                    antialiasing: true
                                    visible: root.tab === "health"
                                    onPaint: {
                                        var c = getContext("2d")
                                        c.clearRect(0, 0, width, height)
                                        var h = root.hist
                                        if (h.length < 2) return
                                        var lo = 1e9, hi = 0
                                        for (var i = 0; i < h.length; i++) { lo = Math.min(lo, h[i].total); hi = Math.max(hi, h[i].total) }
                                        hi = Math.max(hi, lo + 20)                      // a flat line stays flat, not stretched to the edges
                                        var pad = (hi - lo) * 0.15, y0 = lo - pad, y1 = hi + pad
                                        function X(i) { return 2 + (width - 4) * i / (root.histMax - 1) + (width - 4) * (root.histMax - h.length) / (root.histMax - 1) }
                                        function Y(v) { return height - 4 - (height - 8) * (v - y0) / (y1 - y0) }
                                        c.strokeStyle = String(root.pal.wash2); c.lineWidth = 1
                                        c.beginPath(); c.moveTo(0, height - 0.5); c.lineTo(width, height - 0.5); c.stroke()
                                        c.beginPath()
                                        for (var j = 0; j < h.length; j++) { if (j === 0) c.moveTo(X(j), Y(h[j].total)); else c.lineTo(X(j), Y(h[j].total)) }
                                        c.strokeStyle = String(root.pal.textSoft); c.lineWidth = 1.5; c.lineJoin = "round"; c.stroke()
                                        c.lineTo(X(h.length - 1), height); c.lineTo(X(0), height); c.closePath()
                                        c.fillStyle = String(root.pal.wash1); c.fill()
                                        c.fillStyle = String(root.pal.muted); c.font = "10px sans-serif"
                                        c.fillText(root.fmt(hi), 4, 11); c.fillText(root.fmt(lo), 4, height - 6)
                                    }
                                    Connections { target: root; function onHistChanged() { if (root.tab === "health") histCv.requestPaint() } }
                                    onVisibleChanged: if (visible) requestPaint()
                                }
                                Repeater {
                                    model: root.growers
                                    delegate: RowLayout {
                                        id: grow
                                        required property var modelData
                                        width: parent.width
                                        spacing: 12
                                        SwText { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; text: grow.modelData.name }
                                        SwSmall { pal: root.pal; text: root.fmt(grow.modelData.from) + "  →  " + root.fmt(grow.modelData.to) }
                                        SwNums { pal: root.pal; Layout.preferredWidth: 72; color: root.pal.warn; text: "+" + root.fmt(grow.modelData.d) }
                                    }
                                }
                            }

                            // why, and what you can do: the first cause is open, click another to read it
                            Column {
                                width: parent.width
                                visible: root.shownFindings.length > 0
                                spacing: 0
                                Repeater {
                                    model: findModel
                                    delegate: Item {
                                        id: fcard
                                        required property var model
                                        required property int index
                                        readonly property color tone: model.kind === "machine" ? root.pal.warn : root.pal.bad
                                        readonly property var causes: JSON.parse(model.causesJson)
                                        readonly property var actions: JSON.parse(model.actionsJson)
                                        readonly property bool opened: root.healthOpen === "" ? index === 0 : root.healthOpen === model.key
                                        readonly property int mainAct: { for (var i = 0; i < actions.length; i++) if (actions[i].t === "preset") return i; return -1 }
                                        width: parent.width
                                        height: fcol.implicitHeight + 28

                                        Rectangle { height: 1; color: root.pal.fill; anchors.top: parent.top; width: parent.width }
                                        Column {
                                            id: fcol
                                            x: 0; y: 14
                                            width: parent.width
                                            spacing: 10
                                            Item {
                                                width: parent.width; height: 34
                                                PressTint { pal: root.pal; area: healthMa }
                                                MouseArea { id: healthMa; hoverEnabled: true; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.healthOpen = fcard.opened ? "-" : fcard.model.key }
                                                RowLayout {
                                                    anchors.fill: parent
                                                    spacing: 12
                                                    SwDot { Layout.alignment: Qt.AlignVCenter; color: fcard.tone }
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        Layout.alignment: Qt.AlignVCenter
                                                        spacing: 2
                                                        SwText { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; text: fcard.model.name; font.weight: Font.Medium }
                                                        SwSmall { pal: root.pal; text: fcard.model.kind === "ram" ? "RAM" : fcard.model.kind === "cpu" ? "CPU" : "Whole machine" }
                                                    }
                                                    ColumnLayout {
                                                        Layout.alignment: Qt.AlignVCenter
                                                        spacing: 2
                                                        SwNums { pal: root.pal; Layout.alignment: Qt.AlignRight; text: fcard.model.value }
                                                        SwSmall { pal: root.pal; Layout.alignment: Qt.AlignRight; visible: fcard.model.share > 0; text: fcard.model.share + "% of Halcyon" }
                                                    }
                                                }
                                            }
                                            Flow {
                                                width: parent.width
                                                spacing: 6
                                                Repeater {
                                                    model: fcard.actions
                                                    delegate: SwChip { pal: root.pal; still: root.still;
                                                        required property var modelData
                                                        required property int index
                                                        visible: modelData.t !== "text"
                                                        label: modelData.label
                                                        primary: fcard.index === 0 && index === fcard.mainAct
                                                        onClicked: root.runAction(modelData)
                                                    }
                                                }
                                            }
                                            Item {
                                                id: fold2
                                                width: parent.width
                                                height: fcard.opened ? fmore.implicitHeight : 0
                                                clip: true
                                                opacity: fcard.opened ? 1 : 0
                                                Behavior on height { enabled: !root.still; SwNum { pal: root.pal;} }
                                                Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } }
                                                Column {
                                                    id: fmore
                                                    x: 20
                                                    width: parent.width - 20
                                                    spacing: 6
                                                    SwSmall { pal: root.pal; width: parent.width; visible: fcard.model.detail !== ""; wrapMode: Text.WordWrap; text: fcard.model.detail }
                                                    Repeater {
                                                        model: fcard.causes
                                                        delegate: SwSmall { pal: root.pal; required property var modelData; width: fmore.width; wrapMode: Text.WordWrap; color: root.pal.text; text: "•  " + modelData }
                                                    }
                                                    Repeater {
                                                        model: fcard.actions
                                                        delegate: Column {
                                                            required property var modelData
                                                            visible: modelData.t === "text"
                                                            width: fmore.width
                                                            spacing: 1
                                                            SwSmall { pal: root.pal; width: parent.width; color: root.pal.text; font.weight: Font.Medium; text: modelData.label }
                                                            SwSmall { pal: root.pal; width: parent.width; wrapMode: Text.WordWrap; text: modelData.text || "" }
                                                        }
                                                    }
                                                    Item { width: 1; height: 4 }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SwSmall { pal: root.pal; visible: root.loaded && root.overAny && root.shownFindings.length === 0; text: "Nothing stands out: likely a short burst." }
                            SwSmall { pal: root.pal; visible: root.loaded && !root.overAny; text: "Nothing to fix." }
                            SwSmall { pal: root.pal;
                                visible: root.loaded
                                text: !root.adaptive ? "Limits: " + root.fmt(root.limRam) + " RAM  ·  " + root.limCpu + "% CPU"
                                    : root.learned ? "Limits learned from your use: " + root.fmt(root.effRam) + " RAM  ·  " + root.effCpu + "% CPU"
                                    : "Learning what is normal: day " + Math.min(root.ad.need_days || 3, Math.floor(root.ad.days || 0) + 1) + " of " + (root.ad.need_days || 3) + "  ·  limits " + root.fmt(root.limRam) + " / " + root.limCpu + "% until then"
                            }
                        }
                    }
                    SwThumb { pal: root.pal; view: healthView }
                }

                // ============================================================ Tips: what starts with the desktop and is not earning its place
                SwPane { pal: root.pal; still: root.still; current: root.tab;
                    tabId: "tips"
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14
                        SwText { pal: root.pal; text: "Not earning their place"; font.weight: Font.Medium }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            ListView {
                                id: tipList
                                anchors.fill: parent
                                clip: true
                                spacing: 0
                                RubberBand { pal: root.pal }
                                model: tipModel
                                delegate: Item {
                                    id: trow
                                    required property var model
                                    required property int index
                                    readonly property string rowKey: model.id
                                    readonly property bool safe: model.level === "safe"
                                    readonly property bool opened: root.openKey === rowKey
                                    width: ListView.view ? ListView.view.width - 8 : 0
                                    height: thead.height + tfold.height + 1
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: (tHv.hovered || trow.opened ? root.pal.wash1 : root.pal.wash0)
                                        Behavior on color { enabled: !root.still; SwCol { pal: root.pal;} }
                                    }
                                    SwHover { id: tHv; key: trow.rowKey; onPointerAt: p => root.pointerMoved(p); onRowHovered: (k, on) => root.rowHover(k, on) }
                                    Item {
                                        id: thead
                                        width: parent.width; height: 56
                                        PressTint { pal: root.pal; area: tipMa }
                                        MouseArea { id: tipMa; hoverEnabled: true; anchors.fill: parent; onClicked: root.pinnedKey = root.pinnedKey === trow.rowKey ? "" : trow.rowKey }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10; anchors.rightMargin: 10
                                            spacing: 12
                                            SwDot { Layout.alignment: Qt.AlignVCenter; color: trow.safe ? root.pal.good : root.pal.warn }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 2
                                                SwText { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; text: trow.model.name; font.weight: Font.Medium }
                                                SwSmall { pal: root.pal; text: trow.safe ? "Safe to turn off" : "Worth a look" }
                                            }
                                            SwNums { pal: root.pal; visible: trow.model.mb >= 1; Layout.preferredWidth: 84; text: "−" + root.fmt(trow.model.mb) }
                                            SwChip { pal: root.pal; still: root.still; Layout.alignment: Qt.AlignVCenter; label: "Turn off"; primary: trow.index === 0; onClicked: root.turnOff(trow.model.id) }
                                            SwChip { pal: root.pal; still: root.still; Layout.alignment: Qt.AlignVCenter; label: "Keep"; onClicked: root.keepTip(trow.model.id) }
                                        }
                                    }
                                    Item {
                                        id: tfold
                                        y: thead.height
                                        width: parent.width
                                        height: trow.opened ? why.implicitHeight + 14 : 0
                                        clip: true
                                        opacity: trow.opened ? 1 : 0
                                        Behavior on height { enabled: !root.still; SwNum { pal: root.pal;} }
                                        Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } }
                                        SwSmall { pal: root.pal; id: why; x: 30; width: parent.width - 30 - 10; wrapMode: Text.WordWrap; text: trow.model.why }
                                    }
                                    Rectangle { height: 1; color: root.pal.fill; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 10; anchors.rightMargin: 10 }
                                }
                            }
                            SwThumb { pal: root.pal; view: tipList }
                            SwText { pal: root.pal; anchors.centerIn: parent; visible: root.loaded && root.shownTips.length === 0; text: "Nothing stands out" }
                        }
                    }
                }

                // ============================================================ Unused: programs, Flatpak apps and services you barely use
                SwPane { pal: root.pal; still: root.still; current: root.tab;
                    tabId: "unused"
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            SwText { pal: root.pal; text: "Not used for"; font.weight: Font.Medium; Layout.rightMargin: 8 }
                            Repeater {
                                model: [7, 14, 30, 90]
                                delegate: SwChip { pal: root.pal; still: root.still;
                                    required property int modelData
                                    label: modelData + "d"
                                    on: root.unusedDays === modelData
                                    onClicked: root.unusedDays = modelData
                                }
                            }
                            Item { Layout.fillWidth: true }
                            SwChip { pal: root.pal; still: root.still; busy: unusedProc.running; label: "Scan again"; onClicked: root.scanUnused(true) }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            SkeletonRows {
                                pal: root.pal
                                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 44 }
                                count: Math.max(0, Math.min(5, Math.floor((parent.height - 44) / 57)))
                                rowHeight: 53
                                loading: unusedProc.running && root.tab === "unused"
                            }
                            ListView {
                                id: unusedList
                                anchors.fill: parent
                                visible: root.unused !== null && !unusedProc.running
                                clip: true
                                spacing: 0
                                RubberBand { pal: root.pal }
                                model: root.unused ? root.unused.items : []
                                delegate: Item {
                                    id: urow
                                    required property var modelData
                                    required property int index
                                    readonly property string rowKey: modelData.name + "|" + modelData.kind
                                    readonly property color tone: root.verdictTone(modelData.verdict)
                                    readonly property bool svc: modelData.kind === "service" || modelData.kind === "user service"
                                    readonly property bool opened: root.openKey === rowKey
                                    readonly property real mb: svc ? (modelData.running ? (modelData.mem_mb || 0) : 0) : (modelData.size_mb || 0)
                                    readonly property bool showDesc: !svc && modelData.desc !== "" && modelData.desc !== modelData.name
                                    width: ListView.view ? ListView.view.width - 8 : 0
                                    height: uhead.height + ufold.height + 1
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: (uHv.hovered || urow.opened ? root.pal.wash1 : root.pal.wash0)
                                        Behavior on color { enabled: !root.still; SwCol { pal: root.pal;} }
                                    }
                                    SwHover { id: uHv; key: urow.rowKey; onPointerAt: p => root.pointerMoved(p); onRowHovered: (k, on) => root.rowHover(k, on) }
                                    Item {
                                        id: uhead
                                        width: parent.width; height: 56
                                        PressTint { pal: root.pal; area: unusedMa }
                                        MouseArea { id: unusedMa; hoverEnabled: true; anchors.fill: parent; onClicked: root.pinnedKey = root.pinnedKey === urow.rowKey ? "" : urow.rowKey }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10; anchors.rightMargin: 10
                                            spacing: 12
                                            SwDot { Layout.alignment: Qt.AlignVCenter; color: urow.tone }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 2
                                                SwText { pal: root.pal; Layout.fillWidth: true; elide: Text.ElideRight; text: urow.modelData.name; font.weight: Font.Medium }
                                                SwSmall { pal: root.pal;
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: (urow.modelData.on_demand ? "On demand" : urow.modelData.verdict === "remove" ? (urow.svc ? "Turn off" : "Remove") : urow.modelData.verdict === "keep" ? "Keep" : "Your call")
                                                          + "  ·  " + urow.modelData.kind + (urow.modelData.launches ? "  ·  started " + urow.modelData.launches + "× from the launcher" : "")
                                                }
                                            }
                                            SwNums { pal: root.pal; visible: urow.mb >= 1; Layout.preferredWidth: 110; text: "−" + root.fmt(urow.mb) + (urow.svc ? " RAM" : " disk") }
                                            SwChip { pal: root.pal; still: root.still;
                                                Layout.alignment: Qt.AlignVCenter
                                                label: urow.modelData.on_demand ? "Start on demand" : urow.svc ? "Turn off" : "Remove"
                                                primary: urow.index === 0 && urow.modelData.verdict === "remove"
                                                onClicked: {
                                                    root.consoleRequested(urow.modelData.cmd)
                                                    root.note = "In the console: " + urow.modelData.cmd + "   (press Enter there to run it)"
                                                }
                                            }
                                        }
                                    }
                                    Item {
                                        id: ufold
                                        y: uhead.height
                                        width: parent.width
                                        height: urow.opened ? ucol.implicitHeight + 14 : 0
                                        clip: true
                                        opacity: urow.opened ? 1 : 0
                                        Behavior on height { enabled: !root.still; SwNum { pal: root.pal;} }
                                        Behavior on opacity { enabled: !root.still; SwNum { pal: root.pal; fast: true } }
                                        Column {
                                            id: ucol
                                            x: 30
                                            width: parent.width - 30 - 10
                                            spacing: 4
                                            SwSmall { pal: root.pal; width: parent.width; visible: urow.showDesc; wrapMode: Text.WordWrap; color: root.pal.text; text: urow.modelData.desc }
                                            SwSmall { pal: root.pal; width: parent.width; wrapMode: Text.WordWrap; text: urow.modelData.why }
                                        }
                                    }
                                    Rectangle { height: 1; color: root.pal.fill; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 10; anchors.rightMargin: 10 }
                                }
                            }
                            SwThumb { pal: root.pal; view: unusedList }
                            SwText { pal: root.pal;
                                anchors.verticalCenterOffset: unusedProc.running ? 22 - parent.height / 2 : 0
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 40, 520)
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                visible: unusedProc.running || root.unused === null || (root.unused.items || []).length === 0
                                text: unusedProc.running ? "Scanning, up to 30 seconds…"
                                    : root.unusedErr !== "" ? root.unusedErr
                                    : root.unused ? root.unused.summary : ""
                            }
                        }
                    }
                }
            }

            // only the answer to what you just did
            SwSmall { pal: root.pal;
                visible: root.note !== ""
                Layout.fillWidth: true
                text: root.note
                wrapMode: Text.Wrap
            }
        }

        // ---- right click on a row: the network menu
        Item {
            id: netPop
            z: 50
            anchors.fill: parent
            visible: root.netMenu !== null
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onPressed: m => { root.netMenu = null; m.accepted = true } }
            Rectangle {
                id: netBox
                readonly property var mm: root.netMenu || ({})
                readonly property bool noProc: (mm.pids || "") === ""
                width: 330
                height: netCol.implicitHeight + 20
                radius: 14
                x: Math.max(12, Math.min(card.width - width - 12, mm.x || 0))
                y: Math.max(12, Math.min(card.height - height - 12, mm.y || 0))
                transform: GrowFrom { pal: root.pal; shown: root.netMenu !== null; ox: Math.max(0, Math.min(netBox.width, (netBox.mm.x || 0) - netBox.x)); oy: Math.max(0, Math.min(netBox.height, (netBox.mm.y || 0) - netBox.y)) }
                color: Qt.alpha(root.pal.bg, 0.98)
                border.width: 1
                border.color: root.pal.line
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onPressed: m => { m.accepted = true } }
                Column {
                    id: netCol
                    x: 10; y: 10
                    width: parent.width - 20
                    spacing: 2
                    // who this is
                    Item {
                        width: parent.width; height: 46
                        RowTile { pal: root.pal; id: nAv; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; label: netBox.mm.name || "?"; tone: root.pal.muted }
                        Column {
                            anchors { left: nAv.right; leftMargin: 10; right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 1
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight; text: netBox.mm.name || ""; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight
                                text: netBox.mm.kind === "proc" ? "Process " + (netBox.mm.pid || "") : (netBox.noProc ? "Not running now" : (String(netBox.mm.pids).split(",").length + " processes"))
                                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap }
                        }
                    }
                    SwSmall { pal: root.pal; leftPadding: 6; topPadding: 4; bottomPadding: 4; text: "Network" }
                    Repeater {
                        model: root.netChoices
                        delegate: Rectangle {
                            id: nc
                            required property var modelData
                            readonly property bool usable: modelData.up && !netBox.noProc
                            readonly property bool cur: (netBox.mm.net === "" ? "default" : (netBox.mm.net === "off" ? "off" : netBox.mm.net)) === modelData.id
                            width: netCol.width; height: 46; radius: netBox.radius - netCol.x
                            color: ncMa.containsMouse && nc.usable ? root.pal.wash2 : (nc.cur ? root.pal.wash1 : "transparent")
                            opacity: nc.usable ? 1 : 0.4
                            Behavior on color { enabled: !root.still; SwCol { pal: root.pal;} }
                            Rectangle {      // the choice marker: a ring, filled for the current one
                                id: ring
                                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 16; height: 16; radius: 8
                                color: "transparent"; border.width: 2
                                border.color: nc.cur ? root.pal.text : root.pal.mutedSoft
                                Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: root.pal.text; visible: nc.cur }
                            }
                            Column {
                                anchors { left: ring.right; leftMargin: 12; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 1
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight; text: nc.modelData.title; color: nc.modelData.k === "off" && nc.usable && ncMa.containsMouse ? root.pal.bad : root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: nc.cur ? Font.Medium : Font.Normal }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight; text: nc.modelData.sub; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap }
                            }
                            PressTint { pal: root.pal; area: ncMa; hover: false }
                            MouseArea { id: ncMa; anchors.fill: parent; enabled: nc.usable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setNet(nc.modelData) }
                        }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: root.nets.length === 0
                        width: parent.width; leftPadding: 6; topPadding: 4; bottomPadding: 4; wrapMode: Text.WordWrap
                        text: "No other network is connected right now."
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        width: parent.width; leftPadding: 6; rightPadding: 6; topPadding: 6; bottomPadding: 6; wrapMode: Text.WordWrap
                        text: netBox.noProc ? "Start the program first." : "Needs your password. Open connections may reconnect."
                        color: root.pal.mutedHi; font.family: root.pal.uiFont; font.pixelSize: 12
                    }
                    Rectangle {      // End, for a single process
                        visible: netBox.mm.kind === "proc" && !netBox.mm.locked
                        width: parent.width; height: 40; radius: netBox.radius - netCol.x
                        color: endMa.containsMouse ? Qt.alpha(root.pal.bad, 0.14) : "transparent"
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } text: "End this process"; color: root.pal.bad; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                        PressTint { pal: root.pal; area: endMa; hover: false }
                        HoldArea { id: endMa; anchors.fill: parent; barColor: root.pal.bad; onConfirmed: { var mm = root.netMenu; root.netMenu = null; root.endProc({ pid: mm.pid, name: mm.name }) } }
                    }
                }
            }
        }
    }
}
