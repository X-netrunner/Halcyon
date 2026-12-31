import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Version Center.   >versions in the launcher (also >update, the IPC call `versions`, Settings > System > Version Center).
// Halcyon has the big card on the left (what is installed, what is newest on GitHub, how far behind, the pin, and a bar showing the distance);
// LUNA, Halcyon Music, Halcyon Files, ai-antivirus and ai-firewall are the smaller cards on the right. Every card has a commit list loaded on demand (30 at a time),
// and Update / Install this version / Roll back / Pin. Those actions sit behind the Halcyon star in the card's top right corner (the same
// star button the other centres have): it turns, and a pill with the actions slides open under it. A component you did not choose at install is
// greyed with an Install button and is never updated behind your back.
// Everything goes through scripts/halcyon-versions.py (JSON on stdout), which runs update.sh / scripts/update-extras.sh / install.sh, so this
// window and the command line do the same thing. Admin passwords go to the helper on stdin once and are never stored. One operation at a
// time. Nothing runs while the window is closed; the commit lists are read only when a card is opened.
Scope {
    id: root
    property var pal
    property bool open: false
    readonly property bool asWindow: open && pal.deskWin
    signal focusRequested(string what)

    readonly property string helper: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-versions.py"

    // ---------------------------------------------------------------- state
    property var comps: []                  // from `status`
    property real checked: 0                // unix time of the last look at GitHub
    property bool offline: false
    property bool autoOn: false             // the daily background check (a systemd user timer)
    property bool loaded: false
    property string note: ""
    property bool noteBad: false
    property var lists: ({})                // id -> { open, commits, more, loading, offline, tags }
    property var dlg: null                  // the confirm dialog: { kind, id, ref, plan, targets, label }
    property var dlgReq: null
    property string dlgPw: ""               // typed in the dialog; handed to the helper's stdin once, then cleared
    property var extBusy: null              // another operation (the command line, another window) holds the lock
    property bool firstCheck: false
    property string opFor: ""               // the card the log pane belongs to ("all" = Update all)
    property var opLines: []
    property string opStep: ""
    property var opResult: null
    property string opPw: ""
    readonly property bool busy: opProc.running
    readonly property bool locked: opProc.running || extBusy !== null
    readonly property bool working: busy || statusProc.running || planProc.running

    function parse(t) { try { return JSON.parse(t) } catch (e) { return null } }
    function flash(m, bad) { note = m; noteBad = !!bad; noteT.restart() }
    function cap(s) { s = String(s || ""); return s.charAt(0).toUpperCase() + s.slice(1) }
    function fmtDate(iso) {
        if (!iso) return ""
        var d = new Date(iso)
        return isNaN(d.getTime()) ? "" : Qt.formatDate(d, "d MMM yyyy")
    }
    function ago(ts) {
        if (!ts) return "never"
        var s = Math.max(0, Math.round(Date.now() / 1000 - ts))
        if (s < 90) return "just now"
        if (s < 5400) return Math.round(s / 60) + " min ago"
        if (s < 129600) return Math.round(s / 3600) + " h ago"
        return Math.round(s / 86400) + " days ago"
    }
    function byId(id) { for (var i = 0; i < comps.length; i++) if (comps[i].id === id) return comps[i]; return null }
    function verText(v) {
        if (!v) return "unknown"
        var t = v.short || ""
        var d = fmtDate(v.date)
        if (d !== "") t += "  ·  " + d
        if (v.tags && v.tags.length > 0) t += "  ·  " + v.tags[0]
        return t
    }
    function stateText(c) {
        if (c.state === "not-chosen") return "not installed"
        if (c.state === "missing") return "not found here"
        if (c.state === "pacman") return "managed by pacman"
        if (c.state === "local") return "built from a local folder"
        if (c.state === "unrecorded") return "version not recorded yet"
        if (c.state === "behind") return c.behind + (c.behind === 1 ? " commit to catch up" : " commits to catch up")
        if (c.state === "ahead") return "ahead of main"
        if (c.state === "dev") return c.edits_vs_latest ? "dev build: " + c.edits_vs_latest + (c.edits_vs_latest === 1 ? " file differs from main" : " files differ from main") : "dev build"
        if (c.state === "up-to-date") return c.matches_main ? "same as main" : "up to date"
        if (c.state === "unreg") return "not registered yet"
        return "not checked yet"
    }
    function stateColor(c) {
        if (c.state === "up-to-date") return pal.good
        if (c.state === "behind") return pal.accent
        if (c.state === "dev") return pal.accent
        if (c.state === "unreg") return pal.warn
        return pal.muted
    }
    function isBusyFor(id) { return busy && (opFor === id || opFor === "all") }
    function resFor(id) {
        if (!opResult) return null
        if (opResult.results) { for (var i = 0; i < opResult.results.length; i++) if (opResult.results[i].component === id) return opResult.results[i]; return null }
        return (opResult.component === id || (!opResult.component && opFor === id)) ? opResult : null
    }
    readonly property bool planBusy: planProc.running
    readonly property string installingRef: planBusy && dlgReq && dlgReq.kind === "install" ? dlgReq.ref : busy && opProc.command[2] === "install-version" ? opProc.command[4] : ""
    readonly property string activeUpdate: planBusy && dlgReq && dlgReq.kind === "update" ? dlgReq.id : busy && opProc.command[2] === "update" ? opFor : ""
    function cancelOp() { opProc.running = false }
    function lastLines(n) { return opLines.slice(Math.max(0, opLines.length - n)).join("\n") }
    function iconFor(id) { return pal.iconFor(id) }
    function tagOf(c) { return c && c.installed && c.installed.tags && c.installed.tags.length > 0 ? c.installed.tags[0] : "" }
    // how old the installed commit is next to the newest one ("5 days old"); empty when either date is not known
    function ageText(c) {
        if (!c || !c.installed || !c.latest || !c.installed.unix || !c.latest.unix) return ""
        var d = Math.round((c.latest.unix - c.installed.unix) / 86400)
        if (d < 1) return "less than a day old"
        return d + (d === 1 ? " day old" : " days old")
    }
    function behindValue(c) {
        if (c.state === "behind") return c.behind + (c.behind === 1 ? " commit" : " commits")
        if (c.state === "up-to-date") return "0 commits"
        if (c.state === "ahead") return "ahead of main"
        if (c.state === "dev") return "dev build"
        return "unknown"
    }
    function behindSub(c) {
        if (c.state === "behind") return ageText(c)
        if (c.state === "up-to-date") return "all caught up"
        return stateText(c)
    }
    // where the knob sits on the bar: at the end when nothing is behind, and a little further back for every commit (a feel for the
    // distance, not a measure: 20 or more commits behind is as far back as it goes)
    function lagPos(c) {
        if (!c || c.state !== "behind" || !c.behind) return 1
        return 1 - Math.min(c.behind, 20) / 20 * 0.9
    }
    // the smaller cards, top to bottom; what Update all walks through (Halcyon first, then these in install.sh's order, password ones last)
    readonly property var companionIds: ["luna", "halcyon-music", "halcyon-fm", "ai-antivirus", "ai-firewall"]
    readonly property var updateOrder: ["halcyon", "luna", "halcyon-music", "halcyon-fm", "ai-firewall", "ai-antivirus"]
    // the carousel: one card in the middle, its neighbours smaller on each side; the options only on a click on the middle one
    readonly property var cardIds: ["halcyon"].concat(companionIds)
    property int cur: 0
    property bool optsOpen: false
    readonly property string curId: cardIds[cur]
    function idAt(d) { var n = cardIds.length; return cardIds[((cur + d) % n + n) % n] }
    property int dir: 1                     // which way the carousel last moved (+1 next, -1 previous): the new card slides in from that side
    // where the wheel is, unwrapped (it keeps counting up or down); it eases toward the card in the middle so the side cards roll round
    property real wheelPos: 0
    // where the wheel is heading (unwrapped). Kept apart from wheelPos because reading wheelPos mid-turn gives the in-flight value, so
    // `wheelPos += 1` on a quick second press lost steps and left the wheel on a different card than `cur`.
    property real wheelGoal: 0
    // true when a step lands while the wheel is still turning (a held key, a quick run of presses). The slow ease-in curve restarts from
    // ~zero speed on every retarget, which is what made a held arrow key crawl on the same card; chained steps use a short ease-out instead.
    property bool wheelChained: false
    Behavior on wheelPos { NumberAnimation {
        duration: Math.round((root.wheelChained ? 190 : pal.dSlow + 260) * Math.min(1, pal.motion * 1.0))
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.wheelChained ? [0.15, 0.55, 0.3, 1.0, 1, 1] : [0.42, 0.0, 0.18, 1.0, 1, 1]
    } }
    // where card i is on the wheel: 0 in the middle, -1 the one before it, +1 the one after (fractions while it turns)
    function wheelOff(i) {
        var n = cardIds.length, x = (i - wheelPos) % n
        if (x > n / 2) x -= n
        if (x < -n / 2) x += n
        return x
    }
    // `repeat` is true for a held key: it only advances once the wheel is nearly there, so the wheel keeps pace with the key
    // and stops within about a card of letting go, instead of the goal running far ahead and the wheel rolling on for seconds
    function step(d, repeat) {
        var n = cardIds.length
        var lead = Math.abs(wheelGoal - wheelPos)
        if (repeat && lead > 1.15) return
        dir = d >= 0 ? 1 : -1
        wheelChained = lead > 0.02
        wheelGoal += dir * Math.max(1, Math.abs(d))
        wheelPos = wheelGoal
        cur = ((cur + d) % n + n) % n
    }
    // "1 of 3 up to date" for the companions that are installed
    readonly property string upToDateText: {
        var ids = root.companionIds, n = 0, ok = 0
        for (var i = 0; i < ids.length; i++) {
            var c = byId(ids[i])
            if (c && c.chosen && c.present) { n++; if (c.state === "up-to-date") ok++ }
        }
        return n === 0 ? "none installed" : ok + " of " + n + " up to date"
    }

    // ---------------------------------------------------------------- status
    function refresh(net) {
        if (statusProc.running || busy) return
        statusProc.command = ["python3", helper, "status"].concat(net ? ["--refresh"] : [])
        statusProc.running = true
    }
    function gotStatus(text) {
        var o = parse(text)
        if (!o || !o.components) { flash("The version helper did not answer.", true); return }
        comps = o.components
        checked = o.checked || 0
        offline = !!o.offline
        autoOn = !!o.autocheck
        extBusy = (o.busy && !opProc.running) ? o.busy : null
        loaded = true
        if (open && !firstCheck && (checked === 0 || Date.now() / 1000 - checked > 3600)) { firstCheck = true; firstT.restart() }      // first time, or the last look is over an hour old: one quiet look at GitHub per opening (no timer, no polling)
    }
    Timer { id: firstT; interval: 400; onTriggered: { if (root.checked === 0) root.flash("Looking at GitHub…", false); root.refresh(true) } }
    function checkNow() { if (!working) { flash("Looking at GitHub…", false); refresh(true) } }

    // ---------------------------------------------------------------- the commit list of one card (read only when it is opened)
    property string logFor: ""
    function setList(id, patch) {
        var m = Object.assign({}, lists)
        m[id] = Object.assign({ open: false, commits: [], more: false, loading: false, offline: false, tags: [] }, m[id] || {}, patch)
        lists = m
    }
    function toggleList(id) {
        var cur = lists[id]
        var op = !(cur && cur.open)
        setList(id, { open: op })
        if (op && (!cur || cur.commits.length === 0)) { loadLog(id, 0); loadTags(id) }
    }
    // the card in the middle shows its recent commits by itself (a click on a commit's Install still asks first)
    property string pendList: ""
    Timer { id: pendT; interval: 300; onTriggered: root.showList(root.pendList) }
    function showList(id) {
        var cur = lists[id]
        if (cur && cur.open && cur.commits.length > 0) return
        if (logProc.running) { pendList = id; pendT.restart(); return }
        setList(id, { open: true })
        if (!cur || cur.commits.length === 0) { loadLog(id, 0); loadTags(id) }
    }
    function loadLog(id, from) {
        if (logProc.running) return
        logFor = id
        setList(id, { loading: true })
        logProc.command = ["python3", helper, "log", id, "--from", String(from)]
        logProc.running = true
    }
    function gotLog(text) {
        var o = parse(text), id = logFor
        if (!o) { setList(id, { loading: false }); return }
        var cur = lists[id] || { commits: [] }
        var all = cur.commits.concat(o.commits)
        setList(id, { commits: all, more: !!o.more, loading: false, offline: !!o.offline })
    }
    property string tagsFor: ""
    function loadTags(id) {
        if (tagsProc.running) return
        tagsFor = id
        tagsProc.command = ["python3", helper, "tags", id]
        tagsProc.running = true
    }
    function gotTags(text) {
        var o = parse(text)
        if (o && o.tags) setList(tagsFor, { tags: o.tags.slice(0, 60) })
    }

    // ---------------------------------------------------------------- the confirm dialog (shown BEFORE anything runs)
    function ask(kind, id, ref, label) {
        if (locked || planProc.running) return
        dlgReq = { kind: kind, id: id, ref: ref, label: label || ref }
        planProc.command = ["python3", helper, "plan", id, ref]
        planProc.running = true
    }
    function gotPlan(text) {
        var p = parse(text), r = dlgReq
        if (!p || p.ok === false || !r) { flash(p && p.error ? p.error : "That could not be prepared right now. Nothing was changed.", true); return }
        dlg = { kind: r.kind, id: r.id, ref: r.ref, label: r.label, plan: p, targets: null, err: "" }
        Qt.callLater(function () { root.focusRequested("pw") })
    }
    function askUpdate(id) {
        var c = byId(id)
        if (!c || !c.latest) { flash("Press Check now first, so we know what the newest version is.", true); return }
        ask("update", id, c.latest.sha, c.latest.short)
    }
    function askInstallNew(id) {
        var c = byId(id)
        dlg = { kind: "install-new", id: id, label: c.name, plan: { needs_root: c.needs_root, warnings: [], backups: [], diffstat: "" }, targets: null, err: "" }
        Qt.callLater(function () { root.focusRequested("pw") })
    }
    function askRollback(id) {
        var c = byId(id)
        if (!c || !c.previous) return
        ask("rollback", id, c.previous.sha, c.previous.short)
    }
    function askUnpin(id) {
        var c = byId(id)
        if (!c || !c.latest) { flash("Press Check now first, whenever you are ready.", true); return }
        ask("unpin", id, c.latest.sha, c.latest.short)
    }
    function askRestore(id) {
        var c = byId(id)
        var root_ = id === "ai-antivirus" || id === "ai-firewall"
        dlg = { kind: "restore", id: id, label: c ? c.name : id, plan: { needs_root: root_, warnings: ["Puts back the newest restore copy that was saved for " + (c ? c.name : id) + " (by a restore copy you made, or by an update). Whatever was recorded since then is replaced by it."], backups: [], diffstat: "" }, targets: null, err: "" }
        Qt.callLater(function () { root.focusRequested("pw") })
    }
    // a restore copy of the card in the middle, saved by hand
    function askSnapshot(id) {
        var c = byId(id)
        if (!c || locked) return
        var root_ = id === "ai-antivirus" || id === "ai-firewall"
        dlg = { kind: "snapshot", id: id, label: c.name, plan: { needs_root: root_, warnings: [], backups: backupText(id), diffstat: "" }, targets: null, err: "" }
        Qt.callLater(function () { root.focusRequested("pw") })
    }
    function backupText(id) {
        if (id === "halcyon") return ["Halcyon's own folder in ~/.config/Halcyon"]
        if (id === "luna") return ["~/.config/luna/luna.toml", "her memory file and conversations"]
        if (id === "halcyon-music") return ["~/.config/halcyon-music and the small files in ~/.local/share/halcyon-music"]
        if (id === "halcyon-fm") return ["the Halcyon Files settings folder in ~/.config"]
        if (id === "ai-antivirus") return ["/var/lib/ai-antivirus (services stop for a moment)"]
        if (id === "ai-firewall") return ["/etc/ai-firewall (the config)"]
        return []
    }
    // anything Update all would act on: it is the window's main action only then (otherwise a quiet button)
    readonly property bool anyBehind: {
        var order = root.updateOrder
        for (var i = 0; i < order.length; i++) {
            var c = byId(order[i])
            if (c && c.chosen && c.present && !c.pinned && c.state === "behind") return true
        }
        return false
    }
    function askAll() {
        var t = []
        var order = root.updateOrder
        for (var i = 0; i < order.length; i++) {
            var c = byId(order[i])
            if (c && c.chosen && c.present && !c.pinned && c.state === "behind") t.push(c)
        }
        var root_ = false
        for (var j = 0; j < t.length; j++) if (t[j].needs_root) root_ = true
        dlg = { kind: "updateall", id: "all", label: "everything", plan: { needs_root: root_, warnings: [], backups: [], diffstat: "" }, targets: t, err: "" }
        Qt.callLater(function () { root.focusRequested("pw") })
    }
    function closeDialog() { dlg = null; dlgPw = "" }
    function confirmDialog() {
        var d = dlg
        if (!d || locked) return
        if (d.kind === "updateall" && d.targets.length === 0) { closeDialog(); return }
        var args = []
        if (d.kind === "install") args = ["install-version", d.id, d.ref]
        else if (d.kind === "update") args = ["update", d.id]
        else if (d.kind === "install-new") args = ["update", d.id]
        else if (d.kind === "rollback") args = ["rollback", d.id]
        else if (d.kind === "unpin") args = ["unpin", d.id]
        else if (d.kind === "updateall") args = ["update", "all"]
        else if (d.kind === "restore") args = ["restore-backup", d.id]
        else if (d.kind === "snapshot") args = ["snapshot", d.id]
        var needsRoot = !!(d.plan && d.plan.needs_root)
        if (needsRoot) {
            if (dlgPw === "") { dlg = Object.assign({}, d, { err: "Please enter your admin password to go on." }); return }
            args.push("--password-stdin")
        }
        var pw = needsRoot ? dlgPw : ""
        dlgPw = ""
        dlg = null
        startOp(d.id, args, pw)
    }
    function startOp(id, args, pw) {
        opFor = id
        opLines = []
        opStep = ""
        opResult = null
        opPw = pw
        opProc.command = ["python3", helper].concat(args)
        opProc.running = true
    }
    function opLine(line) {
        if (line.indexOf("##step ") === 0) { opStep = line.substring(7); return }
        if (line.indexOf("##result ") === 0) { opResult = parse(line.substring(9)); return }
        var l = opLines.length >= 300 ? opLines.slice(100) : opLines.slice()
        l.push(line)
        opLines = l
    }
    function opDone(code) {
        if (!opResult) opResult = { ok: false, error: code === 143 ? "Stopped. You can try again whenever you like." : "It paused early (exit code " + code + "). The full log is in ~/.local/state/halcyon/versions.log." }
        var ids = []
        // the commit lists show the new installed / newer / older marks
        for (var k in lists) if (lists[k].open) ids.push(k)
        var m = Object.assign({}, lists)
        for (var i = 0; i < ids.length; i++) m[ids[i]] = Object.assign({}, m[ids[i]], { commits: [], more: false })
        lists = m
        statusProc.command = ["python3", helper, "status"]
        statusProc.running = true
        for (var j = 0; j < ids.length; j++) { loadLogLater = ids[j] }
        reloadT.restart()
    }
    property string loadLogLater: ""
    Timer { id: reloadT; interval: 600; onTriggered: { if (root.loadLogLater !== "" && root.open) { root.loadLog(root.loadLogLater, 0); root.loadLogLater = "" } } }
    function pinToggle(id) {
        var c = byId(id)
        if (!c || locked) return
        if (c.pinned) askUnpin(id)
        else startOp(id, ["pin", id], "")
    }

    // ---------------------------------------------------------------- the daily check (off by default)
    function setAuto(on) {
        if (autoProc.running) return
        autoProc.command = ["python3", helper, "autocheck", on ? "on" : "off"]
        autoProc.running = true
    }

    function show() { open = true; refresh(false); Qt.callLater(function () { root.focusRequested("panel") }) }
    function hide() { open = false; optsOpen = false; dlg = null; dlgPw = ""; firstCheck = false }
    function toggle() { if (open) hide(); else show() }
    property bool linger: false
    onOpenChanged: {
        if (!open) { linger = true; lingerT.restart() }
        else if (loaded && checked === 0) checkNow()
    }
    Timer {
        id: lingerT
        interval: (root.pal ? root.pal.dMed : 300) + 80
        onTriggered: {                              // closed for good: let go of the lists
            root.linger = false
            if (root.open) return
            root.lists = ({}); root.dlg = null; root.note = ""
            if (!root.busy) { root.opLines = []; root.opResult = null }
            gc()
        }
    }
    Timer { id: noteT; interval: 6000; onTriggered: root.note = "" }

    // ---------------------------------------------------------------- processes
    Process {
        id: statusProc
        stdout: StdioCollector { onStreamFinished: root.gotStatus(text) }
        onExited: { if (root.note === "Looking at GitHub…") root.flash(root.offline ? "GitHub cannot be reached right now, so this is the view saved last time." : "All checked.", root.offline) }
    }
    Process {
        id: logProc
        stdout: StdioCollector { onStreamFinished: root.gotLog(text) }
    }
    Process {
        id: tagsProc
        stdout: StdioCollector { onStreamFinished: root.gotTags(text) }
    }
    Process {
        id: planProc
        stdout: StdioCollector { onStreamFinished: root.gotPlan(text) }
    }
    Process {
        id: autoProc
        stdout: StdioCollector { onStreamFinished: { var o = root.parse(text); if (o && o.ok) root.autoOn = !!o.enabled; else root.flash((o && o.error) || "The daily check could not be changed just now.", true) } }
    }
    Process {
        id: opProc
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.opLine(line) }
        onRunningChanged: { if (running && root.opPw !== "") { write(root.opPw + "\n"); root.opPw = "" } }
        onExited: code => root.opDone(code)
    }

    // ---------------------------------------------------------------- pieces
    component Label: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        color: root.pal.muted
        font.family: root.pal.uiFont
        font.pixelSize: root.pal.tCap
        font.weight: Font.Medium
    }
    component Small: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        color: root.pal.muted
        font.family: root.pal.uiFont
        font.pixelSize: root.pal.tCap + 1
        elide: Text.ElideRight
    }
    component Mono: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        color: root.pal.text
        font.family: root.pal.mono
        font.pixelSize: root.pal.tCap + 1
    }
    component Btn: Rectangle {
        id: b
        property string label: ""
        property bool primary: false
        property bool disabled: false
        property bool busy: false
        signal clicked()
        implicitWidth: bTxt.implicitWidth + 26
        implicitHeight: 32
        radius: 10
        opacity: disabled && !busy ? 0.4 : 1
        color: primary ? (bMa.containsMouse && !disabled ? Qt.lighter(root.pal.accent, 1.08) : root.pal.accent)
                       : (bMa.containsMouse && !disabled ? root.pal.fillHover : root.pal.fill)
        scale: bMa.pressed && !disabled ? 0.97 : 1
        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Behavior on opacity { NumberAnimation { duration: root.pal.dFast } }
        Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: bTxt
            transform: Magnet { pal: root.pal; area: bMa; on: b.primary && !b.disabled }
            z: 1
            anchors.centerIn: parent
            text: b.label
            color: b.primary ? root.pal.bg : root.pal.text
            font.family: root.pal.uiFont
            font.pixelSize: root.pal.tBody - 1
            font.weight: Font.Normal
        }
        BusySweep { pal: root.pal; active: b.busy; outerRadius: b.radius }
        MouseArea { id: bMa; enabled: !b.busy; anchors.fill: parent; hoverEnabled: true; cursorShape: b.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: if (!b.disabled) b.clicked() }
    }
    component Tag: Rectangle {
        property string label: ""
        property color tone: root.pal.muted
        implicitWidth: tagTxt.implicitWidth + 16
        implicitHeight: 20
        radius: 10
        color: Qt.alpha(tone, 0.16)
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: tagTxt; anchors.centerIn: parent; text: parent.label; color: parent.tone; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; font.weight: Font.Normal }
    }

    // ---------------------------------------------------------------- the window
    LazyLoader {
        active: root.open || root.linger
        Host {
            id: win
            desktop: root.pal.deskWin
            title: "Version Center"
            deskWidth: 980
            deskHeight: 720
            namespace: "island-versions"
            keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            onCloseRequested: root.hide()

            MouseArea { anchors.fill: parent; enabled: !win.desktop; onClicked: root.hide() }

            Item {
                id: qp
                anchors.fill: parent
                focus: true
                property bool ready: false
                readonly property real target: (ready && root.open) ? 1 : 0
                property real reveal: 0
                onTargetChanged: reveal = target
                Behavior on reveal { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Component.onCompleted: { ready = true; Qt.callLater(function () { qp.forceActiveFocus() }) }
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) { if (root.dlg !== null) root.closeDialog(); else if (root.optsOpen) root.optsOpen = false; else root.hide(); e.accepted = true }
                    else if (root.dlg !== null) return
                    else if (e.key === Qt.Key_Left) { root.step(-1, e.isAutoRepeat); e.accepted = true }
                    else if (e.key === Qt.Key_Right) { root.step(1, e.isAutoRepeat); e.accepted = true }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { root.optsOpen = !root.optsOpen; e.accepted = true }
                }
                Connections {
                    target: root
                    function onFocusRequested(what) { if (what === "pw" && root.dlg !== null && root.dlg.plan && root.dlg.plan.needs_root) pwIn.forceActiveFocus(); else qp.forceActiveFocus() }
                }

                Rectangle { visible: !win.desktop; anchors.fill: parent; color: Qt.alpha(root.pal.bg, 0.58 * Math.max(0, Math.min(1, qp.reveal))) }

                Glass {
                    id: panel
                    pal: root.pal
                    width: win.desktop ? qp.width : Math.min(1000, qp.width - 80)
                    height: win.desktop ? qp.height : Math.min(740, qp.height - 80)
                    radius: win.desktop ? 0 : root.pal.rXl
                    opacityBody: 1
                    border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.30)
                    // with the options beside it the window slides left, so the pair stays centred
                    readonly property real optW: 360
                    readonly property bool beside: !win.desktop && qp.width - width >= optW + 32
                    property real shift: root.optsOpen && beside ? Math.max(0, optW + 20 - (qp.width - width) / 2) : 0
                    Behavior on shift { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -shift
                    opacity: win.desktop ? 1 : qp.reveal
                    scale: win.desktop ? 1 : 0.97 + 0.03 * qp.reveal
                    MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // the title bar: the name, a dot (green = all well, accent = working, amber = offline) and when it was last looked at
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.pal.lineSoft }
                            RowLayout {
                                anchors { fill: parent; leftMargin: 26; rightMargin: 14 }
                                spacing: 8
                                DecodeText { pal: root.pal; text: "Version Center"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tTitle; font.weight: Font.Medium }
                                Rectangle {
                                    id: stDot
                                    Layout.preferredWidth: 9; Layout.preferredHeight: 9
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 5
                                    color: root.offline || root.extBusy ? root.pal.warn : (root.working ? root.pal.accent : (root.checked > 0 ? root.pal.good : root.pal.muted))
                                    Behavior on color { ColorAnimation { duration: root.pal.dMed } }
                                    property real pulse: 1
                                    opacity: root.working ? pulse : 1
                                    SequentialAnimation on pulse {
                                        running: root.working && root.pal.motion > 0.3
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 0.3; duration: 700; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                                    }
                                }
                                Text {
                                    text: root.note !== "" ? root.note : (root.checked > 0 ? root.ago(root.checked) : "")
                                    color: root.note !== "" ? (root.noteBad ? root.pal.warn : root.pal.good) : root.pal.muted
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                    renderType: Text.QtRendering
                                }
                                CalmIconBtn {
                                    pal: root.pal
                                    glyph: 0xF0156
                                    tip: "Close"
                                    onClicked: root.hide()
                                }
                            }
                        }

                        // the middle: the carousel (and, while one runs, what an update is doing)
                        ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.margins: 22
                        spacing: 16

                        // an "Update all" run is summed up here
                        CheckDraw {
                            visible: !root.busy && !!root.opResult && !!root.opResult.results && !!root.opResult.ok
                            pal: root.pal; color: root.pal.good
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            visible: !root.busy && root.opResult !== null && !!root.opResult.results
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            lineHeight: 1.2
                            text: root.opResult && root.opResult.results ? (root.opResult.ok ? "All done. Everything is in place." : "A few things did not update. Each card tells you more.") : ""
                            color: root.opResult && root.opResult.ok ? root.pal.good : root.pal.warn
                            font.family: root.pal.uiFont
                            font.pixelSize: root.pal.tBody - 1
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            visible: !root.busy && root.opResult !== null && root.opFor === "all" && !root.opResult.results && !!root.opResult.error
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            lineHeight: 1.2
                            text: root.opResult && root.opResult.error ? root.opResult.error : ""
                            color: root.pal.warn
                            font.family: root.pal.uiFont
                            font.pixelSize: root.pal.tBody - 1
                        }
                        Rectangle {
                            visible: root.busy && root.opFor === "all"
                            Layout.fillWidth: true
                            implicitHeight: allCol.implicitHeight + 24
                            radius: root.pal.rSm
                            color: Qt.alpha(root.pal.bg, 0.45)
                            border.width: 1
                            border.color: root.pal.lineSoft
                            ColumnLayout {
                                id: allCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                spacing: 8
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: root.opStep !== "" ? root.opStep : "Taking care of it…"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody - 1; font.weight: Font.Normal; Layout.fillWidth: true; elide: Text.ElideRight }
                                    Btn { label: "Cancel"; onClicked: opProc.running = false }
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: root.lastLines(7); color: root.pal.muted; font.family: root.pal.mono; font.pixelSize: root.pal.tCap; elide: Text.ElideRight; maximumLineCount: 7 }
                            }
                        }

                        // one card in the middle; the previous and the next one stand on a wheel beside it, turned toward it
                        RowLayout {
                            id: carousel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.maximumWidth: 900
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8
                            WheelHandler { onWheel: w => { if (Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y)) root.step(w.angleDelta.x > 0 ? -1 : 1) } }

                            VersionBtn { pal: root.pal; label: "‹"; onClicked: root.step(-1) }
                            Item {
                                id: wheel
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                readonly property real heroW: Math.min(430, width * 0.52)
                                // how far a card at +-1 sits from the middle: its inner edge tucks a little behind the middle card
                                readonly property real reach: heroW * 0.69

                                // one slot per card. Every slot is the same real card (nothing swaps or cross-fades); the wheel only moves, turns and
                                // shrinks it by `off` (0 = middle, -1 the one before, +1 the one after, fractions while it rolls).
                                Repeater {
                                    model: root.cardIds
                                    delegate: Item {
                                        id: slot
                                        required property string modelData
                                        required property int index
                                        readonly property var comp: root.byId(modelData)
                                        readonly property real off: root.wheelOff(index)
                                        readonly property real a: Math.abs(off)
                                        visible: root.loaded && comp !== null && a < 1.75
                                        width: wheel.heroW
                                        height: wheel.height
                                        x: wheel.width / 2 - width / 2 + Math.max(-1.7, Math.min(1.7, off)) * wheel.reach
                                        z: 10 - a * 10
                                        opacity: Math.max(0, Math.min(1, (1.75 - a) / 0.5))
                                        scale: 1 - 0.2 * Math.min(1.3, a)
                                        // turned about its own vertical middle, then a perspective divide (z stays flat, see HoverTilt)
                                        transform: Matrix4x4 {
                                            matrix: {
                                                var w = slot.width, h = slot.height
                                                if (w < 1 || h < 1) return Qt.matrix4x4()
                                                var k = slot.a < 1 ? slot.a * slot.a * (3 - 2 * slot.a) : Math.min(1.25, slot.a)      // eases in, so a card leaves the middle gently
                                                var th = 50 * Math.PI / 180 * k
                                                var cx = w / 2, cy = h / 2, d = 900
                                                var c = Math.cos(th)
                                                var p0 = (slot.off < 0 ? -1 : 1) * Math.sin(th) / d
                                                var p3 = 1 - p0 * cx
                                                return Qt.matrix4x4(c + cx * p0, 0, 0, cx * p3 - c * cx,
                                                                    cy * p0,     1, 0, cy * p3 - cy,
                                                                    0,           0, 1, 0,
                                                                    p0,          0, 0, p3)
                                            }
                                        }

                                        Loader {
                                            anchors.fill: parent
                                            active: slot.comp !== null
                                            enabled: slot.a < 0.3
                                            sourceComponent: Component {
                                                VersionHero {
                                                    vc: root
                                                    comp: slot.comp
                                                    onClicked: root.optsOpen = !root.optsOpen
                                                }
                                            }
                                        }
                                        // the cards beside the middle one sit a little further back: darker
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: root.pal.rXl
                                            color: Qt.alpha(root.pal.bg, 0.42 * Math.min(1, slot.a))
                                            visible: slot.a > 0.01
                                        }
                                        MouseArea {
                                            PressTint { pal: root.pal; area: parent }
                                            hoverEnabled: true
                                            anchors.fill: parent
                                            enabled: slot.a > 0.3
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.step(slot.off < 0 ? -1 : 1)
                                            onWheel: w => root.step((w.angleDelta.x || w.angleDelta.y) > 0 ? -1 : 1)
                                        }
                                    }
                                }
                                Skeleton {
                                    pal: root.pal
                                    loading: !root.loaded
                                    anchors.centerIn: parent
                                    width: parent.width * 0.6; height: parent.height * 0.8
                                    radius: root.pal.rXl
                                }
                            }
                            VersionBtn { pal: root.pal; label: "›"; onClicked: root.step(1) }
                        }
                        }

                        // the bottom bar: what you do to everything at once
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 66
                            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: root.pal.lineSoft }
                            RowLayout {
                                anchors { fill: parent; leftMargin: 22; rightMargin: 22; topMargin: 1 }
                                spacing: 8
                                Btn {
                                    Layout.fillWidth: true
                                    label: statusProc.running ? "Checking…" : "Check now"
                                    busy: statusProc.running
                                    disabled: root.working || root.extBusy !== null
                                    onClicked: root.checkNow()
                                }
                                Btn {
                                    Layout.fillWidth: true
                                    label: root.isBusyFor("all") && root.opFor === "all" ? "Updating…" : "Update all"
                                    busy: root.busy && root.opFor === "all"
                                    primary: root.anyBehind
                                    disabled: root.working || root.extBusy !== null
                                    onClicked: root.askAll()
                                }
                                Btn {
                                    Layout.fillWidth: true
                                    label: root.autoOn ? "Daily updates: on" : "Daily updates: off"
                                    primary: root.autoOn
                                    disabled: root.locked
                                    busy: autoProc.running
                                    onClicked: root.setAuto(!root.autoOn)
                                }
                                Btn {
                                    Layout.fillWidth: true
                                    label: "Save restore copy"
                                    disabled: root.locked || !root.loaded || !root.byId(root.curId) || root.byId(root.curId).state === "not-chosen" || root.byId(root.curId).state === "missing" || root.byId(root.curId).state === "pacman"
                                    onClicked: root.askSnapshot(root.curId)
                                }
                            }
                        }
                    }

                    VersionOptions {
                        id: optsCard
                        parent: panel.beside ? qp : panel
                        readonly property bool want: root.optsOpen && root.loaded && comp !== null
                        opacity: want ? 1 : 0
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                        transform: Translate { x: (1 - optsCard.opacity) * 28 }
                        width: panel.optW
                        height: panel.beside ? panel.height : panel.height - 24
                        x: panel.beside ? panel.x + panel.width + 8 : panel.width - width - 12
                        y: panel.beside ? panel.y : 12
                        radius: panel.beside || win.desktop ? root.pal.rLg : panel.radius - y
                        vc: root; comp: root.byId(root.curId)
                        onClosed: root.optsOpen = false
                    }

                    // the confirm dialog: nothing runs until this is accepted
                    Rectangle {
                        id: veil
                        anchors.fill: parent
                        radius: panel.radius
                        visible: opacity > 0.01
                        opacity: root.dlg !== null ? 1 : 0
                        color: Qt.alpha(root.pal.bg, 0.72)
                        Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                        MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }

                        Rectangle {
                            id: dbox
                            anchors.centerIn: parent
                            width: Math.min(620, parent.width - 60)
                            height: Math.min(parent.height - 60, dcol.implicitHeight + 40)
                            radius: root.pal.rLg
                            color: root.pal.surface
                            border.width: 1
                            border.color: root.pal.line
                            clip: true

                            ColumnLayout {
                                id: dcol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
                                spacing: 12
                                readonly property var d: root.dlg
                                readonly property var p: d ? d.plan : null

                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    color: root.pal.text
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tTitle
                                    font.weight: Font.Normal
                                    text: !dcol.d ? "" : (dcol.d.kind === "updateall" ? "Bring everything up to date?"
                                        : dcol.d.kind === "restore" ? "Put the saved copy of " + dcol.d.label + " back?"
                                        : dcol.d.kind === "snapshot" ? "Save a restore copy of " + dcol.d.label + "?"
                                        : dcol.d.kind === "install-new" ? "Install " + dcol.d.label + "?"
                                        : dcol.d.kind === "rollback" ? "Roll back " + (root.byId(dcol.d.id) ? root.byId(dcol.d.id).name : "") + " to " + dcol.d.label + "?"
                                        : dcol.d.kind === "unpin" ? "Unpin " + (root.byId(dcol.d.id) ? root.byId(dcol.d.id).name : "") + " and follow main again?"
                                        : dcol.d.kind === "update" ? "Update " + (root.byId(dcol.d.id) ? root.byId(dcol.d.id).name : "") + " to " + dcol.d.label + "?"
                                        : "Install " + dcol.d.label + " of " + (root.byId(dcol.d.id) ? root.byId(dcol.d.id).name : "") + "?")
                                }
                                // from -> to
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.p && dcol.p.to)
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    color: root.pal.muted
                                    font.family: root.pal.mono
                                    font.pixelSize: root.pal.tCap + 1
                                    font.features: ({ "zero": 1 }); text: dcol.p && dcol.p.to ? ((dcol.p.from ? dcol.p.from.short : "?") + "  →  " + dcol.p.to.short + "   " + dcol.p.to.subject + (dcol.p.commits_between !== null && dcol.p.commits_between !== undefined ? "   (" + dcol.p.commits_between + " commits)" : "")) : ""
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.p && dcol.p.diffstat)
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                    text: dcol.p ? "Changes: " + dcol.p.diffstat : ""
                                }
                                // what an Update all will touch
                                Repeater {
                                    model: dcol.d && dcol.d.targets ? dcol.d.targets : []
                                    delegate: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        required property var modelData
                                        Layout.fillWidth: true
                                        font.features: ({ "zero": 1 }); text: modelData.name + ":  " + (modelData.installed ? modelData.installed.short : "?") + "  →  " + (modelData.latest ? modelData.latest.short : "?")
                                        color: root.pal.text
                                        font.family: root.pal.mono
                                        font.pixelSize: root.pal.tCap + 1
                                    }
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.d && dcol.d.kind === "updateall" && dcol.d.targets.length === 0)
                                    Layout.fillWidth: true
                                    text: "Everything that is not pinned is already up to date. Nothing to do."
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tBody - 1
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.d && dcol.d.kind === "updateall")
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    text: "Halcyon goes first, then LUNA, Halcyon Music, Halcyon Files, ai-firewall and ai-antivirus (the order install.sh uses). Pinned ones are left just as they are."
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.d && dcol.d.kind === "install-new")
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    text: "This runs install.sh for that one component, just as it would in a terminal. You did not choose it at install, so it stays untouched until you decide."
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.d && dcol.d.kind === "unpin")
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    text: "It will follow the newest main again, and is brought up to date now."
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                }
                                // warnings: an older version is said loudly, with what is done about it
                                Repeater {
                                    model: dcol.p ? dcol.p.warnings : []
                                    delegate: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        required property var modelData
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        lineHeight: 1.2
                                        text: "A gentle note:  " + modelData
                                        color: modelData.indexOf("OLDER") >= 0 || modelData.indexOf("schema") >= 0 ? root.pal.warn : root.pal.muted
                                        font.family: root.pal.uiFont
                                        font.pixelSize: root.pal.tCap + 1
                                    }
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.p && dcol.p.backups && dcol.p.backups.length > 0 && dcol.d.kind !== "unpin")
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    text: dcol.p && dcol.p.backups ? (dcol.d.kind === "snapshot" ? "Saved:  " : "Kept safe first:  ") + dcol.p.backups.join("   ·   ") : ""
                                    color: root.pal.text
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                }
                                Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.d && dcol.d.kind !== "updateall" && dcol.d.kind !== "install-new" && dcol.d.kind !== "unpin" && dcol.d.kind !== "restore" && dcol.d.kind !== "snapshot")
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.2
                                    text: "If the new version does not pass its health check, the version you have now is gently put back for you. Installing a specific version pins it, so updates leave it alone until you unpin."
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                }
                                // the admin password: once, to the helper's stdin, never stored
                                Rectangle {
                                    visible: !!(dcol.p && dcol.p.needs_root)
                                    Layout.fillWidth: true
                                    height: 36
                                    radius: 18
                                    color: root.pal.zen ? root.pal.field : root.pal.box(Qt.alpha(root.pal.surface, 0.8))
                                    border.width: 1
                                    border.color: pwIn.activeFocus ? Qt.alpha(root.pal.accent, 0.5) : root.pal.lineSoft
                                    TextInput { font.hintingPreference: Font.PreferNoHinting;
                                        id: pwIn
                                        anchors.fill: parent
                                        anchors.leftMargin: 16; anchors.rightMargin: 16
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: TextInput.Password
                                        passwordCharacter: "\u2022"
                                        color: root.pal.text
                                        font.family: root.pal.uiFont
                                        font.pixelSize: root.pal.tBody
                                        clip: true
                                        text: root.dlgPw
                                        onTextEdited: root.dlgPw = text
                                        onAccepted: root.confirmDialog()
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            visible: !parent.text && !parent.activeFocus
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "your admin password (asked once, never stored)"
                                            color: root.pal.muted
                                            font.family: root.pal.uiFont
                                            font.pixelSize: root.pal.tBody
                                        }
                                    }
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    visible: !!(dcol.d && dcol.d.err !== "")
                                    text: dcol.d ? dcol.d.err : ""
                                    color: root.pal.bad
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap + 1
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    spacing: 8
                                    Item { Layout.fillWidth: true }
                                    Btn { label: "Cancel"; onClicked: root.closeDialog() }
                                    Btn {
                                        primary: true
                                        label: !dcol.d ? "" : (dcol.d.kind === "updateall" ? "Update all" : dcol.d.kind === "rollback" ? "Roll back" : dcol.d.kind === "unpin" ? "Unpin and update" : dcol.d.kind === "install-new" ? "Install" : dcol.d.kind === "restore" ? "Put back" : dcol.d.kind === "snapshot" ? "Save copy" : dcol.d.kind === "update" ? "Update" : "Install this version")
                                        disabled: !!(dcol.d && dcol.d.kind === "updateall" && dcol.d.targets.length === 0)
                                        onClicked: root.confirmDialog()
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
