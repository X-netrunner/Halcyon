import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "DeskSpots.js" as DS
import "BarLayout.js" as BL
import "SettingsRows.js" as SR
import "Greys.js" as Greys

// Rice settings: one centred window, blurred backdrop, "node" cards in the same look as the SUPER+TAB tree.
// Everything here is applied live and remembered (settings.json); Hyprland values are re-applied when the island starts.
//   Esc or a click outside closes it.   Open: gear in the utilities panel, `>settings`, SUPER+I.
Scope {
    id: root
    readonly property var settingsScope: root
    property var pal
    property string sysmode: ""
    property bool open: false
    // the window stays a moment after it closes, so its fade-out plays (it used to vanish at once)
    property bool linger: false
    Connections { target: root; function onOpenChanged() { if (!root.open) { root.linger = true; lingerT.restart() } } }
    Timer { id: lingerT; interval: (root.pal ? root.pal.dMed : 300) + 80; onTriggered: root.linger = false }
    property bool consoleOpen: false
    // the island's own picture picker over the Settings window (SetProfile's Browse): browseImage(start, function (path) {})
    property bool imgPickOpen: false
    property string imgPickStart: ""
    property var imgPickCb: null
    function browseImage(start, cb) { imgPickStart = start; imgPickCb = cb; imgPickOpen = true }

    // state (owned by shell.qml)
    property bool autoHide: false
    property bool clickMode: false
    property bool dnd: false
    property bool gaming: false
    property bool profileStars: true
    property var starData: null
    property real glassShift: 0
    property real motion: 1
    property int rounding: 18
    property int gaps: 8
    property bool blur: true
    property bool shadows: true
    property bool hyprAnim: true
    property int notifHistoryMax: 30
    property int notifMax: 5
    property bool compactSpecial: true
    property bool routeApps: true
    property bool routeShow: false
    property bool clock24: false
    property bool growthOn: true
    property double growthMin: 0
    property bool superTap: true
    property bool termFollow: true
    property real colorBoost: 1.0
    property real growthFullMin: 4320
    readonly property real growth: Math.min(1, growthMin / growthFullMin)
    property int idleLock: 5
    property int idleSleep: 30
    property int idleDim: 3
    property int avIdle: 99
    property bool osdOn: true
    property string theme: "dark"          // dark | light (what is on right now)
    property bool themeAuto: false          // Theme = Auto: it follows the wallpaper (shell.qml autoWanted)
    property bool compactWs: true          // windows on workspace 3 move to 1 when nothing is before them
    property string hoverAction: "none"    // what hovering the bar does: none | perf | media | stats
    property string barScroll: "medium"    // how far you scroll / swipe on the bar to change page: low | medium | high
    property real scrollTouch: 0.3         // Hyprland touchpad scroll_factor
    property real scrollMouse: 1.0         // Hyprland (mouse wheel) scroll_factor
    property string barPadding: "normal"   // low | normal | high (bar height, distance from the top, side padding)
    property string powerMgr: "halcyon"    // halcyon | power-profiles-daemon | tlp | auto-cpufreq | tuned
    property var env: null                 // the shell (shell.qml): the Widget builder previews the widgets with its live feeds
    signal editOnDesktop(string which)        // "desktop" or "lock": place the widgets of that screen (shell.qml opens the desktop editor on it)
    property string wallpaperPath: ""      // the wallpaper in use (shell.qml): the Desktop builder's little preview shows it
    property bool borderAsk: false          // the bar was just turned off while the screen border is on: asks whether to turn the border off too
    property var opt: ({})                 // the extra settings (shell.qml "opt"): colour cycling, workspaces, clock, popups ...
    property bool avAiOn: false              // AI review of antivirus alerts is on (shell.qml reads it from scripts/antivirus-ai.sh)
    property var hyCur: ({})               // Hyprland values as they are now (shell.qml): where the sliders start

    // ---- Tools: what is switched on right now (scripts/tool-state.sh), so a switch always shows the truth
    property var tools: ({ nightlight: false, nightlightOk: true, touchpad: true, gestures: true, wifips: false, wifiOk: true, temp: 4000 })
    property string toolPending: ""
    readonly property var toolActions: ({ nightlight: "nightlight", touchpad: "touchpad", gestures: "gestures", wifips: "wifi-powersave" })
    function toolFlip(k) {
        noteUse(k)
        var t = JSON.parse(JSON.stringify(tools))
        t[k] = !t[k]
        tools = t                       // show it at once; the real state is read again below
        toolPending = k
        action(toolActions[k])
        toolAgain.restart()
    }
    Timer { id: toolAgain; interval: 1000; onTriggered: { root.toolPending = ""; if (!toolProc.running) toolProc.running = true } }
    Timer { interval: 3000; running: root.open; repeat: true; triggeredOnStart: true; onTriggered: if (!toolProc.running) toolProc.running = true }
    Process {
        id: toolProc
        command: ["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/tool-state.sh"]
        stdout: StdioCollector { onStreamFinished: { if (root.toolPending !== "") return; try { root.tools = JSON.parse(text) } catch (e) {} } }
    }

    // ---- Startup & background (scripts/startup-conf.sh): tray applets, polkit agent, GPU. Keys \"st:NAME\" in the tree below.
    property var startup: ({ NM_APPLET: false, BLUEMAN: false, POLKIT: "auto", GPU: "igpu", FILE_ICONS: "medium", CLIPBOARD: true, GESTURES: true, AUDIO_FOCUS: true, AUDIO_RESUME: true, AUDIO_DELAY: "2", PORTAL: "login", has: ({ nm: true, blueman: true, hyprpolkit: true, gnome: true, kde: true, nvidia: false, safety: false }) })
    property string startupNote: ""        // "applies at the next login" hint after changing the agent or the GPU
    readonly property string startupScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/startup-conf.sh"
    // every change in the tree goes through here: "st:" values are written by the script, everything else goes to shell.qml
    // ---- Often used (top of Discover): how often each row was changed (opt.setUse = { key or "act:<id>": count }); the most used rows
    // are listed there. A slider dragged or the same row clicked again within 3 s counts once.
    property string _lastUse: ""
    property double _lastUseMs: 0
    function noteUse(key) {
        if (typeof key !== "string" || key === "" || key.indexOf("pair:") === 0) return
        var now = Date.now()
        if (key === _lastUse && now - _lastUseMs < 3000) { _lastUseMs = now; return }
        _lastUse = key; _lastUseMs = now
        var u = {}, src = opt && opt.setUse ? opt.setUse : {}
        for (var k in src) u[k] = src[k]
        u[key] = (u[key] || 0) + 1
        setting("opt:setUse", u)
    }
    Connections { target: root; function onAction(id) { root.noteUse("act:" + id) } }
    readonly property int oftenMax: 8
    // the rows of "Often used": the original rows (any `when` still applies), most used first
    readonly property var oftenItems: {
        var u = opt && opt.setUse ? opt.setUse : {}, all = []
        for (var g = 0; g < groups.length; g++) {
            if (groups[g].id === "often") continue
            for (var i = 0; i < groups[g].items.length; i++) {
                var it = groups[g].items[i]
                var k = it.type === "action" ? "act:" + it.id : it.key
                if (!k || !(u[k] >= 1) || it.type === "custom") continue
                var c = {}
                for (var x in it) c[x] = it[x]
                delete c.adv
                c.desc = groups[g].title + (it.desc ? " · " + it.desc : "")         // where it lives
                all.push({ n: u[k], it: c })
            }
        }
        all.sort(function (a, b) { return b.n - a.n })
        var out = []
        for (var j = 0; j < all.length && j < oftenMax; j++) out.push(all[j].it)
        return out
    }
    property var wiper: null                 // the window's ThemeWipe, while the window exists
    function change(key, v) {
        noteUse(key)
        if (key === "opt:barStyle" && v === "off" && root.opt && root.opt.frame === true) {      // the border is part of the bar's look: ask, do not decide
            setting(key, v)
            borderAsk = true
            return
        }
        if (typeof key === "string" && key.indexOf("pair:") === 0) {
            var pr = pairs[key.substring(5)]
            for (var i = 0; i < pr.length; i++) setting("opt:" + pr[i], v)
            return
        }
        if (typeof key === "string" && key.indexOf("bl:") === 0) {       // one field of the bar's layout; BarLayout.js keeps the rest of it as it is
            var bk = key.substring(3)
            var b0 = BL.normalize(opt ? opt.barLayout : null)
            var b1 = bk === "shape" ? BL.setShape(b0, v) : bk === "side" ? BL.setSide(b0, v) : bk === "rstyle" ? BL.setRStyle(b0, v)
                   : bk === "caps" ? BL.setCaps(b0, v) : bk === "spMode" ? BL.setSpMode(b0, v) : bk === "statusBt" ? BL.setStatusBt(b0, v) : null
            if (b1) setting("opt:barLayout", b1)
            return
        }
        if (key === "fc:PRESET") {                       // Timer: 25 / 5, 50 / 10 or Custom, written to the same keys as before
            if (v === "custom") { focusCustom = true; focusConf = JSON.parse(JSON.stringify(focusConf)); return }
            var pv = focusPresets[v]
            if (!pv) return
            focusCustom = false
            var fcp = JSON.parse(JSON.stringify(focusConf)), args = ["x", focusScript]
            for (var pk in pv) { fcp[pk] = pv[pk]; args.push(pk, pv[pk] === true ? "1" : String(pv[pk])) }
            focusConf = fcp
            Quickshell.execDetached(["bash", "-c", "s=\"$1\"; shift; while [ $# -gt 1 ]; do bash \"$s\" set \"$1\" \"$2\"; shift 2; done"].concat(args))
            focusAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("fc:") === 0) {
            var fk = key.substring(3)
            var fc = JSON.parse(JSON.stringify(focusConf))
            fc[fk] = v
            focusConf = fc
            Quickshell.execDetached(["bash", focusScript, "set", fk, (v === true ? "1" : v === false ? "0" : String(v))])
            focusAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("rmwhen:") === 0) {     // "off" = reminder off; else it is on with that interval
            var rw = key.substring(7)                                       // BACKUP | SAFETY
            if (rw === "SAFETY" && !(startup.has && startup.has.safety)) return
            if (v === "off") { change("rm:" + rw + "_REMIND", false); return }
            var wasOn = !!(remind && remind[rw + "_REMIND"])
            var rcw = JSON.parse(JSON.stringify(remind))
            rcw[rw + "_EVERY"] = v
            rcw[rw + "_REMIND"] = true
            remind = rcw
            // one shell, so the two writes of the script never overlap; turning it on again only when it was off keeps the running count
            Quickshell.execDetached(["bash", "-c", "bash \"$1\" set \"$2\" \"$3\"" + (wasOn ? "" : " && bash \"$1\" set \"$4\" 1"), "x", remindScript, rw + "_EVERY", String(v), rw + "_REMIND"])
            remindAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("rm:") === 0) {
            var rk = key.substring(3)
            if (rk.indexOf("SAFETY") === 0 && !(startup.has && startup.has.safety)) return       // the safety check is not installed
            var rc = JSON.parse(JSON.stringify(remind))
            rc[rk] = v
            remind = rc
            Quickshell.execDetached(["bash", remindScript, "set", rk, (v === true ? "1" : v === false ? "0" : String(v))])
            remindAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("pm:") === 0) {       // the Auto power manager's numbers: ~/.config/Halcyon/power.conf
            var pk = key.substring(3)
            var pc = JSON.parse(JSON.stringify(pmConf))
            pc[pk] = Number(v)
            pmConf = pc                                                    // shown at once; the daemon picks the file up by itself
            Quickshell.execDetached(["bash", pmScript, "set", pk, String(Number(v))])
            return
        }
        if (typeof key === "string" && key.indexOf("fx:") === 0) {
            if (key === "fx:safe") {
                root.action(v ? "fx-safe-on" : "fx-safe-off")
                return
            }
            if (key === "fx:profile" && !fxConf.safe) {
                var fc2 = JSON.parse(JSON.stringify(fxConf))
                fc2.profile = v                                 // show it at once; the real state is read again below
                fxConf = fc2
                setting("fxProfile", v)
                fxAgain.restart()
            }
            return
        }
        if (key === "quiet:mode") {                      // Do not disturb: Off / Errors only / On, written to the same two keys as before
            if (v === "on") { if (!dnd) setting("dnd", true); return }       // the Errors-only flag is left as it was
            if (dnd) setting("dnd", false)
            var wantErr = v === "errors"
            if ((opt && opt.connErrOnly === true) !== wantErr) setting("opt:connErrOnly", wantErr)
            return
        }
        if (key === "ai:enabled") {                      // the master AI switch (scripts/ai-models.py master on|off)
            var aiNow = JSON.parse(JSON.stringify(ai))
            aiNow.enabled = (v === true)
            ai = aiNow                                   // show it at once; the real state is read again below
            Quickshell.execDetached(["python3", aiScript, "master", v === true ? "on" : "off"])
            aiAgain.restart()
            notesAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("nt:") === 0) {
            var nk = key.substring(3)
            var ncf = JSON.parse(JSON.stringify(notesConf))
            ncf[nk] = v
            notesConf = ncf                                // show it at once; the real state is read again below
            Quickshell.execDetached(["python3", notesScript, "set", nk, (v === true ? "1" : v === false ? "0" : String(v))])
            notesAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("gr:") === 0) {
            var gk = key.substring(3)
            var gc = JSON.parse(JSON.stringify(greeting))
            gc[gk] = v
            greeting = gc                                  // show it at once
            Quickshell.execDetached(["bash", greetScript, "set", gk, String(v)])
            return
        }
        if (key === "st:AUDIO_MODE") {                   // One thing plays at a time: Off / Pause / Pause and resume, written to the same two keys as before
            var wantF = v !== "off", wantR = v === "resume"
            var sta = JSON.parse(JSON.stringify(startup))
            sta.AUDIO_FOCUS = wantF; sta.AUDIO_RESUME = wantR
            startup = sta                                // show it at once; the real state is read again below
            Quickshell.execDetached(["bash", "-c", "bash \"$1\" set AUDIO_FOCUS \"$2\" && bash \"$1\" set AUDIO_RESUME \"$3\"", "x", startupScript, wantF ? "1" : "0", wantR ? "1" : "0"])
            startupAgain.restart()
            return
        }
        if (typeof key === "string" && key.indexOf("st:") === 0) {
            var k = key.substring(3)
            if (k === "FIREWALL") { root.action("firewall-select:" + String(v)); startupAgain.restart(); return }
            if (k === "ANTIVIRUS") { root.action("antivirus-select:" + String(v)); startupAgain.restart(); return }   // root: shell.qml runs it in the console
            var st = JSON.parse(JSON.stringify(startup))
            st[k] = v
            startup = st                                   // show it at once; the real state is read again below
            Quickshell.execDetached(["bash", startupScript, "set", k, (v === true ? "1" : v === false ? "0" : String(v))])
            if (k === "POLKIT" || k === "GPU" || k === "PORTAL") startupNote = "Applies the next time you log in."
            startupAgain.restart()
            return
        }
        // light / dark opens in a circle from where you clicked
        if (key === "theme" && wiper) { wiper.run(function () { root.setting(key, v) }); return }
        setting(key, v)
    }
    Timer { id: startupAgain; interval: 900; onTriggered: if (!startupProc.running) startupProc.running = true }
    Process {
        id: startupProc
        command: ["bash", root.startupScript, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.startup = JSON.parse(text) } catch (e) {} } }
    }

    // ---- Notes (scripts/halcyon-notes.py): should the local Ollama model sort new notes into tasks? Keys "nt:NAME" in the tree below.
    property var notesConf: ({ NOTES_SUMMARY: false, NOTES_OCR: true, NOTES_VLM: false, tesseract: null, vlmModel: "", NOTES_AI: false, NOTES_OVERVIEW: false, NOTES_AI_MODE: "ask", NOTES_NUDGE_HOURS: "3", NOTES_NUDGE_MAX: "4", ollama: null, model: "" })
    readonly property string notesScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-notes.py"
    Timer { id: notesAgain; interval: 900; onTriggered: if (!notesProc.running) notesProc.running = true }
    Process {
        id: notesProc
        command: ["python3", root.notesScript, "conf"]
        stdout: StdioCollector { onStreamFinished: { try { root.notesConf = JSON.parse(text) } catch (e) {} } }
    }

    // ---- Profiles and Safe mode (scripts/halcyon-fx.py). Keys "fx:NAME" in the tree below; the choice itself is made by shell.qml (fxProfile).
    property var fxConf: ({ profile: "custom", safe: false })
    readonly property string fxScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-fx.py"
    Timer { id: fxAgain; interval: 1800; onTriggered: if (!fxProc.running) fxProc.running = true }
    Process {
        id: fxProc
        command: ["python3", root.fxScript, "status", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { root.fxConf = JSON.parse(text) } catch (e) {} } }
    }
    Connections { target: root; function onOpenChanged() { if (root.open && !fxProc.running) fxProc.running = true } }

    // ---- Auto power manager (scripts/power-conf.sh, read by src/power-manager). Keys "pm:NAME" in the tree below.
    property var pmConf: ({})
    readonly property string pmScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/power-conf.sh"
    function pmReload() { if (!pmProc.running) pmProc.running = true }
    Process {
        id: pmProc
        command: ["bash", root.pmScript, "dump"]
        stdout: StdioCollector { onStreamFinished: { try { root.pmConf = JSON.parse(text) } catch (e) {} } }
    }
    Connections { target: root; function onOpenChanged() { if (root.open) root.pmReload() } }

    // ---- Terminal greeting (scripts/greeting-conf.sh): which logo the fish greeting shows. Keys "gr:LOGO" in the tree below.
    // The buttons (paste / edit / preview) are handled in shell.qml; this window only re-reads the choice afterwards, because
    // pasting or editing switches the greeting to "custom".
    property var greeting: ({ LOGO: "adaptive", custom: false })
    readonly property string greetScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/greeting-conf.sh"
    Timer { id: greetAgain; interval: 900; onTriggered: if (!greetProc.running) greetProc.running = true }
    Process {
        id: greetProc
        command: ["bash", root.greetScript, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.greeting = JSON.parse(text) } catch (e) {} } }
    }
    Connections {
        target: root
        function onAction(id) {
            if (id.indexOf("greeting-") === 0) greetAgain.restart()
            if (id === "fx-safe-on" || id === "fx-safe-off") {       // the button that no longer applies goes away at once; the real state is read again a moment later
                var fcs = JSON.parse(JSON.stringify(root.fxConf))
                fcs.safe = (id === "fx-safe-on")
                root.fxConf = fcs
                fxAgain.interval = 2600; fxAgain.restart()
            }
        }
    }

    // ---- Backup / safety-check reminders (scripts/remind.sh): keys "rm:NAME" in the tree below. The automatic safety-check run
    // (root, behind your sudo password) is the custom leaf at the end of Settings > Security; its state comes in as remind.auto.
    property var remind: ({ BACKUP_REMIND: false, BACKUP_EVERY: "7", BACKUP_DAYS: 14, SAFETY_REMIND: false, SAFETY_EVERY: "30", SAFETY_DAYS: 14, backupAgo: "never", safetyAgo: "never", auto: ({ on: false, days: 0, every: "custom" }) })
    readonly property string remindScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/remind.sh"
    readonly property string autoScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/safety-auto.sh"
    Timer { id: remindAgain; interval: 700; onTriggered: if (!remindProc.running) remindProc.running = true }
    Timer { interval: 30000; running: root.open; repeat: true; onTriggered: if (!remindProc.running) remindProc.running = true }   // keeps the scan clock honest while Settings is open
    Process {
        id: remindProc
        command: ["bash", root.remindScript, "conf"]
        stdout: StdioCollector { onStreamFinished: { try { root.remind = JSON.parse(text) } catch (e) {} } }
    }

    // ---- Timelines elsewhere (scripts/timeline.py): when the wallpaper last changed, when the system was last updated and the
    // Focus streak. It only READS files that already exist and prints one line of JSON; it runs while Settings is open (at
    // open, every 60 s, and a moment after the wallpaper changes) and never while it is closed.
    property var tl: ({})
    readonly property string timelineScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/timeline.py"
    Timer { id: tlAgain; interval: 1500; onTriggered: if (!tlProc.running) tlProc.running = true }
    Timer { interval: 60000; running: root.open; repeat: true; onTriggered: if (!tlProc.running) tlProc.running = true }
    onWallpaperPathChanged: if (root.open) tlAgain.restart()
    Process {
        id: tlProc
        command: ["python3", root.timelineScript, "conf"]
        stdout: StdioCollector { onStreamFinished: { try { root.tl = JSON.parse(text) } catch (e) {} } }
    }

    // ---- Focus mode (scripts/focus.sh): options are keys "fc:NAME" in the tree below; the block list is the custom leaf at the end
    property var focusConf: ({ LENGTH: 25, POMODORO: false, BREAK: 5, LONG_BREAK: 15, CYCLES: 4, DND: true, CAFFEINE: true, BLOCK: true, CLOSE_RUNNING: true, BREAK_FREE: true, apps: [] })
    property bool focusCustom: false         // Timer: Custom picked (the length and break rows show); a timer that matches no preset reads as Custom as well
    readonly property var focusPresets: ({ "25-5": { LENGTH: 25, POMODORO: true, BREAK: 5, LONG_BREAK: 15, CYCLES: 4 }, "50-10": { LENGTH: 50, POMODORO: true, BREAK: 10, LONG_BREAK: 30, CYCLES: 3 } })
    property var focusApps: ({ blocked: [], open: [] })
    readonly property string focusScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/focus.sh"
    signal focusOptionsChanged()              // shell.qml reloads what the utilities box shows
    function focusLoad() { if (!focusConfProc.running) focusConfProc.running = true; if (!focusAppsProc.running) focusAppsProc.running = true }
    function focusApp(what, cls) {         // block | unblock; cls may be one class or a list of them (one call, one write)
        Quickshell.execDetached(["bash", focusScript, what].concat(cls))
        focusAgain.restart()
    }
    Timer { id: focusAgain; interval: 500; onTriggered: { root.focusLoad(); root.focusOptionsChanged() } }
    Timer { interval: 4000; running: root.open && !root.collapsed.focus; repeat: true; onTriggered: if (!focusAppsProc.running) focusAppsProc.running = true }
    Process {
        id: focusConfProc
        command: ["bash", root.focusScript, "conf"]
        stdout: StdioCollector { onStreamFinished: { try { root.focusConf = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: focusAppsProc
        command: ["bash", root.focusScript, "apps"]
        stdout: StdioCollector { onStreamFinished: { try { root.focusApps = JSON.parse(text) } catch (e) {} } }
    }

    // ---- AI advisor model (scripts/ai-models.py): what is installed, the online catalog, the download in progress
    property var ai: ({ enabled: true, installed: [], catalog: [], current: "", pull: null, running: true, ollama: true, source: "", hw: ({}), envOverride: false })
    readonly property string aiScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/ai-models.py"
    readonly property bool aiLoading: aiProc.running
    function aiLoad(refresh) {
        aiProc.command = ["python3", aiScript, "list"].concat(refresh ? ["--refresh"] : [])
        if (!aiProc.running) aiProc.running = true
    }
    function aiUse(name) {                                  // an installed model: switch at once
        Quickshell.execDetached(["python3", aiScript, "use", name])
        var a = JSON.parse(JSON.stringify(ai)); a.current = name; ai = a
        aiAgain.restart()
    }
    function aiPull(name) {                                 // an online one: download it, and switch to it when it is there
        Quickshell.execDetached(["python3", aiScript, "pull", name, "--use"])
        var a = JSON.parse(JSON.stringify(ai)); a.pull = { name: name, pct: 0, status: "starting", done: false, error: "" }; ai = a
        aiAgain.restart()
    }
    function aiCancel() { Quickshell.execDetached(["python3", aiScript, "cancel"]); aiAgain.restart() }
    function aiRemove(name) { Quickshell.execDetached(["python3", aiScript, "rm", name]); aiAgain.restart() }
    Timer { id: aiAgain; interval: 900; onTriggered: root.aiLoad(false) }
    Timer {                                                 // while a download runs: its progress, once a second
        interval: 1000; repeat: true
        running: root.open && !!root.ai.pull && !root.ai.pull.done
        onTriggered: if (!aiPullProc.running) aiPullProc.running = true
    }
    Process {
        id: aiProc
        stdout: StdioCollector { onStreamFinished: { try { root.ai = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: aiPullProc
        command: ["python3", root.aiScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text), a = JSON.parse(JSON.stringify(root.ai))
                    a.pull = d.name ? d : null
                    root.ai = a
                    if (d.done) root.aiLoad(false)          // finished: the installed list and the model in use changed
                } catch (e) {}
            }
        }
    }

    // ---- options that exist twice (island AND notch): ONE entry in the tree writes both. Keys "pair:NAME".
    readonly property var pairs: ({
        ws: ["islWs", "notchWs"], wsMin: ["islWsMin", "notchWsMin"], specials: ["islSpecials", "notchSpecials"],
        viz: ["islViz", "notchViz"], time: ["islTime", "notchTime"], date: ["clockDate", "notchDate"],
        combo: ["islCombo", "notchCombo"], wifi: ["islWifi", "notchWifi"], wifiStyle: ["islWifiStyle", "notchWifiStyle"],
        bt: ["islBtMode", "notchBtMode"], bat: ["islBat", "notchBat"], batPct: ["islBatPct", "notchBatPct"],
        caffeine: ["islCaffeine", "notchCaffeine"], spacing: ["islSpacing", "notchSpacing"]
    })

    // default apps (scripts/apps.sh): what is installed per kind, and the one in use
    property var apps: ({ terminal: [], browser: [], files: [], editor: [], music: [], chat: [], current: ({ terminal: "", browser: "", files: "", editor: "", music: "", chat: "" }) })
    readonly property string appsScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/apps.sh"
    function setApp(kind, id) {
        Quickshell.execDetached(["bash", appsScript, "set", kind, id])
        var a = JSON.parse(JSON.stringify(apps))
        a.current[kind] = id
        apps = a                     // show it at once; the list is re-read below
        appsAgain.restart()
    }
    // a website as a chat app (scripts/apps.sh add-web): it is chosen at once, and SUPER+D opens it in your browser
    function addWebApp(name, url) {
        Quickshell.execDetached(["bash", appsScript, "add-web", name, url])
        appsAgain.restart()
    }
    function removeWebApp(id) {
        Quickshell.execDetached(["bash", appsScript, "remove-web", id])
        appsAgain.restart()
    }
    // wallpaper folder (scripts/wallpapers.sh): the folder, the wallpaper in use, every image in it
    property string pendingWallpaper: ""
    property var wp: ({ dir: "", current: "", files: [] })
    property string wpText: ""
    readonly property string wpScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/wallpapers.sh"
    function wpAct(a) {
        if (a === "wallpaper" || a === "wallpaper-back" || a === "wallpaper-keep") { action(a); return }     // handled by the shell (Wallpaper.qml)
        // the file manager / picker window opens below this overlay, so get out of its way first
        if (a === "open" || a === "add" || a === "choose-dir") hide()
        Quickshell.execDetached(["bash", wpScript, a])
        wpAgain.restart()
    }
    function pickWallpaper(path) {
        var d = JSON.parse(JSON.stringify(wp))
        d.current = path
        wp = d                           // show the choice at once; the list is re-read below
        wallpaperSet(path)
        wpAgain.restart()
    }
    // the colours of every wallpaper (scripts/wallpapers.sh colors): { path: ["#accent", "#accent2", ...] }, read while the gallery is open
    property var wpColors: ({})
    property var wpColorsNew: ({})
    Timer {
        id: wpColorFlush
        interval: 120
        onTriggered: { root.wpColors = Object.assign({}, root.wpColors, root.wpColorsNew); root.wpColorsNew = ({}) }
    }
    Process {
        id: wpColorProc
        command: ["bash", root.wpScript, "colors"]
        stdout: SplitParser {
            onRead: line => {
                var i = line.indexOf("\t")
                if (i <= 0) return
                try { root.wpColorsNew[line.substring(0, i)] = JSON.parse(line.substring(i + 1)) } catch (e) { return }
                wpColorFlush.restart()
            }
        }
    }
    onGalleryOpenChanged: {
        if (galleryOpen) { galleryUnload.stop(); galleryLoaded = true; if (!wpColorProc.running) wpColorProc.running = true }
        else galleryUnload.restart()
    }
    Timer { id: wpAgain; interval: 1500; onTriggered: if (!wpProc.running) wpProc.running = true }
    Timer { id: wpPoll; interval: 4000; running: root.open || root.galleryOpen; repeat: true; triggeredOnStart: true; onTriggered: if (!wpProc.running) wpProc.running = true }
    Process {
        id: wpProc
        command: ["bash", root.wpScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root.wpText) return          // nothing changed: keep the thumbnails as they are
                root.wpText = text
                try { root.wp = JSON.parse(text) } catch (e) {}
                if (root.galleryOpen && !wpColorProc.running) wpColorProc.running = true      // new pictures: read their colours
            }
        }
    }

    Timer { id: appsAgain; interval: 600; onTriggered: if (!appsProc.running) appsProc.running = true }
    Process {
        id: appsProc
        command: ["bash", root.appsScript, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.apps = JSON.parse(text) } catch (e) {} } }
    }

    // your own command per special workspace (scripts/special.sh): { special, music, communication, sysmon }, "" = the default
    property var specialCmds: ({})
    readonly property string specialScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/special.sh"
    function setSpecial(id, cmd) {
        var m = JSON.parse(JSON.stringify(specialCmds))
        m[id] = cmd
        specialCmds = m
        Quickshell.execDetached(["bash", specialScript, "set", id, cmd])
    }
    Process {
        id: specialProc
        command: ["bash", root.specialScript, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.specialCmds = JSON.parse(text) } catch (e) {} } }
    }

    // ---- Touchpad gestures + mouse buttons (scripts/input-conf.sh). The choices are ~/.local/state/island/gestures.conf, which
    // hyprland/gestures.lua and hyprland/mouse.lua read; a change goes to the file and Hyprland reloads (shell.qml batches it).
    // Gesture ids: g3-left ... g4-pinchout (3 / 4 fingers); mouse button ids: m274 ... m279.
    property var inputConf: ({ gestures: ({}), mouse: ({}), mice: [] })
    property string inputRaw: ""
    property int inputUsers: 0              // editors on screen right now (the mouse is only looked for while there is one)
    property bool inputBusy: false          // a change is on its way: do not read the old state back over it
    readonly property string inputScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/input-conf.sh"
    function ac(id, t, g) { return { id: id, t: t, g: g } }
    readonly property var commonActions: [
        ac("ws-next", "Next workspace", "Workspaces"), ac("ws-prev", "Previous workspace", "Workspaces"),
        ac("overview", "Workspace tree", "Workspaces"), ac("scratch", "Scratch workspace", "Workspaces"),
        ac("music", "Music", "Workspaces"), ac("comm", "Communication", "Workspaces"),
        ac("sysmon", "System monitor", "Workspaces"), ac("todo", "Calendar", "Island"),
        ac("fullscreen", "Fullscreen", "Windows"), ac("float", "Floating on / off", "Windows"), ac("pin", "Pin window", "Windows"),
        ac("close", "Close window", "Windows"), ac("focus-left", "Focus the window on the left", "Windows"), ac("focus-right", "Focus the window on the right", "Windows"),
        ac("launcher", "App launcher", "Island"), ac("settings", "Settings", "Island"), ac("cheatsheet", "Shortcuts", "Island"),
        ac("notifcenter", "Notification centre", "Island"), ac("quickterm", "Quick console", "Island"),
        ac("dnd", "Do not disturb", "Island"), ac("focus", "Focus mode", "Island"), ac("gaming", "Gaming mode", "Island"), ac("caffeine", "Keep the screen awake", "Island"),
        ac("lock", "Lock the screen", "System"), ac("sleep", "Sleep", "System"), ac("screenshot", "Screenshot of an area", "System"),
        ac("playpause", "Play / pause", "Sound and light"), ac("nexttrack", "Next track", "Sound and light"), ac("prevtrack", "Previous track", "Sound and light"),
        ac("volup", "Volume up", "Sound and light"), ac("voldown", "Volume down", "Sound and light"), ac("mute", "Mute", "Sound and light"),
        ac("brightup", "Brighter", "Sound and light"), ac("brightdown", "Dimmer", "Sound and light"),
        ac("terminal", "Terminal", "Apps"), ac("browser", "Browser", "Apps"), ac("files", "File manager", "Apps"), ac("editor", "Code editor", "Apps"),
        ac("app", "Open an app…", "Apps"), ac("cmd", "Run a command…", "Apps")
    ]
    readonly property var gestureActions: [ac("none", "Nothing: apps get the gesture", "Off")].concat(commonActions)
    readonly property var mouseActions: [ac("none", "Default: the app handles the button", "Off")].concat(commonActions,
        [ac("drag", "Move a window while held", "Mouse"), ac("resize", "Resize a window while held", "Mouse")])
    property double inputLast: 0
    // not more than once every 2 s once there is something to show (the editors are created again whenever a search brings them up)
    function inputLoad() {
        if (inputBusy || inputProc.running) return
        if (inputRaw !== "" && Date.now() - inputLast < 2000) return
        inputLast = Date.now()
        inputProc.running = true
    }
    function setInput(id, act, cmd) {
        var c = JSON.parse(JSON.stringify(inputConf))
        var tbl = id.charAt(0) === "g" ? c.gestures : c.mouse
        tbl[id] = { a: act, c: (act === "app" || act === "cmd") ? (cmd || "") : "" }
        inputConf = c
        inputBusy = true
        Quickshell.execDetached(["bash", inputScript, "set", id, act, cmd || ""])
        root.action("hypr-reload")          // only gestures / buttons that do something are registered, so Hyprland has to read the file again
        inputDone.restart()
    }
    function resetInput(what) { inputBusy = true; inputResetProc.what = what; inputResetProc.running = true }
    Timer { id: inputDone; interval: 3000; onTriggered: { root.inputBusy = false; root.inputLoad() } }
    Timer { interval: 4000; running: root.open && root.inputUsers > 0; repeat: true; onTriggered: root.inputLoad() }
    Process {
        id: inputProc
        command: ["bash", root.inputScript, "conf"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.inputBusy || text === root.inputRaw) return
                try { root.inputConf = JSON.parse(text); root.inputRaw = text } catch (e) {}
            }
        }
    }
    Process {
        id: inputResetProc
        property string what: "all"
        command: ["bash", root.inputScript, "reset", what]
        onExited: { root.action("hypr-reload"); inputDone.restart(); root.inputRaw = "" }
    }

    signal setting(string key, var value)
    signal wallpaperSet(string path)  // a thumbnail was clicked
    signal action(string id)          // wallpaper | config | cheatsheet | reload

    // show("focus") opens Settings at that group: its page, its side card, the list behind dimmed (>ask's guide and the utilities
    // box's "Blocked apps" button use it)
    property string pendingGroup: ""
    property string stagedId: ""          // the group that was jumped to, while its card is still the focus
    readonly property bool staged: stagedId !== "" && flyId === stagedId
    signal jumped()                       // the search field empties itself
    Connections { target: root; function onFlyIdChanged() { if (root.flyId !== root.stagedId) root.stagedId = "" } }
    function openCard(id) {
        if (id === "often" || id === "disabledbar") return          // shown in full on their page, not as a card
        for (var i = 0; i < pageGroupsNow.length; i++) if (pageGroupsNow[i].id === id) { flyId = id; stagedId = id; return }
    }
    function unfoldOnly(id) {
        jumped()
        query = ""
        page = pageOf(id)               // a new page closes any open card, so the card opens after this
        setAll(true)
        var c = {}
        for (var k in collapsed) if (k !== id) c[k] = collapsed[k]
        collapsed = c
        section = ""
        openCard(id)
    }
    function show(group) {
        stagedId = ""
        if (group) { if (open) unfoldOnly(group); else pendingGroup = group }
        open = true
    }
    // The Wallpaper Gallery lives inside the window below, which only exists while Settings is open, and ids inside that window are
    // not visible from here. So whether the gallery is open is kept up here, and the gallery follows it.
    property bool galleryOpen: false
    property bool galleryLoaded: false          // the gallery window exists (a moment longer than galleryOpen, so it can fade out)
    Timer { id: galleryUnload; interval: 320; onTriggered: { root.galleryLoaded = false; settingsGc.restart() } }
    function openGallery() { galleryOpen = true }      // its own window: no need to go through Settings
    // the Bar builder window works the same way (Settings > Bar style > Bar builder > "Open the bar builder")
    property bool builderOpen: false
    property bool builderLoaded: false
    Timer { id: builderUnload; interval: 320; onTriggered: { root.builderLoaded = false; settingsGc.restart() } }
    Timer { id: settingsGc; interval: 2500; onTriggered: gc() }
    onBuilderOpenChanged: { if (builderOpen) { lastBuilder = "bar"; builderUnload.stop(); builderLoaded = true } else builderUnload.restart() }
    function openBuilder() { builderOpen = true }
    // ONE builder window with five tabs (BuilderTabs.qml): >builder opens it on the tab you used last; a tab opens that builder and closes this one
    property string lastBuilder: "bar"          // bar | desktop | widget | notif | login (Lock & login)
    readonly property bool anyBuilderOpen: builderOpen || dbOpen || wbOpen || nbOpen || lbOpen
    function switchBuilder(k) {
        if (k !== "bar") builderOpen = false
        if (k !== "desktop") dbOpen = false
        if (k !== "widget") { wbOpen = false; wbPick = "" }
        if (k !== "notif") nbOpen = false
        if (k !== "login" && k !== "lock") lbOpen = false
        if (k === "bar") builderOpen = true
        else if (k === "desktop") openDesktopBuilder(k)
        else if (k === "widget") wbOpen = true
        else if (k === "notif") nbOpen = true
        else if (k === "lock") openLoginBuilder("lock")
        else if (k === "login") openLoginBuilder(lbTab)
    }
    function toggleBuilderHub() { if (anyBuilderOpen) { builderOpen = false; dbOpen = false; wbOpen = false; nbOpen = false; lbOpen = false } else switchBuilder(lastBuilder) }
    // the notification box builder window (Settings > Panels & notifications > Notification box builder)
    function openNotifBuilder() { nbOpen = true }
    // the desktop builder window (Settings > Appearance > Desktop builder): wallpaper on / off + blur, moving stars, the corner each box opens from
    function openDesktopBuilder(target) { if (target === "lock") { openLoginBuilder("lock"); return }; dbTarget = (target === "lock") ? "lock" : "desktop"; dbOpen = true }
    property string dbTarget: "desktop"        // which screen the desktop builder builds: "desktop" or "lock"
    // the widget builder window (Settings > Appearance > Widget builder): one widget at a time, its layout and look
    property bool wbOpen: false
    property bool wbLoaded: false
    property string wbPick: ""
    Timer { id: wbUnload; interval: 320; onTriggered: { root.wbLoaded = false; settingsGc.restart() } }
    onWbOpenChanged: { if (wbOpen) { lastBuilder = "widget"; wbUnload.stop(); wbLoaded = true } else wbUnload.restart() }
    property string wbTarget: "desktop"        // which screen's widgets the builder shapes: "desktop" or "lock"
    function openWidgetBuilder(uid, target) { wbPick = uid; wbTarget = (target === "lock") ? "lock" : "desktop"; wbOpen = true }
    property bool dbOpen: false
    property bool dbLoaded: false
    Timer { id: dbUnload; interval: 320; onTriggered: { root.dbLoaded = false; settingsGc.restart() } }
    onDbOpenChanged: { if (dbOpen) { lastBuilder = "desktop"; dbUnload.stop(); dbLoaded = true } else dbUnload.restart() }
    // the Login screen builder (LoginBuilderWindow.qml): its own tab (Login) in the builder tab strip
    property bool lbOpen: false
    property bool lbLoaded: false
    Timer { id: lbUnload; interval: 320; onTriggered: { root.lbLoaded = false; settingsGc.restart() } }
    onLbOpenChanged: { if (lbOpen) { lastBuilder = "login"; lbUnload.stop(); lbLoaded = true } else lbUnload.restart() }
    property string lbTab: "login"             // the Lock & login window's own tab: lock | login
    function openLoginBuilder(tab) { dbOpen = false; if (tab === "lock" || tab === "login") lbTab = tab; lbOpen = true }
    property bool nbOpen: false
    property bool nbLoaded: false
    Timer { id: nbUnload; interval: 320; onTriggered: { root.nbLoaded = false; settingsGc.restart() } }
    onNbOpenChanged: { if (nbOpen) { lastBuilder = "notif"; nbUnload.stop(); nbLoaded = true } else nbUnload.restart() }
    // the Startup & processes window (StartupWindow.qml): what starts with the desktop and what is running, with RAM and CPU
    property bool startupOpen: false
    property bool startupLoaded: false
    Timer { id: startupUnload; interval: 320; onTriggered: { root.startupLoaded = false; settingsGc.restart() } }
    onStartupOpenChanged: { if (startupOpen) { startupUnload.stop(); startupLoaded = true } else startupUnload.restart() }
    function openStartup() { startupOpen = true }
    // the Add a rice / Switch rice window (RicePicker.qml): inside Halcyon, because a file chooser or terminal would open UNDER this overlay
    property bool riceOpen: false
    property bool riceLoaded: false
    property bool riceRemoving: false
    property string riceStart: "add"          // add | use | back
    property string riceTargetId: ""
    property string riceTargetName: ""
    Timer { id: riceUnload; interval: 320; onTriggered: { root.riceLoaded = false; settingsGc.restart() } }
    onRiceOpenChanged: { if (riceOpen) { riceUnload.stop(); riceLoaded = true } else riceUnload.restart() }
    function openRice(start, id) {
        if (riceRemoving) { riceOpen = true; return }
        riceStart = start || "add"; riceTargetId = id || ""
        riceTargetName = id ? riceNameOf(id) : ""
        riceOpen = true
    }
    function riceNameOf(id) {
        var rs = (root.startup && root.startup.rices) || []
        for (var i = 0; i < rs.length; i++) if (rs[i].id === id) return rs[i].name
        return id
    }
    function hide() { galleryOpen = false; builderOpen = false; nbOpen = false; dbOpen = false; lbOpen = false; wbOpen = false; startupOpen = false; riceOpen = false; open = false }
    function toggle() { if (open) hide(); else show() }
    // the same press opens and closes: used by the launcher commands, shortcuts and bar buttons (the buttons inside Settings keep their open*)
    function toggleGallery() { galleryOpen = !galleryOpen }
    function toggleBuilder() { builderOpen = !builderOpen }
    function toggleNotifBuilder() { nbOpen = !nbOpen }
    function toggleDesktopBuilder(target) {
        if (target === "lock") { if (lbOpen && lbTab === "lock") lbOpen = false; else openLoginBuilder("lock"); return }
        if (dbOpen && dbTarget === "desktop") dbOpen = false; else openDesktopBuilder("desktop")
    }
    function toggleStartup() { startupOpen = !startupOpen }

    component SChip: Chip { maxLabel: 1000 }

    // ======================================================================== the tree
    // group { id, title, items[] }.  item types:
    //   toggle  { key, label, desc }                         a switch
    //   tool    { key, label, desc }                         a switch for something a script owns (shows its real state)
    //   seg     { key, label, desc, opts: [{v, t}] }         pick one
    //   slider  { key, label, desc, min, max, step, ... }    drag
    //   action  { id, label, btn, done, desc }               a button that does something
    //   acts    { label, desc, btns: [{id, btn, done, close}] }  several buttons in one row (Backup: whole system / home folder)
    //   chips   { label, desc, opts: [ch(key, text, when)] } several on / off switches in one row (each chip flips its key)
    //   custom  { name }                                     wallpaper picker, default apps, special workspace commands, constellations, colour swatches
    // key: "theme" = a property of this window, "opt:x" / "hy:x" = shell.qml's opt / Hyprland values
    function o(v, t) { return { v: v, t: t } }
    function ch(k, t, w) { return { k: k, t: t, when: w } }        // one chip of a "chips" row: a switch (key k) with an optional when
    // the custom leaves live in their own files (Set*.qml); this maps an item's `name` to the Component that makes one
    function leafComp(name) {
        switch (name) {
        case "wallpaper": return cWallpaper
        case "gestures": return cGestures
        case "mouseButtons": return cMouseButtons
        case "apps": return cApps
        case "specialCmds": return cSpecialCmds
        case "focusApps": return cFocusApps
        case "netLinks": return cNetLinks
        case "dayClock": return cDayClock
        case "wallClock": return cWallClock
        case "profile": return cProfile
        case "looks": return cLooks
        case "liveWalls": return cLiveWalls
        case "focusClock": return cFocusClock
        case "safetyAuto": return cSafetyAuto
        case "versionsAuto": return cVersionsAuto
        case "counterScan": return cCounterScan
        case "desktopBuilder": return cDesktopBuilder
        case "widgetBuilder": return cWidgetBuilder
        case "notifBuilder": return cNotifBuilder
        case "barBuilder": return cBarBuilder
        case "aiModel": return cAiModel
        case "aiCovers": return cAiCovers
        case "voiceKey": return cVoiceKey
        case "discover": return cDiscover
        case "growth": return cGrowth
        default: return cSwatches
        }
    }
    function remindRefresh() { remindAgain.restart() }        // for SetSafetyAuto: look at the scan state again a moment after a change
    // Backup and Safety-check reminders share one shape: how often + a custom number of days (shown only for "Custom")
    function remindRows(rw, label, desc, needs) {
        var opts = [o("off", "Off"), o("1", "Day"), o("7", "Week"), o("30", "Month"), o("90", "3 months"), o("custom", "Custom")]
        return [
            { type: "seg", adv: true, key: "rmwhen:" + rw, needs: needs, label: label, desc: desc, opts: opts },
            { type: "slider", adv: true, key: "rm:" + rw + "_DAYS", needs: needs, label: "Custom: every how many days", min: 1, max: 365, step: 1, unit: " days", glyph: 0xF0E17, when: "rmwhen:" + rw + "=custom" }
        ]
    }

    // Sections (the tabs) and groups: eight sections, 35 groups, none longer than ~10 visible rows. A group that grew past that was split
    // by topic (Bar -> Bar + Bar behaviour, Effects -> Transparency & blur + Motion & dimming, Notifications -> Notifications + Edge boxes,
    // Mouse -> Mouse & touchpad + Keyboard & launcher, Performance -> Performance & memory + Tree view). Night light lives in Colours,
    // Rice in Apps. Items marked adv: true sit behind each group's "Advanced" row
    // (a search or the header switch shows them all). The two reminder blocks of Backup / Safety come from remind() below.
    readonly property var groups: SR.build(root)

    // ---- reading and formatting values
    function get(key) {
        if (!key || typeof key !== "string") return undefined
        if (key === "theme") return themeAuto ? "auto" : theme
        if (key === "opt:tilingLayout") return (opt && opt.floatAll) ? "off" : (hyCur && hyCur.layout ? hyCur.layout : "dwindle")
        if (key.indexOf("opt:") === 0) return opt ? opt[key.substring(4)] : undefined
        if (key.indexOf("hy:") === 0) return hyCur ? hyCur[key.substring(3)] : undefined
        if (key === "st:AUDIO_MODE") return !startup || startup.AUDIO_FOCUS === false ? "off" : (startup.AUDIO_RESUME === false ? "pause" : "resume")
        if (key.indexOf("st:") === 0) return startup ? startup[key.substring(3)] : undefined
        if (key.indexOf("gr:") === 0) return greeting ? greeting[key.substring(3)] : undefined
        if (key === "ai:enabled") return !(ai && ai.enabled === false)
        if (key === "quiet:mode") return dnd ? "on" : ((opt && opt.connErrOnly === true) ? "errors" : "off")      // one row for the two saved keys dnd and opt:connErrOnly
        if (key.indexOf("nt:") === 0) return notesConf ? notesConf[key.substring(3)] : undefined
        if (key.indexOf("fx:") === 0) return fxConf ? fxConf[key.substring(3)] : undefined
        if (key.indexOf("pm:") === 0) return pmConf[key.substring(3)]
        if (key === "fc:PRESET") {
            if (focusCustom || !focusConf) return "custom"
            for (var pn in focusPresets) { var pm = focusPresets[pn], same = true; for (var pj in pm) if (focusConf[pj] !== pm[pj]) same = false; if (same) return pn }
            return "custom"
        }
        if (key.indexOf("fc:") === 0) return focusConf ? focusConf[key.substring(3)] : undefined
        if (key.indexOf("rm:") === 0) return remind ? remind[key.substring(3)] : undefined
        if (key.indexOf("rmwhen:") === 0) {          // BACKUP / SAFETY: "off", or the interval it is on with
            var rw = key.substring(7)
            return (remind && remind[rw + "_REMIND"]) ? String(remind[rw + "_EVERY"]) : "off"
        }
        if (key.indexOf("bl:") === 0) {              // the bar's own layout (opt.barLayout): shape, side, rstyle, caps, spMode; isRail = the bar is a rail now
            var bl = BL.normalize(opt ? opt.barLayout : null)
            if (key === "bl:isRail") return !!opt && (opt.barStyle === "rail" || opt.barStyle === "custom") && bl.shape === "rail"
            return bl[key.substring(3)]
        }
        if (key.indexOf("pair:") === 0) {            // the value of the bar that is showing now (both get written together)
            var pr = pairs[key.substring(5)]
            return opt ? opt[(opt.barStyle === "notch" || opt.barStyle === "custom" || opt.barStyle === "rail") ? pr[1] : pr[0]] : undefined
        }
        return root[key]
    }
    // ---- shared by both layouts: what to say under a row
    function isOff(m) { return (m.needs !== undefined && !(startup.has && startup.has[m.needs] === true)) || m.dis !== undefined }   // an optional part that is not installed, or a row whose switch is off (see disWhy)
    // A row marked soft: true that has a `when` is not hidden while that `when` fails: it moves to the "Disabled" part at the bottom of
    // its group, greyed out and locked, and hovering it says what to turn on. (Search still lists only what is active.)
    function findItem(key) {
        for (var g = 0; g < groups.length; g++)
            for (var i = 0; i < groups[g].items.length; i++)
                if (groups[g].items[i].key === key) return groups[g].items[i]
        return null
    }
    function disWhy(it) {
        if (it.why) return it.why
        var p = String(it.when || "").split("||")[0].split("&")[0].split("=")
        var dep = p.length > 1 ? findItem(p[0]) : null
        var lab = dep && dep.label ? "\u201c" + dep.label + "\u201d" : "the option above"
        if (!dep || dep.type === "toggle") return "Turn on " + lab + " to change this."
        var want = p[1].split("|")[0], ol = want
        if (dep.opts) for (var i = 0; i < dep.opts.length; i++) if (String(dep.opts[i].v) === want) ol = dep.opts[i].t
        return "Set " + lab + " to " + ol + " to change this."
    }
    function descOf(m) {
        if (m.dis !== undefined) return "Turned off"
        var off = isOff(m)
        return off ? (m.needs === "firewall"
                ? "ai-firewall is not installed, so this is switched off. Add it with ./install.sh --firewall ai (or ./install.sh --choose), then open Settings again."
                : "Not installed, so this is switched off. Add it with ./install.sh --safety-check (or ./install.sh --choose and answer yes), then open Settings again.")
            : (m.key === "nightlight" && !root.tools.nightlightOk) ? "hyprsunset is not installed (pacman -S hyprsunset / apt install hyprsunset)"
            : (m.key === "st:NM_APPLET" && root.startup.has && !root.startup.has.nm) ? "nm-applet is not installed (pacman -S network-manager-applet / apt install network-manager-gnome)"
            : (m.key === "st:BLUEMAN" && root.startup.has && !root.startup.has.blueman) ? "blueman is not installed (pacman -S blueman / apt install blueman)"
            : (m.key === "st:GPU" && root.startup.has && !root.startup.has.nvidia) ? (m.desc || "") + " (The NVIDIA driver is not loaded now, so the NVIDIA choice does nothing until it is.)"
            : ((m.key === "st:POLKIT" || m.key === "st:GPU" || m.key === "st:PORTAL") && root.startupNote !== "") ? (m.desc || "") + "  \u2192 " + root.startupNote
            : (m.key === "fx:profile" && root.fxConf.safe) ? (m.desc || "") + "  Safe mode is on, so profiles are paused: turn safe mode off first."
            : (m.label === "Safe mode" && root.fxConf.safe) ? "Safe mode is ON: blur, shadows, window animations, stars and motion are off. Back to normal puts your earlier values back."
            : (m.key === "nt:NOTES_OCR" && root.notesConf.NOTES_OCR && root.notesConf.tesseract === false) ? (m.desc || "") + "  tesseract is not installed right now, so nothing is read until it is."
            : (m.key === "nt:NOTES_VLM" && root.notesConf.NOTES_VLM && root.notesConf.vlmModel) ? (m.desc || "") + "  Picture model in use: " + root.notesConf.vlmModel + "."
            : (m.key === "nt:NOTES_OVERVIEW" && root.notesConf.NOTES_OVERVIEW && root.notesConf.ollama === false) ? (m.desc || "") + "  Ollama is not running right now, so new notes get no overview until it is."
            : (m.key === "nt:NOTES_OVERVIEW" && root.notesConf.NOTES_OVERVIEW && root.notesConf.model) ? (m.desc || "") + "  Model in use: " + root.notesConf.model + " (the same one `ai` uses; change it under Performance)."
            : (m.key === "nt:NOTES_AI" && root.notesConf.NOTES_AI && root.notesConf.ollama === false) ? (m.desc || "") + "  Ollama is not running right now, so new notes are saved as plain notes until it is."
            : (m.key === "nt:NOTES_AI" && root.notesConf.NOTES_AI && root.notesConf.model) ? (m.desc || "") + "  Model in use: " + root.notesConf.model + " (the same one `ai` uses; change it under Performance)."
            : m.key === "rmwhen:BACKUP" ? (m.desc || "") + "  Last backup made here: " + root.remind.backupAgo + "."
            : m.key === "rmwhen:SAFETY" ? (m.desc || "") + "  Last safety check: " + root.remind.safetyAgo + "."
            : (m.id === "layout" ? "Now: " + (root.hyCur.layout || "dwindle") : (m.desc || ""))
    }
    // item.when = "key=value": the item is only listed while that setting has that value (e.g. the notch options)
    // several conditions can be joined with "&": "opt:barStyle=notch&opt:notchCombo=false"
    function whenOk(w) {
        var alts = w.split("||")                       // several ways to be shown: any one is enough
        for (var a = 0; a < alts.length; a++) {
            var parts = alts[a].split("&"), ok = true
            for (var i = 0; i < parts.length && ok; i++) {
                var p = parts[i].split("=")
                if (p[1].split("|").indexOf(String(get(p[0]))) < 0) ok = false      // "key=a|b": that setting is a or b
            }
            if (ok) return true
        }
        return false
    }
    function num(m) {
        var v = get(m.key)
        return (v === undefined || v === null) ? (m.def !== undefined ? m.def : m.min) : Number(v)
    }
    function fmt(m, v) {
        var x = v * (m.scale || 1)
        var t = m.dec ? x.toFixed(m.dec) : String(Math.round(x))
        return (m.signed && x >= 0 ? "+" : "") + t + (m.unit || "")
    }
    function same(a, b) { return a === b || (typeof a === "number" && typeof b === "number" && Math.abs(a - b) < 0.0001) }
    // ---- the side card: a page lists its types; one opens beside the list (like the Game Center options)
    property string flyId: ""
    property string flyLast: ""
    Connections { target: root; function onFlyIdChanged() { if (root.flyId !== "") root.flyLast = root.flyId } }
    Connections { target: root; function onPageChanged() { root.flyId = "" } }
    Connections { target: root; function onQueryChanged() { if (root.query !== "") root.flyId = "" } }
    function groupSummary(g) {
        var out = [], it = g.items || []
        for (var i = 0; i < it.length && out.length < 4; i++) if (it[i].label && it[i].type !== "divider") out.push(it[i].label)
        return out.length > 0 ? out.join("  \u00b7  ") : "Open to change"
    }
    // every setting name in a group, for the hover popup left of the list (long ones end in "+ N more")
    function groupLabels(g) {
        var out = [], it = (g && g.items) || [], n = 0
        for (var i = 0; i < it.length; i++) if (it[i].label && it[i].type !== "divider" && !it[i].adv) { n++; if (out.length < 10) out.push(it[i].label) }
        if (n > out.length) out.push("+ " + (n - out.length) + " more")
        return out
    }
    // groups shown in full in the page (search results, Often used, the bar notice) and groups shown as a row that opens the side card
    readonly property var inlineGroups: {
        var o = []
        for (var i = 0; i < pageGroupsNow.length; i++) { var g = pageGroupsNow[i]; if (query !== "" || g.id === "often" || g.id === "disabledbar") o.push(g) }
        return o
    }
    readonly property var typeGroups: {
        var o = []
        if (query !== "") return o
        for (var i = 0; i < pageGroupsNow.length; i++) { var g = pageGroupsNow[i]; if (g.id !== "often" && g.id !== "disabledbar") o.push(g) }
        return o
    }
    readonly property var _fyc: ({ g: null, arr: [] })
    readonly property var flyArr: {
        var id = flyId !== "" ? flyId : flyLast, g = null
        for (var i = 0; i < pageGroupsNow.length; i++) if (pageGroupsNow[i].id === id) { g = pageGroupsNow[i]; break }
        if (g === _fyc.g) return _fyc.arr
        _fyc.g = g; _fyc.arr = g ? [g] : []
        return _fyc.arr
    }
    // ---- long explanations live in a popup in the middle of the screen: turning such a switch on asks first
    property var okM: null
    property bool okOpen: false
    property bool okInfo: false
    readonly property bool okOn: okM !== null && boolVal(okM)
    function needsOk(m) { return !!m && (m.type === "toggle" || m.type === "tool") && String(descOf(m) || "").length > 70 }
    function askOk(m) { okM = m; okInfo = false; okOpen = true }
    function askInfo(m) { okM = m; okInfo = true; okOpen = true }
    function okApply(on) {
        if (okM === null || boolVal(okM) === on) return
        if (okM.type === "tool") toolFlip(okM.key); else change(okM.key, on)
    }
    function flip(m) {
        if (!boolVal(m) && needsOk(m)) { askOk(m); return }
        if (m.type === "tool") toolFlip(m.key); else change(m.key, !boolVal(m))
    }
    // a row with many choices becomes a drop-down by itself (item.drop: true forces it): more than four choices, or long labels
    function useDrop(m) {
        if (!m) return false
        if (m.drop === true) return true
        if ((m.type !== "seg" && m.type !== "chips") || !m.opts) return false
        var n = 0
        for (var i = 0; i < m.opts.length; i++) n += String(m.opts[i].t).length
        return m.opts.length > 4 || n > 44
    }
    // the big tiles on top of "Often used": the switches you flip most, topped up with a few handy ones
    readonly property var homeTiles: {
        var out = [], seen = {}
        function add(it) { if (it && it.key && !seen[it.key] && out.length < 4) { seen[it.key] = true; out.push(it) } }
        for (var i = 0; i < oftenItems.length; i++) if (oftenItems[i].type === "toggle" || oftenItems[i].type === "tool") add(oftenItems[i])
        var d = [ { type: "tool", key: "nightlight", label: "Night light", ico: "look" }, { type: "tool", key: "touchpad", label: "Touchpad", ico: "mouse" },
                  { type: "toggle", key: "opt:hideHints", label: "Hide explanations", ico: "discover" }, { type: "toggle", key: "opt:boxShadow", label: "Soft shadows", ico: "desk" } ]
        for (var j = 0; j < d.length; j++) add(d[j])
        return out
    }
    // ---- drop-down rows (item.drop: true on a seg or chips row): SDrop.qml shows them instead of a row of buttons
    // the entries of the menu: a seg lists every choice (the present one is on); chips list the switches that are shown now
    function dropItems(m) {
        var out = []
        if (!m || !m.opts) return out
        for (var i = 0; i < m.opts.length; i++) {
            var q = m.opts[i]
            if (m.type === "chips") {
                if (q.when && !whenOk(q.when)) continue
                out.push({ t: q.t, on: !!get(q.k), idx: i })
            } else {
                out.push({ t: q.t, on: same(get(m.key), q.v), idx: i })
            }
        }
        return out
    }
    // the text on the closed menu: the choice, or how many of the switches are on
    function dropSummary(m) {
        var it = dropItems(m), n = 0, name = ""
        for (var i = 0; i < it.length; i++) if (it[i].on) { n++; if (name === "") name = it[i].t }
        if (m.type === "chips") return n === 0 ? "None" : (n === it.length ? "All " + n : n + " of " + it.length + " on")
        return name !== "" ? name : "Choose"
    }
    function dropPick(m, i) {
        var it = dropItems(m)
        if (i < 0 || i >= it.length) return
        var q = m.opts[it[i].idx]
        if (m.type === "chips") change(q.k, !get(q.k))
        else change(m.key, q.v)
    }
    function boolVal(m) {
        if (m.type === "tool") return !!tools[m.key]
        var v = get(m.key)
        return v === undefined ? false : !!v
    }

    // ---- search + collapsing
    property string query: ""
    property bool scrolling: false          // true while the list is moving: the starfield / pulses pause so scrolling gets the whole frame
    property string section: ""             // "" = every section; else Appearance | Bar & panels | Desktop | Input & power | Performance | System
    readonly property var sections: ["Discover", "Appearance", "Stars & splash", "Bar & panels", "Desktop", "Productivity", "AI", "Input & power", "Performance", "System", "Debug / Advanced"]
    property var collapsed: ({ apps: true, growth: true, treeview: true })

    // ---- two layouts: "tree" (the branching view, the default) and "pages" (a menu on the left, one page at a time).
    // Both read the same groups / items and write through the same change(), so nothing is lost by switching.
    readonly property bool pagesMode: true      // the Tree layout was removed; the Pages layout is the only one (the tree code below is dead and can go later)
    // every group sits on exactly ONE page (tests/settings-groups.test.js checks it); the pages follow the section tabs of the tree
    readonly property var pages: [
        { id: "Often used", sub: "The settings you change most, and everything Halcyon can do.", groups: ["often", "discover"] },
        { id: "Appearance", sub: "Theme, colours, wallpaper, transparency and motion.", groups: ["look", "looks", "profile", "colours", "wallpaper", "glass", "motion"] },
        { id: "Bar & panels", sub: "The bar, its look and what is on it, popups, the notification centre, the utilities box and the edge boxes.", groups: ["bar", "barwidgets", "barbehave", "notifquiet", "notifpopups", "notifcentre", "utilbox", "osd"] },
        { id: "Desktop", sub: "Widgets, workspaces and windows, and the builders for your own bar, desktop, widgets and notification box.", groups: ["widgets", "workspaces", "builders"] },
        { id: "Input & power", sub: "Mouse, touchpad and keyboard, the lock screen and login, power, battery and performance.", groups: ["mouse", "keyboard", "lockscreen", "loginscreen", "power", "powermgr", "battery", "performance"] },
        { id: "Apps & AI", sub: "Focus mode, the calendar, notes, screen recording, and the one switch for every AI feature.", groups: ["focus", "calendar", "notes", "recording", "aimaster"] },
        { id: "System", sub: "Startup and background apps, your apps, backups, versions, security and the firewall.", groups: ["rice", "startup", "apps", "backup", "versions", "security", "firewall", "extras", "extras2"] },
        { id: "Advanced", sub: "Stars, splash and sky effects, tree view, profiles, the doctor and log tools. Nothing here is needed day to day.", groups: ["growth", "signature", "tod", "greeting", "treeview", "profiles", "suggestions", "debug"] }
    ]
    // the chips along the top: one per page (every page id appears once; tests/settings-groups.test.js checks it)
    readonly property var navHeads: [
        { head: "Pages", ids: ["Often used", "Appearance", "Bar & panels", "Desktop", "Input & power", "Apps & AI", "System", "Advanced"] }
    ]
    function pageIcon(id) {
        return { "Often used": "discover", "Appearance": "look", "Bar & panels": "bar", "Desktop": "desk", "Input & power": "mouse",
                 "Apps & AI": "spark", "System": "chip", "Advanced": "term" }[id] || "discover"
    }
    function navHeadOf(id) { for (var h = 0; h < navHeads.length; h++) if (navHeads[h].ids.indexOf(id) >= 0) return navHeads[h].head; return "" }
    readonly property var navRows: {
        var out = []
        for (var h = 0; h < navHeads.length; h++)
            for (var i = 0; i < navHeads[h].ids.length; i++) out.push({ id: navHeads[h].ids[i], head: "" })
        return out
    }
    property string page: "Often used"
    function pageOf(gid) { if (gid === "disabledbar") return "Bar & panels"; if (String(gid).indexOf("adv:") === 0) return "Advanced"; for (var i = 0; i < pages.length; i++) if (pages[i].groups.indexOf(gid) >= 0) return pages[i].id; return "Appearance" }
    function pageInfo(id) { for (var i = 0; i < pages.length; i++) if (pages[i].id === id) return pages[i]; return pages[0] }
    // "Advanced" rows: items marked adv: true stay behind a fold in each group (a search always finds them; advAll shows them everywhere)
    property bool advAll: false
    property var advMap: ({})
    function toggleAdv(id) {
        var c = {}
        for (var k in advMap) c[k] = advMap[k]
        if (c[id]) delete c[id]; else c[id] = true
        advMap = c
    }
    function toggleGroup(id) {
        var c = {}
        for (var k in collapsed) c[k] = collapsed[k]
        if (c[id]) delete c[id]; else c[id] = true
        collapsed = c
    }
    function setAll(coll) {
        var c = {}
        if (coll) for (var i = 0; i < groups.length; i++) c[groups[i].id] = true   // every group, shown or not
        collapsed = c
    }
    function itemText(g, it) {
        var t = ((g.section || "") + " " + g.title + " " + (it.label || "") + " " + (it.desc || "") + " " + (it.name || "") + " " + (it.btn || ""))
        if (it.opts) for (var i = 0; i < it.opts.length; i++) t += " " + it.opts[i].t
        if (it.btns) for (var b = 0; b < it.btns.length; b++) t += " " + it.btns[b].btn
        return t.toLowerCase()
    }
    // cached results (plain objects that are only mutated, never re-assigned): the filter / column functions hand back the SAME
    // array when nothing changed, because a Repeater tears down and rebuilds every delegate whenever its model is replaced
    // bar off: the rows that only mean something with a bar are not hidden but gathered, greyed out, in one "Disabled" box at the bottom of the Bar page
    readonly property var barOnlyGroups: ["barwidgets", "barbehave"]
    readonly property var keepOffGroups: ["aimaster"]      // groups whose rows all grey out with the AI switch: they stay, greyed, instead of vanishing
    readonly property string barOffWhy: "Needs a bar. Pick a bar style (not Off) in Bar > Style to use this."
    readonly property var _fc: ({ sig: "", out: [] })
    readonly property var _cc: ({ sig: "", out: [] })
    readonly property var groupsNow: {
        var q = query.toLowerCase().trim()
        var out = [], advOut = [], sig = "", offBar = [], barOff = (q === "" && get("opt:barStyle") === "off")
        for (var g = 0; g < groups.length; g++) {
            var grp = groups[g], items = [], idx = "", advN = 0, dis = [], didx = "", advList = [], advIdx = ""
            if (barOff && barOnlyGroups.indexOf(grp.id) >= 0) {
                for (var bi = 0; bi < grp.items.length; bi++) {
                    var bit = grp.items[bi]
                    if (bit.type === "custom" || bit.type === "divider") continue
                    var bc = {}
                    for (var bk in bit) bc[bk] = bit[bk]
                    delete bc.when; bc.dis = barOffWhy
                    offBar.push(bc)
                }
                continue
            }
            if (grp.id === "often") {                      // not in a search (the rows show in their own groups there)
                if (q !== "" || oftenItems.length === 0 || (!pagesMode && section !== "" && grp.section !== section)) continue
                out.push({ id: grp.id, title: grp.title, section: grp.section, items: oftenItems, advN: 0, advShow: false })
                for (var oi = 0; oi < oftenItems.length; oi++) sig += (oftenItems[oi].key || oftenItems[oi].id) + ","
                sig += ";"
                continue
            }
            var advShow = advAll || !!advMap[grp.id]
            if (q === "" && !pagesMode && section !== "" && grp.section !== section) continue
            for (var i = 0; i < grp.items.length; i++) {
                var it = grp.items[i]
                if (it.when && !whenOk(it.when)) {
                    if (barOff && it.type !== "custom" && /barStyle|bl:/.test(it.when)) {
                        var oc = {}
                        for (var ok2 in it) oc[ok2] = it[ok2]
                        delete oc.when; oc.dis = barOffWhy
                        offBar.push(oc)
                    } else if (it.soft === true && q === "" && it.adv !== true) {      // kept, but greyed out under "Disabled"
                        var dc = {}
                        for (var dk in it) dc[dk] = it[dk]
                        delete dc.when
                        dc.dis = disWhy(it)
                        dis.push(dc); didx += i + ","
                    }
                    continue
                }
                if (q !== "" && itemText(grp, it).indexOf(q) < 0) continue
                if (q === "" && it.adv === true) { advList.push(it); advIdx += i + ","; continue }      // advanced rows live on the Debug / Advanced page (a search still finds them here)
                items.push(it); idx += i + ","
            }
            if ((items.length > 0 || keepOffGroups.indexOf(grp.id) >= 0) && dis.length > 0) {
                if (items.length > 0) items.push({ type: "divider", label: "Disabled" })
                for (var dd = 0; dd < dis.length; dd++) items.push(dis[dd])
                idx += "D" + didx
            }
            if (advList.length > 0) { advOut.push({ id: "adv:" + grp.id, title: grp.title, section: "Debug / Advanced", items: advList, advN: 0, advShow: true }); sig += "adv:" + grp.id + ":" + advIdx + ";" }
            if (items.length > 0) { out.push({ id: grp.id, title: grp.title, section: grp.section, items: items, advN: advN, advShow: advShow }); sig += grp.id + ":" + idx + advN + (advShow ? "A" : "a") + ";" }
        }
        for (var ao = 0; ao < advOut.length; ao++) out.push(advOut[ao])
        if (offBar.length > 0) {
            out.push({ id: "disabledbar", title: "Disabled: these need a bar", section: "Bar & panels", items: offBar, advN: 0, advShow: true })
            sig += "OFFBAR" + offBar.length + ";"
        }
        if (sig === _fc.sig) return _fc.out
        _fc.sig = sig; _fc.out = out
        return out
    }
    readonly property var _pc: ({ out: [] })
    readonly property var pageGroupsNow: {
        var src = groupsNow, ids = null, out = []
        if (query === "") ids = page === "Bar & panels" ? pageInfo(page).groups.concat(["disabledbar"]) : pageInfo(page).groups
        for (var g = 0; g < src.length; g++) if (ids === null || ids.indexOf(src[g].id) >= 0 || (page === "Advanced" && src[g].id.indexOf("adv:") === 0)) out.push(src[g])
        var prev = _pc.out, same = prev.length === out.length
        for (var i = 0; same && i < out.length; i++) if (prev[i] !== out[i]) same = false
        if (same) return prev
        _pc.out = out
        return out
    }
    readonly property int shownCount: { var n = 0; for (var g = 0; g < groupsNow.length; g++) n += groupsNow[g].items.length; return n }
    readonly property int colCount: (typeof card !== "undefined" && card) ? (card.width >= 1080 ? 2 : 1) : 2
    function weight(grp) {
        var w = 2
        if (query === "" && collapsed[grp.id]) return w
        for (var i = 0; i < grp.items.length; i++) {
            var t = grp.items[i]
            w += t.type === "custom" ? (t.name === "wallpaper" ? 9 : t.name === "apps" ? 8 : t.name === "focusApps" ? 7 : t.name === "netLinks" ? 8 : t.name === "aiModel" ? 7 : t.name === "safetyAuto" ? 5 : t.name === "versionsAuto" ? 6 : t.name === "counterScan" ? 6 : t.name === "dayClock" ? 13 : t.name === "wallClock" ? 5 : t.name === "looks" ? 12 : t.name === "profile" ? 6 : t.name === "liveWalls" ? 7 : t.name === "focusClock" ? 6 : t.name === "specialCmds" ? 9 : t.name === "barBuilder" ? 7 : t.name === "notifBuilder" ? 7 : t.name === "desktopBuilder" ? 7 : t.name === "widgetBuilder" ? 8 : t.name === "gestures" ? 10 : t.name === "mouseButtons" ? 7 : t.name === "discover" ? 30 : 4)
               : (t.type === "seg" || t.type === "slider" || t.type === "chips" || t.type === "acts") ? 2.2 : 1.2
            if (t.desc) w += 0.7
        }
        if (grp.advN > 0) w += 1
        return w
    }
    // the groups keep their order: top to bottom in the first column, then the next one (the split is by height, so the columns stay about even)
    readonly property var columns: {
        var n = colCount || 2, cols = [], ws = [], total = 0
        for (var i = 0; i < n; i++) cols.push([])
        for (var g = 0; g < groupsNow.length; g++) { var w = weight(groupsNow[g]); ws.push(w); total += w }
        var per = total / n, acc = 0, c = 0
        for (var k = 0; k < groupsNow.length; k++) {
            if (c < n - 1 && acc > 0 && acc + ws[k] / 2 > per * (c + 1)) c++
            cols[c].push(groupsNow[k])
            acc += ws[k]
        }
        var sig = ""
        for (var a = 0; a < cols.length; a++) { for (var b = 0; b < cols[a].length; b++) sig += cols[a][b].id + ","; sig += "|" }
        sig = n + "#" + sig
        if (sig === _cc.sig && groupsNow === _cc.src) return _cc.out
        _cc.sig = sig; _cc.src = groupsNow; _cc.out = cols
        return cols
    }

    // columns that actually hold a group: a search with few hits fills only the first one, and the empty one gets no trunk line / dot
    readonly property int usedCols: {
        var n = 0
        for (var i = 0; i < columns.length; i++) if (columns[i].length > 0) n = i + 1
        return Math.max(1, n)
    }

    onOpenChanged: if (open) {
        if (!appsProc.running) appsProc.running = true
        if (!specialProc.running) specialProc.running = true
        if (!startupProc.running) startupProc.running = true
        if (!greetProc.running) greetProc.running = true
        if (!notesProc.running) notesProc.running = true
        if (!remindProc.running) remindProc.running = true
        if (!tlProc.running) tlProc.running = true
        startupNote = ""
        query = ""
        focusLoad()
        aiLoad(false)
        if (pendingGroup !== "") { unfoldOnly(pendingGroup); pendingGroup = "" }
    }

    // ======================================================================== custom leaves
    Component { id: cSwatches; SetSwatches { root: settingsScope } }

    Component { id: cWallpaper; SetWallpaper { root: settingsScope } }

    Component { id: cApps; SetApps { root: settingsScope } }

    // Special workspace commands: your own command per special workspace, started whenever it opens with no window in it
    Component { id: cSpecialCmds; SetSpecialCmds { root: settingsScope } }

    // Touchpad gestures: pick 3 or 4 fingers, then what each swipe / pinch does (ActionPick.qml). Saved by scripts/input-conf.sh.
    Component { id: cGestures; SetGestures { root: settingsScope } }

    // Mouse buttons: shown for the mice that are connected right now (looked for every few seconds while this is on screen)
    Component { id: cMouseButtons; SetMouseButtons { root: settingsScope } }

    // Wallpaper timeline (top of Settings > Wallpaper): when the picture last changed. wallpaper.sh saves the time when it really
    // changes (wallpaper-changed); an install from before that has no file yet, and then the date of the wallpaper state file is used.
    Component { id: cWallClock; SetWallClock { root: settingsScope } }
    // the name and picture of the Overview's laptop node (it was the Overview's own "Edit profile" card)
    Component { id: cProfile; SetProfile { root: settingsScope } }
    Component { id: cLooks; SetLooks { root: settingsScope } }
    Component { id: cLiveWalls; SetLiveWall { root: settingsScope } }

    // Focus streak timeline (top of Settings > Focus mode): days in a row you reached the goal, against your best streak. The goal is
    // the Focus widget's "Minutes that count as a focus day" (25 when there is no Focus widget), the same rule the widget uses.
    Component { id: cFocusClock; SetFocusClock { root: settingsScope } }

    // Backup and safety-check clocks: two timelines (last time, today, due day) in place of the old pair of rings
    Component { id: cDayClock; SetDayClock { root: settingsScope } }

    // Safety check, automatic run: root, so every change (on, how often, off) asks for the sudo password. The password goes to
    // `sudo -k -S` once (-k = a password you typed a minute ago in a terminal does not count) and is never stored or logged.
    Component { id: cSafetyAuto; SetSafetyAuto { root: settingsScope } }
    Component { id: cVersionsAuto; SetVersionsAuto { root: settingsScope } }
    Component { id: cCounterScan; SetCounterScan { root: settingsScope } }

    Component { id: cAiModel; SetAiModel { root: settingsScope } }
    Component { id: cAiCovers; SetAiCovers { root: settingsScope } }
    Component { id: cVoiceKey; SetVoiceKey { root: settingsScope } }
    Component { id: cDiscover; SetDiscover { root: settingsScope } }

    Component { id: cFocusApps; SetFocusApps { root: settingsScope } }
    Component { id: cNetLinks; SetNetLinks { root: settingsScope } }

    Component { id: cNotifBuilder; SetNotifBuilder { root: settingsScope } }

    Component { id: cDesktopBuilder; SetDesktopBuilder { root: settingsScope } }

    Component { id: cWidgetBuilder; SetWidgetBuilder { root: settingsScope } }

    Component { id: cBarBuilder; SetBarBuilder { root: settingsScope } }

    Component { id: cGrowth; SetGrowth { root: settingsScope } }

    // ======================================================================== the window
    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "island-settings"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: (root.open && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Item {
            id: fade
            anchors.fill: parent
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            // where the pointer last was: the theme circle starts there
            HoverHandler { id: at }
            ThemeWipe {
                id: wipe
                z: 200
                pal: root.pal
                source: fade
                ox: at.hovered ? at.point.position.x : width / 2
                oy: at.hovered ? at.point.position.y : height / 2
                Component.onCompleted: root.wiper = wipe
                Component.onDestruction: if (root.wiper === wipe) root.wiper = null
            }
            // the picture picker of Settings > Profile, over everything in this window
            Loader {
                z: 100
                anchors.fill: parent
                active: root.imgPickOpen
                sourceComponent: ImagePicker {
                    pal: root.pal
                    Component.onCompleted: openAt(root.imgPickStart)
                    onPicked: path => { if (root.imgPickCb) root.imgPickCb(path); root.imgPickOpen = false }
                    onCancelled: root.imgPickOpen = false
                }
            }
            // the bar was turned off with the screen border on: keep the border or turn it off too
            Rectangle {
                z: 110
                anchors.fill: parent
                visible: root.borderAsk
                color: Qt.alpha(Greys.black, 0.5)
                MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.borderAsk = false }
                Rectangle {
                    anchors.centerIn: parent
                    width: 380; height: askCol.implicitHeight + 40
                    radius: 14
                    color: Qt.rgba(root.pal.surface.r, root.pal.surface.g, root.pal.surface.b, 1)
                    border.width: 1; border.color: root.pal.line
                    MouseArea { anchors.fill: parent }
                    Column {
                        id: askCol
                        anchors.fill: parent; anchors.margins: 20
                        spacing: 12
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            width: parent.width
                            text: "Turn the screen border off too?"
                            color: root.pal.text; wrapMode: Text.WordWrap
                            font.family: root.pal.uiFont; font.pixelSize: 15; font.weight: Font.Medium
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            width: parent.width
                            text: "The bar is off, but the frame around the screen is still on. It was drawn in the bar's colour and the boxes slide out from under it."
                            color: root.pal.muted; wrapMode: Text.WordWrap
                            font.family: root.pal.uiFont; font.pixelSize: 12
                        }
                        Row {
                            spacing: 8
                            Rectangle {
                                width: 170; height: 34; radius: 10
                                color: Qt.alpha(root.pal.accent, 0.22); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.7)
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "Turn the border off"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 12 }
                                transform: PressShrink { pal: root.pal; area: frameMa }
                                PressTint { pal: root.pal; area: frameMa }
                                MouseArea { hoverEnabled: true; id: frameMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.setting("opt:frame", false); root.borderAsk = false } }
                            }
                            Rectangle {
                                width: 150; height: 34; radius: 10
                                color: "transparent"; border.width: 1; border.color: root.pal.line
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "Keep the border"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 12 }
                                transform: PressShrink { pal: root.pal; area: dismissMa }
                                PressTint { pal: root.pal; area: dismissMa }
                                MouseArea { hoverEnabled: true; id: dismissMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.borderAsk = false }
                            }
                        }
                    }
                }
            }
            // long explanations: a popup in the middle of the screen. Turning such a switch on asks here; ticking the box turns it on, Revert turns it off again
            Rectangle {
                id: okDlg
                z: 120
                anchors.fill: parent
                visible: opacity > 0.01
                opacity: root.okOpen ? 1 : 0
                color: Qt.alpha(Greys.black, 0.7)
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; onClicked: root.okOpen = false }
                Rectangle {
                    anchors.centerIn: parent
                    width: 460; height: okCol.implicitHeight + 48
                    radius: 24
                    color: Qt.rgba(root.pal.surface.r, root.pal.surface.g, root.pal.surface.b, 1)
                    border.width: 1; border.color: root.pal.line
                    scale: root.okOpen ? 1 : 0.94
                    Behavior on scale { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    MouseArea { anchors.fill: parent }
                    Column {
                        id: okCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                        spacing: 16
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            width: parent.width; wrapMode: Text.WordWrap
                            text: root.okM ? (root.okM.label || "") : ""
                            color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 18; font.weight: Font.Medium
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3
                            text: root.okM ? root.descOf(root.okM) : ""
                            color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                        }
                        Rectangle {
                            visible: !root.okInfo
                            width: parent.width; height: visible ? 52 : 0; radius: 16
                            color: root.okOn ? Qt.alpha(root.pal.accent, 0.16) : (okTickMa.containsMouse ? root.pal.fillHover : root.pal.fill)
                            border.width: root.okOn ? 1 : 0; border.color: Qt.alpha(root.pal.accent, 0.4)
                            Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                            Rectangle {
                                id: okBoxTick
                                x: 18; anchors.verticalCenter: parent.verticalCenter
                                width: 24; height: 24; radius: 8
                                color: root.okOn ? root.pal.accent : "transparent"
                                border.width: 1.5; border.color: root.okOn ? root.pal.accent : root.pal.muted
                                Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "\u2713"; color: root.pal.bg; font.pixelSize: 15; font.weight: Font.Bold; opacity: root.okOn ? 1 : 0; Behavior on opacity { NumberAnimation { duration: root.pal.dFast } } }
                            }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                anchors { left: okBoxTick.right; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideRight
                                text: root.okOn ? "Approved, it is on" : "I understand, turn it on"
                                color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                            }
                            PressTint { pal: root.pal; area: okTickMa; hover: false }
                            MouseArea { id: okTickMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.okApply(!root.okOn) }
                        }
                        Row {
                            spacing: 8
                            layoutDirection: Qt.RightToLeft
                            width: parent.width
                            Chip { pal: root.pal; label: "Done"; primary: true; onClicked: root.okOpen = false }
                            Chip { pal: root.pal; label: "Revert"; visible: !root.okInfo && root.okOn; onClicked: { root.okApply(false); root.okOpen = false } }
                        }
                    }
                }
            }
            focus: root.open
            Keys.onPressed: e => { if (e.key === Qt.Key_Escape) { if (root.okOpen) root.okOpen = false; else if (root.borderAsk) root.borderAsk = false; else if (root.flyId !== "") root.flyId = ""; else root.hide(); e.accepted = true } }
            // the search box must be focused from in here: `search` is not visible from the root scope (this window is built by a LazyLoader)
            Timer { running: root.open; interval: 80; onTriggered: if (!root.galleryOpen) search.forceActiveFocus() }

            Rectangle { anchors.fill: parent; color: Qt.alpha(root.pal.bg, root.pal.calm ? 0.55 : 0.40) }
            MouseArea { anchors.fill: parent; onClicked: root.hide() }

            Glass {
                id: card
                pal: root.pal
                anchors.centerIn: parent
                width: Math.min(parent.width - 100, 1320)
                height: parent.height - 80
                radius: root.pal.rXl
                opacityBody: root.pal.solid ? 1 : (root.opt.settingsGlass !== undefined ? root.opt.settingsGlass : 0.72)
                border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
                scale: root.open ? 1 : 0.96
                Behavior on scale { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                MouseArea { anchors.fill: parent }   // swallow clicks

                Backdrop {
                    visible: root.open && (root.opt.dialogStarStyle !== "moving") && root.opt.dialogStarStyle !== "none" && root.opt.stars !== false && root.opt.starsSettings !== false
                    anchors.fill: parent
                    anchors.margins: 12
                    pal: root.pal
                    mode: root.sysmode
                    avatarStars: root.starData
                    profileStars: root.profileStars
                    dots: 14
                    artStrength: 0.6
                    artFit: 0.85
                    paused: root.scrolling
                }

                BarStars {
                    z: 1
                    anchors.fill: parent
                    anchors.margins: 14
                    pal: root.pal
                    count: 12
                    loopMs: 140000
                    sizeScale: 1.4
                    active: root.open
                    visible: root.open && (root.opt.dialogStarStyle === "moving" || root.opt.dialogStarStyle === "both" || (root.opt.dialogStarStyle === undefined && root.opt.starsBar !== false))
                }

                // ---------------- header: title, search, collapse, close
                RowLayout {
                    id: head
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 36 }
                    spacing: 16
                    // a spacer as wide as the close button on the right, so the search box sits in the true centre
                    Item { Layout.preferredWidth: 32; Layout.preferredHeight: 1 }
                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 600
                        Layout.preferredWidth: 600
                        Layout.minimumWidth: 220
                        implicitHeight: 44
                        radius: 14
                        color: "transparent"
                        SearchExpand {
                            id: searchFx
                            pal: root.pal
                            input: search
                            color: root.pal.field
                            border.width: search.activeFocus ? 1 : 0
                            border.color: search.activeFocus ? root.pal.lineFocus : root.pal.line
                        }
                        ShotIcon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: search.activeFocus ? root.pal.accent : root.pal.muted }   // no hint text: just the magnifier
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: root.query !== ""; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: root.shownCount + " settings"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap }
                        TextInput { font.hintingPreference: Font.PreferNoHinting;
                            id: search
                            opacity: searchFx.t
                            anchors.fill: parent; anchors.leftMargin: 42; anchors.rightMargin: root.query !== "" ? 110 : 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.pal.text
                            selectionColor: Qt.alpha(root.pal.accent, 0.4)
                            font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                            clip: true
                            Component.onCompleted: forceActiveFocus()
                            onTextChanged: { root.scrolling = true; settleT.restart(); qDebounce.restart() }
                            Timer { id: qDebounce; interval: 130; onTriggered: root.query = search.text }
                            Connections { target: root; function onJumped() { qDebounce.stop(); search.text = "" } }
                            Keys.onEscapePressed: { if (root.okOpen) root.okOpen = false; else if (text !== "") text = ""; else if (root.flyId !== "") root.flyId = ""; else root.hide() }
                        }
                    }
                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                    RoundBtn { pal: root.pal; glyph: "✕"; size: 32; onClicked: root.hide() }
                }

                // ---------------- section tabs: All / Appearance / Stars & splash / Bar & panels / Desktop / Productivity / Input & power / Performance / System
                Flow {
                    id: sectionRow
                    visible: !root.pagesMode
                    anchors { left: parent.left; right: parent.right; top: head.bottom; leftMargin: 36; rightMargin: 36; topMargin: 14 }
                    spacing: 8
                    opacity: root.query === "" ? 1 : 0.45
                    SChip { pal: root.pal; label: "All"; on: root.query === "" && root.section === ""; onClicked: { root.section = ""; scroll.contentY = 0 } }
                    Repeater {
                        model: root.sections
                        delegate: SChip {
                            required property var modelData
                            pal: root.pal
                            label: modelData
                            on: root.query === "" && root.section === modelData
                            onClicked: { root.section = modelData; scroll.contentY = 0 }
                        }
                    }
                }

                    // one group of rows (its title and its card). Used inline (search, Often used) and inside the side card
                    Component {
                        id: groupDelegate
                        Column {
                                    id: pg
                                    readonly property bool inFly: pg.parent !== null && pg.parent.objectName === "flyCol"
                                    required property var modelData
                                    width: parent ? parent.width : 0
                                    bottomPadding: pg.inFly ? 8 : 24
                                    spacing: 8
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        leftPadding: 4
                                        visible: !pg.inFly
                                        text: (root.pal.calm ? pg.modelData.title : pg.modelData.title.toUpperCase()) + (root.query !== "" ? "   \u00b7   " + root.pageOf(pg.modelData.id) : "")
                                        color: root.pal.zen ? root.pal.muted : root.pal.calm ? root.pal.textSoft : root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.zen ? 12 : root.pal.calm ? 13 : 12; font.weight: root.pal.calm ? Font.Medium : Font.Medium; font.letterSpacing: root.pal.calm ? 0.2 : (1.6)
                                    }
                                    Rectangle {
                                        width: pg.width
                                        height: rowsCol.height
                                        color: pg.inFly ? "transparent" : root.pal.zen ? root.pal.group : root.pal.calm ? root.pal.fill : Qt.alpha(root.pal.surface, 0.55)
                                        radius: root.pal.calm ? root.pal.rLg : 16
                                        border.width: (root.pal.calm || pg.inFly) ? 0 : 1; border.color: root.pal.lineSoft
                                        clip: true
                                        Column {
                                            id: rowsCol
                                            width: parent.width
                                            Repeater {
                                                model: pg.modelData.items
                                                delegate: Item {
                                                    id: pr
                                                    required property var modelData
                                                    required property int index
                                                    readonly property var m: pr.modelData
                                                    readonly property bool off: root.isOff(pr.m)
                                                    opacity: pr.m.adv === true && root.query === "" ? appear : 1
                                                    property real appear: pr.m.adv === true && root.query === "" ? 0 : 1
                                                    Component.onCompleted: appear = 1
                                                    Behavior on appear { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.OutCubic } }
                                                    readonly property bool child: pr.m.when !== undefined && root.query === ""      // depends on the row above: a short branch
                                                    width: rowsCol.width
                                                    height: body.implicitHeight + (root.pal.zen ? 36 : root.pal.calm ? 34 : 28)

                                                    Rectangle { visible: pr.index > 0; x: 18; width: parent.width - 36; height: 1; color: root.pal.lineSoft }
                                                    Rectangle {      // the hover: a soft rounded wash that fades in and out (it was a square box that snapped on and off, and light on the light theme)
                                                        anchors { fill: parent; leftMargin: 8; rightMargin: 8; topMargin: 2; bottomMargin: 2 }
                                                        radius: 14
                                                        color: root.pal.fill
                                                        opacity: prMa.containsMouse ? 1 : 0
                                                        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                                    }
                                                    MouseArea { id: prMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                                                    // a disabled row: greyed out (see isOff), nothing in it can be clicked, hovering says what to turn on
                                                    MouseArea { id: disMa; z: 20; anchors.fill: parent; visible: pr.m.dis !== undefined; enabled: pr.m.dis !== undefined; hoverEnabled: true; cursorShape: Qt.ForbiddenCursor }
                                                    // a dependent row hangs off the one above it
                                                                                                        
                                                    SettingRow {
                                                        id: body
                                                        m: pr.modelData; st: root
                                                        x: pr.child ? 52 : 20; y: 14; width: pr.width - x - 20; spacing: 12
                                                        disHover: disMa.containsMouse
                                                    }
                                                }
                                            }
                                            // the fold for this card's less used settings
                                            Item {
                                                visible: pg.modelData.advN > 0 && root.query === "" && !root.advAll
                                                width: rowsCol.width
                                                height: visible ? 46 : 0
                                                Rectangle { x: 18; y: 0; width: parent.width - 36; height: 1; color: root.pal.lineSoft }
                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                    x: 20; anchors.verticalCenter: parent.verticalCenter
                                                    text: (pg.modelData.advShow ? "Show less  \u25b4" : "Show " + pg.modelData.advN + " more  \u25be")
                                                    color: advPMa.containsMouse ? root.pal.text : root.pal.muted
                                                    font.family: root.pal.uiFont; font.pixelSize: 13
                                                }
                                                PressTint { pal: root.pal; area: advPMa; hover: false }
                                                MouseArea { id: advPMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleAdv(pg.modelData.id) }
                                            }
                                        }
                                    }
                                }
                    }

                // ---------------- the pages layout: a trunk of pages on the left, flat cards on the right
                Item {
                    id: pagesView
                    visible: root.pagesMode
                    // the list in the middle; when a type is open the list and its card are centred as a pair (the card slides out of the list's right edge)
                    readonly property real mainW: root.query === "" ? Math.min(600, width) : Math.min(760, width)
                    readonly property real cardW: Math.min(500, Math.max(360, width * 0.42))
                    readonly property bool beside: width >= 600 + cardW + 44
                    readonly property bool flyOpen: root.flyId !== "" && root.query === ""
                    // the hover popup left of the list: what is inside the row under the pointer. Only when there is room; otherwise the rows keep their second line
                    readonly property real leftRoom: mx - 20
                    readonly property bool tipRoom: leftRoom >= 200
                    property var hovG: null
                    property var tipG: null
                    property real hovY: 0
                    onHovGChanged: if (hovG) tipG = hovG
                    // rows are rebuilt when the page changes, and the pointer may never "leave" them: forget the hover then
                    Connections { target: root; function onPageChanged() { pagesView.hovG = null } }
                    Connections { target: root; function onQueryChanged() { pagesView.hovG = null } }
                    Connections { target: root; function onFlyIdChanged() { pagesView.hovG = null } }
                    onVisibleChanged: if (!visible) hovG = null
                    property real prog: flyOpen ? 1 : 0
                    Behavior on prog { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    readonly property real pairW: mainW + (beside ? (cardW + 20) * prog : 0)
                    readonly property real mx: Math.round((width - pairW) / 2)
                    anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 36; topMargin: 24 }

                    // the chips: one per page, a soft pill slides under the open one
                    Item {
                        id: pagesNav
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: 40
                        opacity: root.query === "" ? 1 : 0.45
                        Behavior on opacity { NumberAnimation { duration: root.pal.dFast } }
                        Flickable {
                            id: navFlick
                            width: Math.min(parent.width, navRow.width)
                            x: Math.max(0, (parent.width - width) / 2)
                            height: parent.height
                            contentWidth: navRow.width
                            clip: true
                            interactive: contentWidth > width
                            RubberBand { pal: root.pal }
                            Rectangle {
                                id: navPill
                                y: 3; height: 34; radius: 17
                                x: navRow.hx; width: navRow.hw
                                color: Qt.alpha(root.pal.accent, 0.18)
                                border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.38)
                                opacity: root.query === "" ? 1 : 0
                                Behavior on x { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                Behavior on width { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                Behavior on opacity { NumberAnimation { duration: root.pal.dFast } }
                            }
                            Row {
                                id: navRow
                                spacing: 4
                                property real hx: 0
                                property real hw: 0
                                Repeater {
                                    model: root.navRows
                                    delegate: Item {
                                        id: navItem
                                        required property var modelData
                                        readonly property bool cur: root.query === "" && root.page === navItem.modelData.id
                                        width: navLbl.implicitWidth + 32
                                        height: 40
                                        function park() { if (navItem.cur) { navRow.hx = navItem.x; navRow.hw = navItem.width; navFlick.contentX = Math.max(0, Math.min(navFlick.contentWidth - navFlick.width, navItem.x - (navFlick.width - navItem.width) / 2)) } }
                                        onCurChanged: park()
                                        onWidthChanged: park()
                                        onXChanged: park()
                                        Component.onCompleted: park()
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            id: navLbl
                                            anchors.centerIn: parent
                                            text: navItem.modelData.id
                                            color: navItem.cur ? root.pal.accent : (navMa.containsMouse ? root.pal.text : root.pal.textDim)
                                            font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody + 1
                                            font.weight: navItem.cur ? Font.Medium : Font.Normal
                                            Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                        }
                                        PressTint { pal: root.pal; area: navMa; hover: false }
                                        MouseArea { id: navMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { pageReveal.ox = navMa.mapToItem(pageReveal, navMa.width / 2, 0).x; if (search.text !== "") search.text = ""; root.query = ""; root.page = navItem.modelData.id; pscroll.contentY = 0 } }
                                    }
                                }
                            }
                        }
                    }

                    // what is inside the row under the pointer: a small popup left of the list, follows the pointer from row to row, gone once a card is open
                    Rectangle {
                        id: tip
                        z: 6
                        readonly property bool shown: pagesView.hovG !== null && pagesView.tipRoom && !pagesView.flyOpen
                        width: Math.min(300, pagesView.leftRoom)
                        height: tipCol.implicitHeight + 32
                        x: pagesView.mx - width - 14 + (shown ? 0 : 10)
                        y: Math.max(pageReveal.y, Math.min(pagesView.height - height, pagesView.hovY - height / 2))
                        radius: root.pal.rMd
                        color: Qt.rgba(root.pal.surface.r, root.pal.surface.g, root.pal.surface.b, 1)
                        border.width: 1; border.color: root.pal.lineSoft
                        opacity: shown ? 1 : 0
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.OutCubic } }
                        Behavior on x { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.OutCubic } }
                        Behavior on y { enabled: tip.shown; NumberAnimation { duration: root.pal.dFast; easing.type: Easing.OutCubic } }
                        Behavior on height { enabled: tip.shown; NumberAnimation { duration: root.pal.dFast; easing.type: Easing.OutCubic } }
                        Column {
                            id: tipCol
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                            spacing: 4
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                width: parent.width; elide: Text.ElideRight
                                text: pagesView.tipG ? pagesView.tipG.title : ""
                                color: root.pal.accent; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                            }
                            Repeater {
                                model: pagesView.tipG ? root.groupLabels(pagesView.tipG) : []
                                delegate: Text {
                                    required property string modelData
                                    font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                                    width: tipCol.width; elide: Text.ElideRight
                                    text: modelData
                                    color: modelData.indexOf("+ ") === 0 ? root.pal.muted : root.pal.text
                                    font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody - 1
                                }
                            }
                        }
                    }
                    // the dim over the list: when there is no room for the card beside it, and after a jump straight to a group. A click
                    // on it closes the card (no room) or only lifts the dim (beside)
                    Rectangle {
                        z: 4
                        anchors.fill: pageReveal
                        radius: root.pal.rMd
                        property real stage: root.staged ? 1 : 0
                        Behavior on stage { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.InOutSine } }
                        color: Qt.alpha(Greys.black, 0.38 * pagesView.prog * (pagesView.beside ? stage : 1))
                        visible: color.a > 0.005
                        MouseArea { anchors.fill: parent; onClicked: { if (pagesView.beside) root.stagedId = ""; else root.flyId = "" } }
                    }
                    // the card: one type's settings, pops out of the list's right edge
                    Rectangle {
                        id: fly
                        Connections { target: root; function onStagedIdChanged() { if (root.stagedId !== "") flyGrow.take(null) } }
                        z: 5
                        x: pagesView.beside ? pagesView.mx + pagesView.mainW + 20 : pagesView.width - width
                        y: pageReveal.y
                        width: pagesView.cardW
                        // as tall as its content needs (title + settings + padding), never taller than the list beside it
                        height: Math.min(pscroll.height, 64 + flyCol.height + 16 + 10)
                        Behavior on height { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.OutCubic } }
                        radius: root.pal.rLg
                        color: root.pal.box(Qt.alpha(root.pal.surface, 0.97))
                        border.width: 1; border.color: root.pal.lineSoft
                        visible: pagesView.prog > 0.01
                        opacity: pagesView.prog
                        // grows out of the clicked row; with no row (a jump) it slides in
                        transform: [
                            ExpandFrom { id: flyGrow; target: fly; t: root.pal.motion > 0.05 ? pagesView.prog : 1 },
                            Translate { x: flyGrow.from.width > 0 ? 0 : (1 - pagesView.prog) * (pagesView.beside ? -44 : 64) }
                        ]
                        MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            id: flyTitle
                            anchors { left: parent.left; leftMargin: 26; right: flyClose.left; rightMargin: 12; top: parent.top; topMargin: 20 }
                            elide: Text.ElideRight
                            text: root.flyArr.length > 0 ? root.flyArr[0].title : ""
                            color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 19; font.weight: Font.Medium
                        }
                        RoundBtn { id: flyClose; pal: root.pal; glyph: "\u2715"; size: 30; anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 16 } onClicked: root.flyId = "" }
                        Flickable {
                            id: flyScroll
                            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 64; bottom: parent.bottom; bottomMargin: 10 }
                            contentWidth: width
                            contentHeight: flyCol.height + 16
                            clip: true
                            RubberBand { pal: root.pal }
                            Column {
                                id: flyCol
                                objectName: "flyCol"
                                x: 10
                                width: flyScroll.width - 20
                                ParallelAnimation {
                                    id: flyIn
                                    NumberAnimation { target: flyCol; property: "opacity"; from: 0; to: 1; duration: root.pal.dMed; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: flyCol; property: "y"; from: 10; to: 0; duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve }
                                }
                                Connections { target: root; function onFlyIdChanged() { if (root.flyId !== "") { flyScroll.contentY = 0; flyIn.restart() } } }
                                Repeater { model: root.flyArr; delegate: groupDelegate }
                            }
                        }
                    }
                    // the page is cut with curved edges, top and bottom, not a straight line (RoundMask.qml)
                    MaskReveal {
                        id: pageReveal
                        pal: root.pal
                        anchors { left: parent.left; right: parent.right; top: pagesNav.bottom; topMargin: 14; bottom: parent.bottom }
                        oy: 0
                        RoundMask { id: pscrollMask; anchors.fill: pscroll; topRadius: root.pal.rMd; bottomRadius: root.pal.rMd }
                        Flickable {
                            id: pscroll
                            anchors.fill: parent
                            contentWidth: width
                            contentHeight: pcol.height + 24
                            clip: true
                            layer.enabled: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: pscrollMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                            RubberBand { pal: root.pal }
                            pixelAligned: true
                            flickDeceleration: 2800
                            maximumFlickVelocity: 3200
                            readonly property real maxY: Math.max(0, contentHeight - height)
                            onContentYChanged: { root.scrolling = true; settleT.restart() }
                            onMovementStarted: pwheelAnim.stop()
                            NumberAnimation { id: pwheelAnim; target: pscroll; property: "contentY"; duration: 230; easing.type: Easing.OutCubic }
                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: event => {
                                    var pd = event.pixelDelta.y
                                    if (pd !== 0) { pwheelAnim.stop(); pscroll.contentY = Math.max(0, Math.min(pscroll.maxY, pscroll.contentY - pd)) }
                                    else {
                                        var base = pwheelAnim.running ? pwheelAnim.to : pscroll.contentY
                                        var to = Math.max(0, Math.min(pscroll.maxY, base - event.angleDelta.y / 120 * 90))
                                        pwheelAnim.stop(); pwheelAnim.to = to; pwheelAnim.start()
                                    }
                                    event.accepted = true
                                }
                            }

                            Column {
                                id: pcol
                                width: pagesView.mainW
                                x: pagesView.mx
                                spacing: 0
                                // a new page is uncovered from the chip that was clicked
                                Connections { target: root; function onPageChanged() { pageReveal.play() } }
                                // the big tiles: the switches you flip most, one tap each
                                Grid {
                                    id: tiles
                                    visible: root.page === "Often used" && root.query === ""
                                    width: parent.width
                                    height: visible ? implicitHeight : 0
                                    columns: 4
                                    spacing: 8
                                    bottomPadding: visible ? 24 : 0
                                    Repeater {
                                        model: tiles.visible ? root.homeTiles : []
                                        delegate: Rectangle {
                                            id: tile
                                            required property var modelData
                                            readonly property bool isOn: root.boolVal(tile.modelData)
                                            readonly property bool busy: tile.modelData.type === "tool" && root.toolPending === tile.modelData.key
                                            width: Math.floor((tiles.width - 3 * tiles.spacing) / 4)
                                            height: 92
                                            radius: 18
                                            color: tile.isOn ? root.pal.accent : (tma.containsMouse ? root.pal.fillHover : root.pal.fill)
                                            scale: tma.pressed ? 0.97 : (tma.containsMouse ? 1.02 : 1)
                                            opacity: tile.busy ? 0.7 : 1
                                            Behavior on color { ColorAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                            Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                            Behavior on opacity { NumberAnimation { duration: root.pal.dFast } }
                                            ShotIcon { x: 16; y: 16; size: 20; name: tile.modelData.ico || "spark"; color: tile.isOn ? root.pal.bg : root.pal.muted; Behavior on color { ColorAnimation { duration: root.pal.dMed } } }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                x: 16; anchors { bottom: parent.bottom; bottomMargin: 14 }
                                                width: parent.width - 32
                                                text: tile.modelData.label || ""
                                                elide: Text.ElideRight
                                                color: tile.isOn ? root.pal.bg : root.pal.text
                                                font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                                                Behavior on color { ColorAnimation { duration: root.pal.dMed } }
                                            }
                                            MouseArea {
                                                id: tma
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: root.flip(tile.modelData)
                                            }
                                        }
                                    }
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: root.query !== ""      // the open page is already lit in the menu: no title over it
                                    height: visible ? implicitHeight : 0
                                    text: root.query === "" ? root.page : "Search results"
                                    bottomPadding: root.pal.zen && root.pal.hideHints && root.query === "" ? 22 : 0
                                    color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 24; font.weight: Font.Medium
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    width: parent.width
                                    topPadding: 6; bottomPadding: 24
                                    visible: root.query !== ""      // no description line under a page
                                    text: root.query === "" ? root.pageInfo(root.page).sub + "  Rarely used options are on the Debug / Advanced page." : root.shownCount + " settings match, from every page."
                                    color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; wrapMode: Text.WordWrap
                                }

                                Repeater {
                                    model: root.inlineGroups
                                    delegate: groupDelegate
                                }

                                // the types of this page: a row each; a click opens its settings in the card beside the list
                                Column {
                                    id: typeList
                                    width: parent.width
                                    spacing: 8
                                    Repeater {
                                        model: root.typeGroups
                                        delegate: Rectangle {
                                            id: tr
                                            required property var modelData
                                            readonly property bool sel: root.flyId === tr.modelData.id
                                            width: typeList.width
                                            height: pagesView.tipRoom ? 56 : 66
                                            radius: 18
                                            color: tr.sel ? Qt.alpha(root.pal.accent, 0.16) : (trMa.containsMouse ? root.pal.fillHover : root.pal.fill)
                                            border.width: tr.sel ? 1 : 0
                                            border.color: Qt.alpha(root.pal.accent, 0.4)
                                            scale: trMa.pressed ? 0.985 : 1
                                            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                            Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                            Column {
                                                anchors { left: parent.left; leftMargin: 22; right: chev.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                                spacing: 3
                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                    width: parent.width; elide: Text.ElideRight
                                                    text: tr.modelData.title
                                                    color: tr.sel ? root.pal.accent : root.pal.text
                                                    font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody + 2; font.weight: Font.Medium
                                                    Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                                }
                                                // no room for the popup on the left: keep the short list under the title
                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                    visible: !pagesView.tipRoom
                                                    width: parent.width; elide: Text.ElideRight
                                                    text: root.groupSummary(tr.modelData)
                                                    color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody - 1
                                                }
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                id: chev
                                                anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                                                text: "\u203a"
                                                color: tr.sel ? root.pal.accent : root.pal.muted
                                                font.family: root.pal.uiFont; font.pixelSize: 22
                                                transform: Translate { x: tr.sel || trMa.containsMouse ? 3 : 0; Behavior on x { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.OutCubic } } }
                                            }
                                            MouseArea {
                                                id: trMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: { if (!tr.sel) flyGrow.take(tr); root.flyId = tr.sel ? "" : tr.modelData.id }
                                                onContainsMouseChanged: {
                                                    if (containsMouse) { pagesView.hovY = tr.mapToItem(pagesView, 0, tr.height / 2).y; pagesView.hovG = tr.modelData }
                                                    else if (pagesView.hovG === tr.modelData) pagesView.hovG = null
                                                }
                                            }
                                        }
                                    }
                                }

                            }
                        }
                    }
                }

                // ---------------- the tree
                Flickable {
                    id: scroll
                    visible: !root.pagesMode
                    anchors { left: parent.left; right: parent.right; top: sectionRow.bottom; bottom: parent.bottom; margins: 36; topMargin: 20 }
                    contentWidth: width
                    contentHeight: tree.height + 12
                    clip: true
                    RubberBand { pal: root.pal }
                    pixelAligned: true                 // whole-pixel positions: text does not shimmer while it moves
                    flickDeceleration: 2800
                    maximumFlickVelocity: 3200
                    readonly property real maxY: Math.max(0, contentHeight - height)

                    // "scrolling" = contentY moved in the last ~200 ms: the sky and the pulses stand still meanwhile
                    onContentYChanged: { root.scrolling = true; settleT.restart() }
                    onMovementStarted: wheelAnim.stop()
                    Timer { id: settleT; interval: 200; onTriggered: root.scrolling = false }

                    // mouse wheel: glide to the target instead of jumping a notch at a time
                    NumberAnimation { id: wheelAnim; target: scroll; property: "contentY"; duration: 230; easing.type: Easing.OutCubic }
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            var pd = event.pixelDelta.y
                            if (pd !== 0) {                    // touchpad: already smooth, follow the fingers 1:1
                                wheelAnim.stop()
                                scroll.contentY = Math.max(0, Math.min(scroll.maxY, scroll.contentY - pd))
                            } else {                           // wheel notch (120 units): ~90 px, chained notches add up
                                var base = wheelAnim.running ? wheelAnim.to : scroll.contentY
                                var to = Math.max(0, Math.min(scroll.maxY, base - event.angleDelta.y / 120 * 90))
                                wheelAnim.stop()
                                wheelAnim.to = to
                                wheelAnim.start()
                            }
                            event.accepted = true
                        }
                    }

                    Item {
                        id: tree
                        width: scroll.width
                        readonly property real gap: 64
                        readonly property real colW: (width - (root.colCount - 1) * gap) / root.colCount
                        readonly property real barY: 72
                        readonly property real colsY: 98
                        property real colsH: 0
                        height: colsY + colsH + 24

                        function measure() {
                            var h = 0
                            for (var i = 0; i < colRep.count; i++) {
                                var c = colRep.itemAt(i)
                                if (c) h = Math.max(h, c.height)
                            }
                            colsH = h
                        }

                        // pulses that run down the branches
                        property real tt: 0
                        NumberAnimation on tt { from: 0; to: 1; duration: 3600; loops: Animation.Infinite; running: root.open && !root.pagesMode && root.pal.motion > 0.3 && !root.scrolling }

                        // ---- root node
                        Rectangle {
                            id: rootNode
                            width: rootRow.implicitWidth + 36
                            height: 42
                            radius: 21
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: Qt.alpha(root.pal.accent, 0.16)
                            border.width: 1
                            border.color: Qt.alpha(root.pal.accent, 0.55)
                            Row {
                                id: rootRow
                                anchors.centerIn: parent
                                spacing: 8
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(0xF0493); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "Halcyon"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tTitle; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: root.groupsNow.length + " branches  ·  everything applies at once"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                        Rectangle { visible: root.groupsNow.length > 0; x: tree.width / 2; y: rootNode.height; width: 1; height: tree.barY - rootNode.height; color: Qt.alpha(root.pal.accent, 0.45) }
                        Rectangle {
                            visible: root.groupsNow.length > 0
                            readonly property real firstX: 10
                            readonly property real lastX: (root.usedCols - 1) * (tree.colW + tree.gap) + 10
                            x: Math.min(firstX, tree.width / 2)
                            y: tree.barY
                            width: Math.max(1, Math.max(lastX, tree.width / 2) - x)
                            height: 1
                            color: Qt.alpha(root.pal.accent, 0.45)
                        }
                        Repeater {
                            model: root.groupsNow.length > 0 ? root.usedCols : 0
                            delegate: Item {
                                required property int index
                                readonly property real cx: index * (tree.colW + tree.gap) + 10
                                Rectangle { x: parent.cx; y: tree.barY; width: 1; height: tree.colsY - tree.barY; color: Qt.alpha(root.pal.accent, 0.45) }
                                Rectangle { x: parent.cx - 3; y: tree.barY - 3; width: 7; height: 7; radius: 3.5; color: root.pal.accent; opacity: 0.8 }
                                Rectangle {
                                    visible: root.pal.motion > 0.3
                                    x: parent.cx - 2
                                    y: tree.barY + (tree.colsY - tree.barY) * ((tree.tt + index * 0.23) % 1)
                                    width: 5; height: 5; radius: 2.5
                                    color: root.pal.accent
                                    opacity: Math.sin(((tree.tt + index * 0.23) % 1) * Math.PI) * 0.9
                                }
                            }
                        }

                        // ---- the columns of branches
                        Repeater {
                            id: colRep
                            model: root.pagesMode ? [] : root.columns        // the hidden view builds nothing (it was every row of every page, twice)
                            delegate: Column {
                                id: col
                                required property var modelData
                                required property int index
                                x: index * (tree.colW + tree.gap)
                                y: tree.colsY
                                width: tree.colW
                                spacing: 0
                                onHeightChanged: tree.measure()
                                Component.onCompleted: tree.measure()

                                Repeater {
                                    model: col.modelData
                                    delegate: Item {
                                        id: grp
                                        required property var modelData
                                        required property int index
                                        readonly property bool lastGroup: grp.index === col.modelData.length - 1
                                        readonly property bool shut: root.query === "" && !!root.collapsed[grp.modelData.id]
                                        width: col.width
                                        height: grpHead.height + leavesBox.height + 36

                                        // the column's trunk
                                        Rectangle {
                                            x: 10; y: 0; width: 1
                                            height: grp.lastGroup ? grpHead.height / 2 : grp.height
                                            color: Qt.alpha(root.pal.accent, 0.45)
                                        }

                                        // group node + title (click to fold)
                                        Item {
                                            id: grpHead
                                            width: parent.width
                                            height: 48
                                            Rectangle {
                                                x: 3; anchors.verticalCenter: parent.verticalCenter
                                                width: 15; height: 15; radius: 7.5
                                                color: Qt.alpha(root.pal.accent, 0.25)
                                                border.width: 1.5
                                                border.color: root.pal.accent
                                                Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: root.pal.accent }
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                id: groupTitle
                                                x: 28; anchors.verticalCenter: parent.verticalCenter
                                                text: (root.pal.calm ? grp.modelData.title : grp.modelData.title.toUpperCase())
                                                color: root.pal.accent
                                                font.family: root.pal.uiFont
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                font.letterSpacing: root.pal.calm ? 0.2 : (1.6)
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                x: 28 + groupTitle.implicitWidth + 12; anchors.verticalCenter: parent.verticalCenter
                                                visible: root.section === "" || root.query !== ""
                                                text: (grp.modelData.section || "").toLowerCase()
                                                color: root.pal.muted
                                                font.family: root.pal.uiFont
                                                font.pixelSize: 12
                                                opacity: 0.75
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                anchors.right: parent.right; anchors.rightMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: grp.modelData.items.length + "  " + (grp.shut ? "▸" : "▾")
                                                color: root.pal.muted
                                                font.family: root.pal.uiFont
                                                font.pixelSize: 12
                                            }
                                            PressTint { pal: root.pal; area: pressMa }
                                            MouseArea { id: pressMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleGroup(grp.modelData.id) }
                                        }

                                        // leaves
                                        Item {
                                            id: leavesBox
                                            y: grpHead.height
                                            width: parent.width
                                            height: grp.shut ? 0 : leaves.height
                                            clip: height !== leaves.height      // only while folding; a clip node per group splits batching
                                            opacity: grp.shut ? 0 : 1
                                            Behavior on height { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                            Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

                                            Column {
                                                id: leaves
                                                width: parent.width
                                                spacing: 0

                                                Repeater {
                                                    model: grp.modelData.items
                                                    delegate: Item {
                                                        id: leaf
                                                        required property var modelData
                                                        required property int index
                                                        readonly property var m: leaf.modelData
                                                        readonly property bool lastLeaf: leaf.index === grp.modelData.items.length - 1
                                                        readonly property bool off: (m.needs !== undefined && !(root.startup.has && root.startup.has[m.needs] === true)) || m.dis !== undefined   // an optional part that was not installed, or a switch that is off (Disabled): greyed out
                                                        width: leaves.width
                                                        height: Math.max(56, content.implicitHeight + 32)

                                                        // sub-trunk + elbow
                                                        Rectangle { x: 34; y: 0; width: 1; height: leaf.lastLeaf ? 28 : leaf.height; color: Qt.alpha(root.pal.accent, 0.28) }
                                                        Rectangle { x: 34; y: 28; width: 16; height: 1; color: Qt.alpha(root.pal.accent, 0.28) }
                                                        Rectangle { x: 50; y: 28 - 3; width: 6; height: 6; radius: 3; color: Qt.alpha(root.pal.accent, 0.6) }

                                                        Rectangle {
                                                            anchors { fill: content; margins: -10; rightMargin: -8 }
                                                            radius: 12
                                                            color: leafMa.containsMouse ? root.pal.wash1 : "transparent"
                                                            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                                        }
                                                        MouseArea { id: leafMa; anchors.fill: content; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                                                        // a disabled row: nothing in it can be clicked, hovering says what to turn on
                                                        MouseArea { id: leafDisMa; z: 20; anchors.fill: content; visible: leaf.m.dis !== undefined; enabled: leaf.m.dis !== undefined; hoverEnabled: true; cursorShape: Qt.ForbiddenCursor }

                                                        SettingRow {
                                                            id: content
                                                            m: leaf.modelData; st: root
                                                            x: 70; y: 16; width: leaf.width - 70 - 10; spacing: 12
                                                            labelSize: root.pal.tBody; descSize: 11; descLine: 1.3; labelReserve: 140
                                                            controlAlign: Qt.AlignTop
                                                            infoInline: true; autoDrop: false; shortSegInline: false; confirmFlip: false
                                                            customActive: !grp.shut
                                                            disHover: leafDisMa.containsMouse
                                                        }
                                                    }
                                                }

                                                // fold for the less used settings of this group
                                                Item {
                                                    visible: grp.modelData.advN > 0 && root.query === "" && !root.advAll
                                                    width: leaves.width
                                                    height: visible ? 44 : 0
                                                    Rectangle { x: 34; y: 0; width: 1; height: 22; color: Qt.alpha(root.pal.accent, 0.28) }
                                                    Rectangle { x: 34; y: 22; width: 16; height: 1; color: Qt.alpha(root.pal.accent, 0.28) }
                                                    Rectangle {
                                                        x: 62; anchors.verticalCenter: parent.verticalCenter
                                                        width: advRow.implicitWidth + 24; height: 28; radius: 14
                                                        color: advMa.containsMouse ? Qt.alpha(root.pal.surfaceHi, 0.8) : Qt.alpha(root.pal.surface, 0.5)
                                                        border.width: 1; border.color: grp.modelData.advShow ? Qt.alpha(root.pal.accent, 0.4) : root.pal.lineSoft
                                                        Row {
                                                            id: advRow
                                                            anchors.centerIn: parent
                                                            spacing: 8
                                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: grp.modelData.advShow ? "▾" : "▸"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: grp.modelData.advShow ? "Hide advanced" : "Advanced  ·  " + grp.modelData.advN; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                                                        }
                                                        transform: PressShrink { pal: root.pal; area: advMa }
                                                        MouseArea { id: advMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleAdv(grp.modelData.id) }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
    // ======================================================================== the Wallpaper Gallery window
    // Opens on its own (`>wallpaper gallery`, the Settings chip, IPC): a full-screen overlay with the gallery on it.
    LazyLoader {
        active: root.galleryLoaded
        PanelWindow {
            id: gwin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-gallery"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.galleryOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // opens one frame after the window exists, so the fade-in plays
            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: gwin.shown = true }

            WallpaperGallery {
                id: wallpaperGallery
                anchors.fill: parent
                sysmode: root.sysmode
                starData: root.starData
                profileStars: root.profileStars
                movingStars: root.opt.starsBar !== false
                open: root.galleryOpen && gwin.shown
                onClosed: root.galleryOpen = false
                pal: root.pal
                pendingWallpaper: root.pendingWallpaper
                wp: root.wp
                colors: root.wpColors
                onPicked: path => root.pickWallpaper(path)
                onAction: act => root.wpAct(act)
            }
        }
    }

    // ======================================================================== the Bar builder window
    // A full-screen overlay with the builder on it (drag widgets into the left / middle / right of the bar).
    LazyLoader {
        active: root.builderLoaded
        PanelWindow {
            id: bwin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-barbuilder"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.builderOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // opens one frame after the window exists, so the fade-in plays
            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: bwin.shown = true }

            BarBuilderWindow {
                anchors.fill: parent
                open: root.builderOpen && bwin.shown
                pal: root.pal
                layout: root.get("opt:barLayout")
                wallpaperPath: root.wallpaperPath
                barPadding: root.barPadding
                spacious: root.get("opt:notchSpacing") === "spacious"
                wifiLook: root.get("opt:notchWifiStyle") || "bars"
                btMode: root.get("opt:notchBtMode") || "connected"
                showBatPct: root.get("opt:notchBatPct") === true
                sysmode: root.sysmode
                starData: root.starData
                profileStars: root.profileStars
                movingStars: root.opt.starsBar !== false
                breathe: root.opt.barBreathe !== false
                onClosed: root.builderOpen = false
                onTabPicked: k => root.switchBuilder(k)
                onEdited: l => root.setting("opt:barLayout", l)
                slots: root.get("opt:barSlots")
                onSlotsEdited: s => root.setting("opt:barSlots", s)
                frameOn: root.get("opt:frame") === true
                frameW: root.get("opt:frameW") !== undefined ? Number(root.get("opt:frameW")) : 12
                frameR: root.get("opt:frameR") !== undefined ? Number(root.get("opt:frameR")) : 22
                onFrameEdited: (k, v) => root.setting(k, v)
            }
        }
    }

    // ======================================================================== the Notification box builder window
    LazyLoader {
        active: root.nbLoaded
        PanelWindow {
            id: nbwin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-notifbuilder"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.nbOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // opens one frame after the window exists, so the fade-in plays
            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: nbwin.shown = true }

            NotifBuilderWindow {
                anchors.fill: parent
                open: root.nbOpen && nbwin.shown
                pal: root.pal
                layout: root.get("opt:notifLayout")
                look: root.get("opt:notifStyle") || "grouped"
                wallpaperPath: root.wallpaperPath
                sysmode: root.sysmode
                starData: root.starData
                profileStars: root.profileStars
                stars: root.opt.stars !== false && root.opt.starsNotifs !== false
                movingStars: root.opt.starsBar !== false
                onClosed: root.nbOpen = false
                onTabPicked: k => root.switchBuilder(k)
                onEdited: l => root.setting("opt:notifLayout", l)
                spot: DS.normalize(root.opt.boxSpots).notif
                onLookChosen: v => root.setting("opt:notifStyle", v)
            }
        }
    }

    // ======================================================================== the Login screen builder window
    LazyLoader {
        active: root.lbLoaded
        PanelWindow {
            id: lbwin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-loginbuilder"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.lbOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // opens one frame after the window exists, so the fade-in plays
            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: lbwin.shown = true }

            LoginBuilderWindow {
                anchors.fill: parent
                open: root.lbOpen && lbwin.shown
                pal: root.pal
                opt: root.opt
                sysmode: root.sysmode
                starData: root.starData
                profileStars: root.profileStars
                clock24: root.clock24
                wallpaperPath: root.wallpaperPath
                env: root.env
                wantTab: root.lbTab
                onTabChosen: t => root.lbTab = t
                onOpenWidget: uid => { root.lbOpen = false; root.openWidgetBuilder(uid, "lock") }
                onOpenWidgets: { root.lbOpen = false; root.openWidgetBuilder("", "lock") }
                onClosed: root.lbOpen = false
                onTabPicked: k => root.switchBuilder(k)
                onChanged: (k, v) => root.setting("opt:" + k, v)
                onSyncRequested: Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-greeter.sh", "sync"])
            }
        }
    }

    // ======================================================================== the Desktop builder window
    LazyLoader {
        active: root.dbLoaded
        PanelWindow {
            id: dbwin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-desktopbuilder"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.dbOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // opens one frame after the window exists, so the fade-in plays
            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: dbwin.shown = true }

            DesktopBuilderWindow {
                anchors.fill: parent
                open: root.dbOpen && dbwin.shown
                pal: root.pal
                opt: root.opt
                wallpaperPath: root.wallpaperPath
                globalClick: root.clickMode
                target: root.dbTarget
                env: root.env
                onOpenWidget: uid => { root.dbOpen = false; root.openWidgetBuilder(uid, "lock") }
                onClosed: root.dbOpen = false
                onTabPicked: k => root.switchBuilder(k)
                onOpenWidgets: t => { root.dbOpen = false; root.openWidgetBuilder("", t) }
                onEditDesktop: t => { root.dbOpen = false; root.editOnDesktop(t) }
                onChanged: (k, v) => root.setting("opt:" + k, v)
            }
        }
    }

    // ======================================================================== the Widget builder window
    LazyLoader {
        active: root.wbLoaded
        PanelWindow {
            id: wbwin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-widgetbuilder"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.wbOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: wbwin.shown = true }

            WidgetBuilderWindow {
                id: wbw
                anchors.fill: parent
                open: root.wbOpen && wbwin.shown
                pal: root.pal
                env: root.env
                opt: root.opt
                wallpaper: root.wallpaperPath
                pick: root.wbPick
                target: root.wbTarget
                onTargetPicked: t => root.wbTarget = t
                onClosed: { root.wbOpen = false; root.wbPick = "" }
                onTabPicked: k => root.switchBuilder(k)
                onEditOnDesktop: t => { root.wbOpen = false; root.editOnDesktop(t) }
                onChanged: (k, v) => root.setting("opt:" + k, v)
            }
        }
    }

    // ======================================================================== the Startup & processes window
    // A full-screen overlay with one card on it. It reads scripts/startup-view.py every 5 s while it is open, and nothing otherwise.
    LazyLoader {
        active: root.startupLoaded
        PanelWindow {
            id: swin
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-startup"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.startupOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // opens one frame after the window exists, so the fade-in plays
            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: swin.shown = true }

            StartupWindow {
                anchors.fill: parent
                pal: root.pal
                movingStars: root.opt.starsBar !== false
                limRam: root.opt.limRam !== undefined ? Number(root.opt.limRam) : 600
                limCpu: root.opt.limCpu !== undefined ? Number(root.opt.limCpu) : 10
                adaptive: root.opt.limMode === "auto"
                open: root.startupOpen && swin.shown
                onClosed: root.startupOpen = false
                onPresetPicked: m => root.change("opt:resMode", m)
                // like the Game Center: this window closes first (it holds the keyboard), then the console opens with the command
                onConsoleRequested: cmd => { root.startupOpen = false; if (root.env && typeof root.env.consolePrefill === "function") root.env.consolePrefill(cmd) }
            }
        }
    }

    // ======================================================================== Add a rice / Switch rice (RicePicker.qml)
    LazyLoader {
        active: root.riceLoaded || root.riceRemoving
        PanelWindow {
            id: rwin
            visible: root.riceLoaded
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-rice"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: (root.riceOpen && !root.consoleOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool shown: false
            Timer { running: true; interval: 30; onTriggered: rwin.shown = true }

            RicePicker {
                anchors.fill: parent
                pal: root.pal
                start: root.riceStart
                targetId: root.riceTargetId
                targetName: root.riceTargetName
                open: root.riceOpen && rwin.shown
                onRemovingChanged: root.riceRemoving = removing
                onClosed: root.riceOpen = false
                onAdded: name => { if (!startupProc.running) startupProc.running = true }      // the new rice shows up in Switch rice
            }
        }
    }
}
