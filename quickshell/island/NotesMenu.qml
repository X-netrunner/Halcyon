import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Notes.
//   Super + N  ->  a small panel on the side of the screen, over your windows, already waiting for the text of a new note:
//                  type, press Enter, it is saved and the panel goes away. Shift + Enter makes a new line, Esc closes.
//   >all notes ->  (launcher commands) every note in one window: search, filter, pin, tick off, copy, delete.
// Tasks: a note can be a task, with a time. Settings > Notes lets the local Ollama model sort new notes in the background
//   ("call mom at 6" = a task due 18:00, "idea: dark lock screen" = a plain note) and asks first or does it by itself. A task with a
//   time sends a notification when it is due (scripts/halcyon-notes.py + halcyon-notes-due.timer). Saving never waits for the model.
// The panel opens on the opposite side from the pop-out console (so the two never sit on top of each other), at the same height.
Scope {
    id: root
    Pending { id: pend }
    property var pal
    property bool stars: true
    property string sysmode: ""
    property var starData: null
    property bool profileStars: true
    property var opt: ({})                  // the island's settings: the stars follow the Desktop builder's direction, speed and colour
    property string spot: "tl"              // where the pop-out console opens (Desktop builder > Where the boxes open)
    property bool open: false
    property string mode: "quick"           // quick: the small new-note panel | all: the full list

    property var notes: []
    property string search: ""
    property string filter: "all"           // all | open | tasks | due | pinned | done | g:<group> (a group Organise made)
    property bool flash: false              // "Saved", for a moment, before the quick panel leaves

    readonly property bool panelRight: spot.charAt(1) !== "r"      // the console is on the left -> the notes panel goes right
    readonly property bool panelBottom: spot.charAt(0) === "b"

    function show() { mode = "quick"; flash = false; open = true; loadNotes() }
    function showAll() { mode = "all"; search = ""; filter = "all"; orgOpen = false; composing = false; open = true; loadNotes() }
    function openAll() { mode = "all"; search = ""; filter = "all"; loadNotes() }      // from the panel: stays open, becomes the list
    function openAllFiltered(f) { mode = "all"; search = ""; filter = f; loadNotes() }   // the panel's round doors: the list, already on that filter
    function hide() { dropStaged(); open = false; flash = false; composing = false; editId = "" }
    property bool composing: false          // the full list's + : a writing box under the list (the list stays open)
    function close() { hide() }
    function toggle() { if (open) hide(); else show() }
    function toggleAll() { if (open && mode === "all") hide(); else showAll() }

    // the window outlives `open` for a moment so the panel can slide away
    property bool linger: false
    onOpenChanged: if (!open) { linger = true; lingerT.restart() }
    Timer { id: lingerT; interval: (root.pal ? root.pal.dMed : 300) + 80; onTriggered: root.linger = false }

    // ---- Organise (scripts/halcyon-ai.py organise): tags, groups and duplicates. It first only PROPOSES; Apply carries the proposal out
    // (the script keeps a copy of notes.json from before as notes.json.bak-organise). Duplicates are found without the AI too.
    property bool orgOpen: false
    property string orgText: ""
    property bool orgChanges: false
    property bool orgOk: true
    property bool orgApplied: false
    readonly property string aiScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-ai.py"
    function organise() {
        if (orgProc.running) return
        orgOpen = true; orgText = ""; orgChanges = false; orgOk = true; orgApplied = false
        orgProc.command = ["python3", aiScript, "organise", "--json"]
        orgProc.running = true
    }
    function organiseApply() {
        if (orgProc.running || !orgChanges) return
        orgText = ""; orgApplied = true
        orgProc.command = ["python3", aiScript, "organise", "--apply", "--json"]
        orgProc.running = true
    }
    Process {
        id: orgProc
        stdout: StdioCollector {
            onStreamFinished: {
                var d = null
                try { d = JSON.parse(text) } catch (e) { d = null }
                root.orgOk = !!d && d.ok === true
                root.orgText = !d ? "No answer (is python3 there?)" : (d.ok ? d.text : d.error)
                root.orgChanges = !!d && d.ok === true && d.changes === true && !root.orgApplied
                if (root.orgApplied) root.loadNotes()
            }
        }
        onExited: {
            if (root.orgText === "") { root.orgOk = false; root.orgText = "No answer (is python3 there?)" }
        }
    }
    // the groups Organise gave the notes, for the filter row
    readonly property var groups: {
        var g = []
        for (var i = 0; i < notes.length; i++) if (notes[i].group && g.indexOf(notes[i].group) < 0) g.push(notes[i].group)
        return g.sort()
    }

    property bool notesLoaded: false
    property bool reloadAgain: false
    property bool vlmOn: false                  // Settings > Notes > Describe pictures: shows the Describe button
    function loadNotes() {
        if (fetchProc.running) { reloadAgain = true; return }      // a list asked for while one is being read was dropped, and the old one stayed
        fetchProc.running = true
        if (!confProc.running) confProc.running = true
    }

    Process {
        id: confProc
        command: ["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-notes.py", "conf"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.vlmOn = !!JSON.parse(text).NOTES_VLM && !!JSON.parse(text).aiEnabled } catch (e) { } }
        }
    }

    Process {
        id: fetchProc
        command: ["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-notes.py", "json"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.notesLoaded = true
                try { root.notes = JSON.parse(text).filter(function (n) { return String(n.id) !== pend.key && !(pend.key === "clear" && n.done) }) }
                catch (e) { /* a failed read keeps the list that is shown instead of emptying it */ }
            }
        }
        onExited: { root.notesLoaded = true; if (root.reloadAgain) { root.reloadAgain = false; root.loadNotes() } }
    }

    // every change (add, delete, pin, done) goes through one queue: a second one started while the first was still running
    // used to be lost (the process was busy, only its command was swapped), e.g. two quick pins or two notes added in a row
    property var queue: []
    function act(args) {
        queue = queue.concat([args])
        if (!actProc.running) nextAct()
    }
    function nextAct() {
        if (queue.length === 0) { loadNotes(); return }
        var a = queue[0]
        queue = queue.slice(1)
        actProc.command = ["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-notes.py"].concat(a)
        actProc.running = true
    }
    Process { id: actProc; onExited: root.nextAct() }

    // Edit: the note's own row turns into a writing box right where it is; Enter saves, Shift+Enter is a new line, Esc cancels
    property string editId: ""              // the note being changed (\"\": nothing is being edited)
    property string editText: ""
    property int editSeedN: 0
    function startEdit(n) { composing = false; editText = n.text || ""; editId = n.id }
    function cancelEdit() { editId = ""; editText = "" }
    function saveEdit(t) {
        var str = (t || "").trim()
        if (!str || editId === "") { cancelEdit(); return }
        act(["edit", editId, str]); editId = ""; editText = ""
    }
    function toggleCompose() { editId = ""; editText = ""; composing = !composing; editSeedN++ }
    // Enter in the writing box: a change to the note being edited, or a new note
    function submitCompose(t) {
        var str = (t || "").trim()
        if (!str) return false
        if (editId !== "") { act(["edit", editId, str]); editId = ""; return true }
        return addNote(str)
    }
    function addNote(t) {
        var str = (t || "").trim()
        if (!str) return false
        act(["add", str])
        return true
    }
    // the quick panel: save, say so, leave
    function saveQuick(t) {
        if (stagedImage !== "") {
            // a pasted picture is waiting: it becomes the note, what is typed is its caption (may be empty)
            var cap = (t || "").trim()
            act(["image", stagedImage, cap || "Clipboard image"])
            stagedImage = ""
            flash = true
            saveT.restart()
            return true
        }
        if (!addNote(t)) return false
        flash = true
        saveT.restart()
        return true
    }
    Timer { id: saveT; interval: 620; onTriggered: root.hide() }

    function toggleTask(id) { act(["task", String(id)]) }
    function setDue(id, spec) { act(["due", String(id), spec]) }            // "+1h" | "18:00" | "tomorrow 09:00" | "none"
    function answerTask(id, yes) { act([yes ? "accept" : "dismiss", String(id)]) }
    function thinkNote(id) { act(["think", String(id)]) }                 // run the AI over the note again
    // what the AI says under a note (the script writes think = {state, why, at}); "thinking" counts only while it is fresh,
    // so a crashed helper can never leave "thinking ..." on a note for ever
    function aiThinking(n) { return !!n.think && n.think.state === "thinking" && (Date.now() / 1000 - (n.think.at || 0)) < 120 }
    // the title of a note in the list is ALWAYS what you wrote (or said). The AI overview is shown under it and never replaces it.
    // the small header above a note in the full list: Pinned, Today, Yesterday, This week, Earlier ("" = no headers: while searching, or
    // on the Pinned filter where they would all say the same)
    function sectionOf(n) {
        if (!n || search.trim() !== "" || filter === "pinned") return ""
        if (n.pinned) return "Pinned"
        if (!n.created) return ""
        var t0 = new Date(); t0.setHours(0, 0, 0, 0)
        var d = new Date(n.created * 1000)
        var day = Math.floor((t0.getTime() - new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()) / 86400000)
        return day <= 0 ? "Today" : day === 1 ? "Yesterday" : day < 7 ? "This week" : "Earlier"
    }
    function titleOf(n) {
        var t = n.text || ""
        return t !== "" ? t : (n.image ? "Image note" : (n.audio ? "Voice note" : ""))
    }
    function hasTitle(n) { return false }
    function aiLabel(n) { return (n.think && n.think.real) ? "Overview" : "AI" }      // real = a summary of the note, not a status line
    function aiLine(n) {
        if (!n.think) return ""
        if (n.think.state === "thinking") return aiThinking(n) ? "AI is thinking ..." : ""
        if (hasTitle(n)) return (n.think.why || "").split("\n").slice(1).join("\n")   // the first line is the title now: only the rest (bullets) goes under it
        return n.think.why || ""
    }
    // the row closes up, then the note can be taken back for 5 s before the script deletes it
    property string leavingNote: ""
    Timer { id: goneT; interval: 170; onTriggered: root.finishDelete() }
    function delNote(id) {
        finishDelete()
        leavingNote = String(id)
        if (pal.motion > 0.05) goneT.restart(); else finishDelete()
    }
    function finishDelete() {
        var sid = leavingNote
        if (sid === "") return
        goneT.stop()
        pend.flush()
        var old = notes
        pend.ask(sid, "Note deleted", function () { act(["del", sid]) }, function () { root.notes = old })
        notes = notes.filter(function (n) { return String(n.id) !== sid })
        leavingNote = ""
    }
    function pinNote(id) { act(["pin", String(id)]) }
    function toggleDone(id) {
        // the box flips at once; the script then does the real work (repeating tasks, reminders) and the list is read again
        var sid = String(id)
        root.notes = root.notes.map(function (n) {
            if (String(n.id) !== sid) return n
            var c = {}
            for (var k in n) c[k] = n[k]
            c.done = !n.done
            return c
        })
        act(["done", sid])
    }

    readonly property int openCount: notes.filter(function (n) { return !n.done }).length
    readonly property int pinnedCount: notes.filter(function (n) { return n.pinned }).length
    readonly property int doneCount: notes.filter(function (n) { return n.done }).length
    readonly property int taskCount: notes.filter(function (n) { return n.task && !n.done }).length
    readonly property int dueCount: notes.filter(function (n) { return !!n.due && !n.done }).length
    readonly property int overdueCount: notes.filter(function (n) { return isOverdue(n) }).length
    readonly property int suggestCount: notes.filter(function (n) { return !!n.suggest }).length

    // where the words of a search are found in a note: [] when some word is nowhere, else the places ("picture text", ...)
    function editOne(a, b) {                  // true when a and b differ by at most one letter (typo, missing or extra letter)
        if (a === b) return true
        var la = a.length, lb = b.length
        if (Math.abs(la - lb) > 1) return false
        var i = 0
        while (i < la && i < lb && a[i] === b[i]) i++
        if (la === lb) return a.substring(i + 1) === b.substring(i + 1)
        return la > lb ? a.substring(i + 1) === b.substring(i) : a.substring(i) === b.substring(i + 1)
    }
    function matchWhere(n, q) {
        var terms = q.split(/\s+/).filter(function (t) { return t.length > 0 })
        var fields = [
            { name: "note", txt: ((n.text || "") + " " + (n.transcript || "")).toLowerCase() },
            { name: "picture text", txt: ((n.ocr && n.ocr.text) || "").toLowerCase() },
            { name: "picture description", txt: ((n.describe && n.describe.text) || "").toLowerCase() },
            { name: "overview", txt: ((n.think && n.think.why) || "").toLowerCase() },
            { name: "summary", txt: ((n.summary && n.summary.text) || "").toLowerCase() },
            { name: "tags", txt: ((n.tags || []).join(" ") + " " + (n.group || "")).toLowerCase() }
        ]
        var where = []
        for (var t = 0; t < terms.length; t++) {
            var hit = false
            for (var f = 0; f < fields.length; f++) {
                if (fields[f].txt.indexOf(terms[t]) >= 0) { hit = true; if (where.indexOf(fields[f].name) < 0) where.push(fields[f].name) }
            }
            if (!hit && terms[t].length >= 5) {
                for (var g = 0; g < fields.length && !hit; g++) {
                    var ws = fields[g].txt.split(/\W+/)
                    for (var w = 0; w < ws.length; w++) {
                        if (ws[w].length >= 4 && root.editOne(terms[t], ws[w])) { hit = true; if (where.indexOf(fields[g].name) < 0) where.push(fields[g].name); break }
                    }
                }
            }
            if (!hit) return []
        }
        return where
    }
    // under a row while searching: where the words were found when it is not in the note itself ("Found in: picture text")
    function foundIn(n) {
        var q = search.trim().toLowerCase()
        if (!q) return ""
        var w = root.matchWhere(n, q)
        if (w.length === 0 || w.indexOf("note") >= 0) return ""
        return "Found in: " + w.join(", ")
    }

    readonly property var filteredNotes: {
        var q = search.trim().toLowerCase()
        var f = filter
        var out = notes.filter(function (n) {
            if (f === "open" && n.done) return false
            if (f === "done" && !n.done) return false
            if (f === "pinned" && !n.pinned) return false
            if (f === "tasks" && (!n.task || n.done)) return false
            if (f === "due" && (!n.due || n.done)) return false
            if (f.indexOf("g:") === 0 && n.group !== f.substring(2)) return false
            return !q || root.matchWhere(n, q).length > 0
        })
        // pinned first, otherwise the order of the file (newest first)
        return out.map(function (n, i) { return { n: n, i: i } })
                  .sort(function (a, b) { return ((b.n.pinned ? 1 : 0) - (a.n.pinned ? 1 : 0)) || (a.i - b.i) })
                  .map(function (e) { return e.n })
    }

    // ---- the list the window shows. It used to be the filtered array itself, so every reload (a tick, a pin, any change) handed the
    // ListView a NEW array: it rebuilt every row, scrolled back to the top and closed every row that was open. Now the view holds a
    // ListModel of note ids that is brought in line with the filtered list (rows removed, added or moved, nothing else), and each row
    // looks its note up by id. A tick changes one note; the list stays where it is and the open rows stay open.
    readonly property var noteMap: {
        var m = {}
        for (var i = 0; i < notes.length; i++) m[String(notes[i].id)] = notes[i]
        return m
    }
    ListModel { id: rowModel }
    function syncRows() {
        var ids = filteredNotes.map(function (n) { return String(n.id) })
        var want = {}
        for (var a = 0; a < ids.length; a++) want[ids[a]] = true
        for (var i = rowModel.count - 1; i >= 0; i--) if (!want[rowModel.get(i).nid]) rowModel.remove(i)
        for (var k = 0; k < ids.length; k++) {
            if (k < rowModel.count && rowModel.get(k).nid === ids[k]) continue
            var found = -1
            for (var m = k + 1; m < rowModel.count; m++) if (rowModel.get(m).nid === ids[k]) { found = m; break }
            if (found >= 0) rowModel.move(found, k, 1)
            else rowModel.insert(k, { nid: ids[k] })
        }
    }
    function noteAbove(i) {          // the note in the row above row i (null for the first row, or while a row is leaving)
        if (i <= 0 || i - 1 >= rowModel.count) return null
        var n = noteMap[String(rowModel.get(i - 1).nid)]
        return n === undefined ? null : n
    }
    onFilteredNotesChanged: syncRows()

    // when a task is due, in the same words: "Today 18:00" / "Tomorrow 09:00" / "20 Oct 14:30"
    function dueText(ts) {
        if (!ts) return ""
        var d = new Date(ts * 1000)
        var t0 = new Date(); t0.setHours(0, 0, 0, 0)
        var day = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() - t0.getTime()) / 86400000)
        var hm = Qt.formatTime(d, "hh:mm")
        return day === 0 ? "Today " + hm : day === 1 ? "Tomorrow " + hm : day === -1 ? "Yesterday " + hm : Qt.formatDate(d, "d MMM") + " " + hm
    }
    function isOverdue(n) { return !!n.due && !n.done && n.due * 1000 < Date.now() }
    // the quick choices when you press Remind on a task (the script reads them: "18:00" means the next 18:00)
    function remindChoices() {
        var h = new Date().getHours()
        return [
            { t: "In 30 min", s: "+30m" },
            { t: "In 1 hour", s: "+1h" },
            { t: "Later today", s: "later" },                 // a few gentle nudges during the day instead of one time
            { t: (h < 18 ? "Today" : "Tomorrow") + " 18:00", s: "18:00" },
            { t: "Tomorrow 09:00", s: "tomorrow 09:00" },
            { t: "No reminder", s: "none" }
        ]
    }

    // "Today 14:30" / "Yesterday 09:05" / "18 Oct 21:40"
    function whenOf(n) {
        if (!n.created) return n.date || ""
        var d = new Date(n.created * 1000)
        var t0 = new Date(); t0.setHours(0, 0, 0, 0)
        var day = Math.floor((t0.getTime() - new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()) / 86400000)
        var hm = Qt.formatTime(d, "hh:mm")
        return day <= 0 ? "Today " + hm : day === 1 ? "Yesterday " + hm : Qt.formatDate(d, "d MMM") + " " + hm
    }

    // Multimedia notes support (Audio playback, voice recording, image clip)
    property string playingAudioId: ""
    Process {
        id: audioPlayProc
        onExited: root.playingAudioId = ""
    }
    function togglePlayAudio(id, path) {
        if (playingAudioId === id) {
            audioPlayProc.running = false
            playingAudioId = ""
        } else {
            audioPlayProc.running = false
            playingAudioId = id
            audioPlayProc.command = ["pw-play", path]
            audioPlayProc.running = true
        }
    }

    // ---- voice notes: record (stays on while you work elsewhere) -> speech to text -> the AI
    readonly property string notesPy: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-notes.py"
    property bool isRecording: false
    property bool stopping: false            // the recorder is being closed: a status read in that moment must not switch the card back on
    property real recStart: 0                // when it began (ms)
    property real nowMs: Date.now()
    property string notice: ""               // a short message in the panel header ("No microphone ...")
    function say(t) { notice = t; noticeT.restart() }
    Timer { id: noticeT; interval: 4500; onTriggered: root.notice = "" }
    Timer { id: stopT; interval: 4000; onTriggered: root.stopping = false }
    Timer { interval: 1000; repeat: true; running: root.isRecording; triggeredOnStart: true; onTriggered: root.nowMs = Date.now() }

    Process {
        id: recStartProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.indexOf("REC_STARTED") < 0) {
                    root.isRecording = false
                    var m = text.match(/REC_FAILED:(.*)/)
                    root.say(m ? m[1] : "The recording could not start. Check the microphone and try again.")
                }
            }
        }
    }
    // is a recording really running? (asked when the shell starts, e.g. after a reload, and every 3 s while one is on:
    // a recorder that died - no microphone, sound server restarted - must not leave the card up for ever)
    Process {
        id: recStatProc
        command: ["python3", root.notesPy, "rec-status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.stopping) return
                try {
                    var st = JSON.parse(text.trim().split("\n").pop())
                    if (st.recording) { if (!root.isRecording) root.recStart = (st.started || 0) * 1000; root.isRecording = true }
                    else if (root.isRecording) root.isRecording = false
                } catch (e) { /* keep what is shown */ }
            }
        }
    }
    Timer { interval: 3000; repeat: true; running: root.isRecording; onTriggered: if (!recStatProc.running) recStatProc.running = true }
    Component.onCompleted: { recStatProc.running = true; syncRows() }

    // the dots: start -> the panel leaves and a small card stays on every workspace until Stop; Stop -> saved, written down, sorted by the AI
    function toggleRecord(text) {
        if (isRecording) {
            isRecording = false
            stopping = true; stopT.restart()
            Quickshell.execDetached(["python3", notesPy, "rec-stop"])
            recStopTimer.restart()
        } else {
            stopping = false
            isRecording = true
            recStart = Date.now(); nowMs = recStart
            recStartProc.command = ["python3", notesPy, "rec-start", text || ""]
            recStartProc.running = true
            hide()
        }
    }
    function cancelRecord() {                // throw the recording away
        isRecording = false
        stopping = true; stopT.restart()
        Quickshell.execDetached(["python3", notesPy, "rec-cancel"])
    }
    Timer {
        id: recStopTimer
        interval: 900
        onTriggered: root.loadNotes()
    }
    function transcribeNote(id) { Quickshell.execDetached(["python3", notesPy, "transcribe", String(id)]) }
    // what the speech-to-text says under a voice note
    function summaryNote(id) { Quickshell.execDetached(["python3", notesPy, "summary", String(id)]) }
    function summaryBusy(n) { return !!n.summary && n.summary.state === "working" && (Date.now() / 1000 - (n.summary.at || 0)) < 600 }
    function summaryText(n) { return (n.summary && n.summary.state === "done" && n.summary.text) ? n.summary.text : "" }
    function summaryStatus(n) {
        if (!n.summary) return ""
        if (n.summary.state === "working") return summaryBusy(n) ? "Writing the summary ..." : ""
        if (n.summary.state === "done") return ""
        return n.summary.msg || ""
    }
    // the short overview under a note; the generic "plain note" line says nothing and is left out
    function overviewText(n) {
        var l = aiLine(n)
        return (n.think && (n.think.why || "").indexOf("Looks like a plain note") === 0 && !aiThinking(n)) ? "" : l
    }
    function panelShown(n) {
        return overviewText(n) !== "" || summaryText(n) !== "" || summaryStatus(n) !== ""
            || (!!n.image && (ocrText(n) !== "" || ocrLine(n) !== "" || descLine(n) !== "")) || (!!n.describe && n.describe.state === "done")
    }
    function ocrNote(id) { Quickshell.execDetached(["python3", notesPy, "ocr", String(id)]) }
    function describeNote(id) { Quickshell.execDetached(["python3", notesPy, "describe", String(id)]) }
    function ocrBusy(n) { return !!n.ocr && n.ocr.state === "working" && (Date.now() / 1000 - (n.ocr.at || 0)) < 120 }
    function descBusy(n) { return !!n.describe && n.describe.state === "working" && (Date.now() / 1000 - (n.describe.at || 0)) < 330 }
    function ocrText(n) { return (n.ocr && n.ocr.state === "done" && n.ocr.text) ? n.ocr.text : "" }
    function descText(n) { return (n.describe && n.describe.state === "done" && n.describe.text) ? n.describe.text : "" }
    function ocrLine(n) {                     // a status under a picture note: reading it, or why it could not be read
        if (!n.ocr) return ""
        if (n.ocr.state === "working") return ocrBusy(n) ? "Reading the text in the picture ..." : ""
        if (n.ocr.state === "empty") return "No text found in the picture."
        if (n.ocr.state === "done") return ""
        return n.ocr.msg || ""
    }
    function descLine(n) {
        if (!n.describe) return ""
        if (n.describe.state === "working") return descBusy(n) ? "Looking at the picture ..." : ""
        if (n.describe.state === "done") return ""
        return n.describe.msg || ""
    }
    function sttBusy(n) { return !!n.stt && n.stt.state === "working" && (Date.now() / 1000 - (n.stt.at || 0)) < 900 }
    function sttLine(n) {
        if (!n.stt) return ""
        if (n.stt.state === "working") return sttBusy(n) ? "Writing it down ..." : ""
        if (n.stt.state === "done") return ""
        return n.stt.msg || ""
    }

    // Ctrl + V in the quick panel: a picture on the clipboard is shown in the panel and waits for a caption; Enter then saves it
    // as a note (the picture alone is fine too), the x or Esc throws it away. Anything else on the clipboard is pasted as text.
    Process {
        id: pasteProc
        stdout: StdioCollector {
            onStreamFinished: {
                var m = text.match(/CLIP_STAGED:(.+)/)
                if (m) {
                    root.dropStaged()                // a second picture replaces the first
                    root.stagedImage = m[1].trim()
                    root.pasteDone = false
                    root.pasteText = false
                } else if (text.indexOf("CLIP_OK") >= 0) {
                    root.pasteDone = true
                    root.flash = true
                    saveT.restart()
                    root.loadNotes()
                } else if (root.imageOnly) {
                    root.pasteDone = false
                    root.say("No picture on the clipboard")      // the Picture button: nothing to add, and no text is pasted
                } else {
                    root.pasteDone = false
                    root.pasteText = true            // no picture there: the field pastes the text
                }
            }
        }
    }
    property bool pasteDone: false
    property bool pasteText: false
    property string stagedImage: ""          // a pasted picture that is waiting for its caption (not a note until Enter)
    function dropStaged() {
        if (stagedImage !== "") Quickshell.execDetached(["python3", notesPy, "clip-drop", stagedImage])
        stagedImage = ""
    }
    property bool imageOnly: false           // the Picture button: a picture or nothing (Ctrl + V falls back to pasting text)
    function pasteImage() {
        if (pasteProc.running) return
        imageOnly = true
        pasteDone = false; pasteText = false
        pasteProc.command = ["python3", notesPy, "clip-stage"]
        pasteProc.running = true
    }
    function pasteClipboard(caption) {
        if (pasteProc.running) return
        imageOnly = false
        pasteDone = false; pasteText = false
        pasteProc.command = ["python3", notesPy, "clip-stage"]
        pasteProc.running = true
    }

    // the recording card: where the panel opens, on every workspace, until the recording is stopped. It takes no keyboard focus
    // and covers only itself, so you can keep working underneath
    LazyLoader {
        active: root.isRecording && !(root.open && root.mode === "quick")
        PanelWindow {
            id: recWin
            visible: true
            anchors { top: !root.panelBottom; bottom: root.panelBottom; left: !root.panelRight; right: root.panelRight }
            margins {
                top: Math.max(0, root.pal.boxTop - 24)
                bottom: Math.max(0, root.pal.boxEdge - 24)
                left: Math.max(0, 22 - 24)
                right: Math.max(0, 22 - 24)
            }
            implicitWidth: 384
            implicitHeight: 100
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "island-notes"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Glass {
                pal: root.pal
                anchors.centerIn: parent
                width: 336
                height: 68
                radius: root.pal.rXl
                opacityBody: root.pal.solid ? 1 : 0.92
                border.color: Qt.alpha(root.pal.bad, 0.55)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 12
                    spacing: 12
                    Rectangle {
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                        radius: 6
                        color: root.pal.bad
                        SequentialAnimation on opacity {
                            running: root.isRecording && root.pal.motion > 0.3
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            Layout.fillWidth: true
                            text: "Recording voice note"
                            wrapMode: Text.Wrap
                            color: root.pal.text
                            font.family: root.pal.uiFont
                            font.pixelSize: root.pal.tBody
                            font.weight: Font.Medium
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            Layout.fillWidth: true
                            readonly property int secs: Math.max(0, Math.floor((root.nowMs - root.recStart) / 1000))
                            text: Math.floor(secs / 60) + ":" + (secs % 60 < 10 ? "0" : "") + (secs % 60) + "   \u00b7   becomes a note when you stop"
                            wrapMode: Text.Wrap
                            color: root.pal.muted
                            font.family: root.pal.uiFont
                            font.pixelSize: root.pal.tCap
                        }
                    }
                    ActionChip {
                        pal: root.pal
                        label: "Stop"
                        on: true
                        implicitHeight: 32
                        onClicked: root.toggleRecord("")
                    }
                    RoundBtn {
                        pal: root.pal
                        size: 30
                        glyph: String.fromCodePoint(0xF01B4)
                        onClicked: root.cancelRecord()
                    }
                }
            }
        }
    }

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "island-notes"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // a click anywhere outside the panel closes it; the full list also dims what is behind it
            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(root.pal.bg, root.mode === "all" ? 0.45 : 0)
                opacity: root.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Behavior on color { ColorAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                MouseArea { anchors.fill: parent; onClicked: root.hide() }
            }

            Loader {
                anchors.fill: parent
                active: root.mode === "quick"
                sourceComponent: quickPanel
            }
            Loader {
                anchors.fill: parent
                active: root.mode === "all"
                sourceComponent: allNotes
            }
        }
    }

    // =====================================================================================================================
    //  SUPER + N: the new-note panel (the compact "C" layout)
    //  One line to write on (pencil, text, Voice, Picture, Send), a hairline, and five round doors into the full list:
    //  Tasks (a red dot while one is overdue), Open notes, Reminders (tasks with a time), Pinned, All.
    // =====================================================================================================================
    Component {
        id: quickPanel
        Item {
            id: qp
            property bool ready: false
            readonly property real target: (ready && root.open) ? 1 : 0
            property real reveal: 0
            onTargetChanged: reveal = target
            Behavior on reveal { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
            Component.onCompleted: { ready = true; Qt.callLater(function () { qin.forceActiveFocus() }) }

            Glass {
                id: panel
                transform: GrowFrom { pal: root.pal; shown: root.open; ox: root.panelRight ? panel.width : 0; oy: root.panelBottom ? panel.height : 0 }
                UndoBar { pal: root.pal; pending: pend; z: 50; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 } }
                pal: root.pal
                width: 440
                height: col.implicitHeight + 32
                radius: root.pal.rXl
                opacityBody: root.pal.solid ? 1 : 0.90
                shadowScale: 0.2            // the note line sat in a heavy dark halo; this keeps only a faint, tight one
                shadowReach: 0.3            // (it used to reach 22-34 px around the box; now about 7-10 px)
                border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.40)
                opacity: qp.reveal
                x: root.panelRight ? qp.width - width - 22 + (1 - qp.reveal) * width * 0.4
                                   : 22 - (1 - qp.reveal) * width * 0.4
                y: root.panelBottom ? qp.height - height - root.pal.boxEdge : root.pal.boxTop
                MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }

                NoteStars {
                    anchors.fill: parent
                    anchors.margins: 1
                    pal: root.pal
                    opt: root.opt
                    running: root.stars && root.open
                    count: 28
                }

                ColumnLayout {
                    id: col
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                    spacing: 12

                    // a pasted picture, waiting for its caption
                    Rectangle {
                        visible: root.stagedImage !== ""
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? 96 : 0
                        radius: panel.radius - col.anchors.margins
                        color: Qt.alpha(root.pal.bg, 0.55)
                        border.width: root.pal.calm ? 0 : 1
                        border.color: root.pal.lineSoft
                        clip: true
                        Skeleton {
                            anchors.fill: parent
                            anchors.margins: 6
                            pal: root.pal
                            loading: stagedImg.status === Image.Loading
                            radius: Math.max(0, parent.radius - 4)
                        }
                        Image {
                            id: stagedImg
                            anchors.fill: parent
                            anchors.margins: 6
                            source: root.stagedImage !== "" ? "file://" + root.stagedImage : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            sourceSize.width: 640            // a pasted screenshot can be 4K or more: decode only what the small preview shows
                            sourceSize.height: 640
                            cache: false
                        }
                        RoundBtn {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 6
                            pal: root.pal
                            size: 24
                            glyph: String.fromCodePoint(0xF0156)
                            onClicked: root.dropStaged()
                        }
                    }

                    // a short message ("No microphone ..."), only while there is one
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: root.notice !== ""
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        text: root.notice
                        wrapMode: Text.Wrap
                        color: root.pal.bad
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tCap
                    }

                    // the writing line: pencil, the text, Voice, Picture, Send
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        spacing: 8

                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            Layout.alignment: Qt.AlignVCenter
                            text: String.fromCodePoint(0xF03EB)
                            color: root.pal.accent
                            font.family: root.pal.font
                            font.pixelSize: 17
                        }

                        Flickable {
                            id: fl
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: Math.max(44, Math.min(120, qin.contentHeight + 12))
                            contentWidth: width
                            contentHeight: Math.max(height, qin.contentHeight)
                            clip: true
                            RubberBand { pal: root.pal }
                            function ensureVisible(r) {
                                if (contentY >= r.y) contentY = r.y
                                else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height
                            }
                            TextEdit { font.hintingPreference: Font.PreferNoHinting;
                                id: qin
                                width: fl.width
                                y: Math.max(0, (fl.height - contentHeight) / 2)
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                color: root.pal.text
                                selectionColor: Qt.alpha(root.pal.accent, 0.45)
                                selectedTextColor: root.pal.text
                                font.family: root.pal.uiFont
                                font.pixelSize: root.pal.tBody + 1
                                cursorDelegate: Rectangle { width: 2; radius: 1; color: root.pal.accent }
                                onCursorRectangleChanged: fl.ensureVisible(cursorRectangle)
                                Connections {
                                    target: root
                                    function onPasteTextChanged() { if (root.pasteText) { qin.paste(); root.pasteText = false } }
                                    function onPasteDoneChanged() { if (root.pasteDone) { qin.text = ""; root.pasteDone = false } }
                                }
                                Keys.onPressed: e => {
                                    if (e.key === Qt.Key_Escape) { root.hide(); e.accepted = true }
                                    else if ((e.matches(StandardKey.Paste) || ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_V))) {
                                        // a picture on the clipboard is saved as a note; otherwise the text is pasted when the check answers
                                        root.pasteClipboard(qin.text)
                                        e.accepted = true
                                    }
                                    else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) {
                                        if (root.saveQuick(qin.text)) qin.text = ""
                                        e.accepted = true
                                    }
                                }
                                Text { renderType: Text.QtRendering
                                    visible: qin.text.length === 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.stagedImage !== "" ? "Add a few words for this picture" : "Write a note"
                                    color: root.pal.mutedHi
                                    font: qin.font
                                }
                            }
                        }

                        Orb {
                            pal: root.pal
                            size: 36
                            glyph: 0xF036D
                            danger: root.isRecording
                            enabledBtn: !recStartProc.running
                            tip: root.isRecording ? "Stop recording" : "Voice note"
                            onClicked: { root.toggleRecord(qin.text); if (root.isRecording) qin.text = "" }
                            BusySweep { pal: root.pal; active: recStartProc.running; outerRadius: 18 }
                        }
                        Orb {
                            pal: root.pal
                            size: 36
                            glyph: 0xF0976
                            enabledBtn: !pasteProc.running
                            tip: "Picture from the clipboard"
                            onClicked: root.pasteImage()
                            BusySweep { pal: root.pal; active: pasteProc.running; outerRadius: 18 }
                        }
                        Item { implicitWidth: 4; implicitHeight: 1 }
                        Orb {
                            pal: root.pal
                            size: 44
                            glyph: root.flash ? 0xF012C : 0xF005D
                            primary: true
                            enabledBtn: root.flash || qin.text.trim().length > 0 || root.stagedImage !== ""
                            tip: "Save (Enter)"
                            onClicked: { if (root.saveQuick(qin.text)) qin.text = "" }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: root.pal.fillHover
                    }

                    // five doors into the full list, each on its own filter
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Repeater {
                            model: [
                                { f: "tasks",  g: 0xF0135, tip: "Tasks",     n: root.taskCount,    dot: root.overdueCount > 0, size: 44 },
                                { f: "open",   g: 0xF039A, tip: "Open notes", n: root.openCount,   dot: false,                  size: 44 },
                                { f: "due",    g: 0xF009C, tip: "Reminders", n: root.dueCount,     dot: false,                  size: 44 },
                                { f: "pinned", g: 0xF0403, tip: "Pinned",    n: root.pinnedCount,  dot: false,                  size: 44 },
                                { f: "all",    g: 0xF0570, tip: "All notes", n: root.notes.length, dot: false,                  size: 36 }
                            ]
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 46
                                Orb {
                                    anchors.centerIn: parent
                                    pal: root.pal
                                    size: modelData.size
                                    glyph: modelData.g
                                    tone: (modelData.f === "tasks" || modelData.f === "due") && modelData.n > 0 ? "accent" : "muted"
                                    badge: modelData.dot
                                    tip: modelData.tip + (modelData.n > 0 ? "  \u00b7  " + modelData.n : "")
                                    onClicked: root.openAllFiltered(modelData.f)
                                }
                            }
                        }
                    }

                    // the little grip along the bottom edge
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 4
                        radius: 2
                        color: root.pal.fillHover
                    }
                }
            }
        }
    }

    // =====================================================================================================================
    //  >all notes: the whole list
    // =====================================================================================================================
    Component {
        id: allNotes
        Item {
            id: an
            property bool ready: false
            readonly property real target: (ready && root.open) ? 1 : 0
            property real reveal: 0
            onTargetChanged: reveal = target
            Behavior on reveal { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
            Component.onCompleted: { ready = true; Qt.callLater(function () { sin.forceActiveFocus() }) }

            Glass {
                id: card
                pal: root.pal
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.composing ? -(composer.height + 12) / 2 : 0
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                width: Math.min(parent.width - 80, 760)
                height: Math.min(parent.height - 80 - (root.composing ? composer.height + 12 : 0), 760)
                radius: root.pal.rXl
                opacityBody: root.pal.solid ? 1 : 0.90
                border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
                opacity: an.reveal
                scale: 0.96 + 0.04 * an.reveal
                MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }

                NoteStars {
                    anchors.fill: parent
                    anchors.margins: 1
                    pal: root.pal
                    opt: root.opt
                    running: root.stars && root.open
                    count: 56
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 14

                    // header: one glyph, the name, one line under it, the actions as icons (names in a tooltip)
                    CalmHeader {
                        Layout.fillWidth: true
                        pal: root.pal
                        glyph: 0xF09A8
                        titleSize: 20
                        title: "Notes"
                        sub: root.openCount + " open" + (root.taskCount > 0 ? "   \u00b7   " + root.taskCount + (root.taskCount === 1 ? " task" : " tasks") : "") + (root.doneCount > 0 ? "   \u00b7   " + root.doneCount + " done" : "")

                        CalmIconBtn {
                            pal: root.pal
                            glyph: 0xF06B0
                            visible: root.notes.length >= 2
                            active: root.orgOpen
                            busy: orgProc.running
                            tip: root.orgOpen ? "Close Organise" : "Organise: tags, groups, duplicates"
                            onClicked: root.orgOpen ? (root.orgOpen = false) : root.organise()
                        }
                        CalmIconBtn {
                            pal: root.pal
                            glyph: 0xF01B4
                            visible: root.doneCount > 0
                            tip: "Clear completed"
                            onClicked: {
                                pend.flush()
                                var old = root.notes
                                root.notes = old.filter(function (n) { return !n.done })
                                pend.ask("clear", "Completed cleared", function () { root.act(["clear"]) }, function () { root.notes = old })
                            }
                        }
                        CalmIconBtn {
                            pal: root.pal
                            glyph: 0xF0415
                            primary: !root.composing
                            active: root.composing
                            tip: root.composing ? "Close the writing box" : "New note"
                            onClicked: root.toggleCompose()
                        }
                        CalmIconBtn {
                            pal: root.pal
                            glyph: 0xF0156
                            tip: "Close"
                            onClicked: root.hide()
                        }
                    }

                    // search
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: height / 2
                        color: "transparent"
                        SearchExpand {
                            id: searchFx
                            pal: root.pal
                            input: sin
                            color: root.pal.zen ? root.pal.field : Qt.alpha(root.pal.bg, 0.55)
                            border.width: root.pal.zen && !sin.activeFocus ? 0 : 1
                            border.color: sin.activeFocus ? root.pal.accent : root.pal.lineSoft
                            Behavior on border.color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            id: sGlyph
                            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                            text: String.fromCodePoint(0xF0349)
                            color: sin.activeFocus ? root.pal.accent : root.pal.muted
                            font.family: root.pal.font; font.pixelSize: 15
                        }
                        MouseArea {
                            id: sClrMa
                            visible: sin.text !== ""
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 34; height: parent.height
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { sin.text = ""; sin.forceActiveFocus() }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "\u2715"; color: sClrMa.containsMouse ? root.pal.text : root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; scale: sClrMa.pressed ? 0.94 : 1; Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } } }
                            hoverEnabled: true
                        }
                        TextInput { font.hintingPreference: Font.PreferNoHinting;
                            id: sin
                            opacity: searchFx.t
                            anchors.fill: parent
                            anchors.leftMargin: 46
                            anchors.rightMargin: 40
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.pal.text
                            selectionColor: Qt.alpha(root.pal.accent, 0.45)
                            font.family: root.pal.uiFont
                            font.pixelSize: root.pal.tBody
                            clip: true
                            onTextChanged: root.search = text
                            Keys.onEscapePressed: root.hide()
                            Text { 
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Search notes, voice, picture text"
                                color: root.pal.muted
                                font: sin.font
                                visible: !sin.text
                            }
                        }
                    }

                    // Organise: what it proposes, and Apply
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.orgOpen
                        implicitHeight: orgCol.implicitHeight + 24
                        radius: root.pal.rMd
                        color: Qt.alpha(root.pal.accent, 0.08)
                        border.width: 1
                        border.color: root.orgOk ? Qt.alpha(root.pal.accent, 0.35) : Qt.alpha(root.pal.warn, 0.5)
                        ColumnLayout {
                            id: orgCol
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                            spacing: 8
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                Layout.fillWidth: true
                                text: orgProc.running ? (root.orgApplied ? "Organising…" : "Looking through your notes for tags, groups and duplicates…") : root.orgText
                                color: orgProc.running ? root.pal.muted : (root.orgOk ? root.pal.text : root.pal.warn)
                                font.family: root.pal.uiFont
                                font.pixelSize: root.pal.tCap + 1
                                lineHeight: 1.25
                                wrapMode: Text.Wrap
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    Layout.fillWidth: true
                                    visible: root.orgChanges
                                    text: "Nothing changes until Apply. Duplicates are merged; a backup is kept."
                                    color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap
                                }
                                Item { Layout.fillWidth: true; visible: !root.orgChanges }
                                ActionChip { pal: root.pal; label: "Apply"; doneLabel: "Applied"; primary: true; implicitHeight: 28; visible: root.orgChanges; busy: orgProc.running && root.orgApplied; disabled: orgProc.running; onClicked: root.organiseApply() }
                                ActionChip { pal: root.pal; label: root.orgChanges ? "Not now" : "Close"; implicitHeight: 28; onClicked: root.orgOpen = false }
                            }
                        }
                    }

                    // filter (and the groups Organise made)
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "all", t: "All", n: root.notes.length },
                                { id: "open", t: "Open", n: root.openCount },
                                { id: "tasks", t: "Tasks", n: root.taskCount },
                                { id: "due", t: "Due", n: root.dueCount },
                                { id: "pinned", t: "Pinned", n: root.pinnedCount },
                                { id: "done", t: "Done", n: root.doneCount }
                            ].concat(root.groups.map(function (g) {
                                return { id: "g:" + g, t: "# " + g, n: root.notes.filter(function (n) { return n.group === g }).length }
                            }))
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool on: root.filter === modelData.id
                                width: flRow.implicitWidth + 22
                                height: 28
                                radius: 14
                                color: fma.pressed ? root.pal.wash3 : (on ? Qt.alpha(root.pal.accent, 0.18) : (fma.containsMouse ? root.pal.wash2 : "transparent"))
                                transform: PressShrink { pal: root.pal; area: fma }
                                Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                Row {
                                    id: flRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.t
                                        color: on ? root.pal.accent : root.pal.text
                                        font.family: root.pal.uiFont
                                        font.pixelSize: root.pal.tCap + 1
                                        font.weight: Font.DemiBold
                                    }
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.n
                                        color: on ? Qt.alpha(root.pal.accent, 0.8) : root.pal.mutedHi
                                        font.family: root.pal.uiFont
                                        font.pixelSize: root.pal.tCap
                                    }
                                }
                                MouseArea {
                                    id: fma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.filter = modelData.id
                                }
                            }
                        }
                    }

                    // the list
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    ListView {
                        id: listView
                        anchors.fill: parent
                        clip: true
                        spacing: 8
                        model: rowModel
                        RubberBand { pal: root.pal }
                        reuseItems: false
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 5 }

                        delegate: Item {
                            id: wrap
                            required property string nid
                            required property int index
                            // the note, looked up by id; it keeps the last one it had while the row is on its way out
                            readonly property var fresh: root.noteMap[nid]
                            property var modelData: ({})
                            onFreshChanged: if (fresh !== undefined) modelData = fresh
                            Component.onCompleted: if (fresh !== undefined) modelData = fresh
                            readonly property string sec: root.sectionOf(modelData)
                            readonly property bool firstOfSec: sec !== "" && (index === 0 || root.sectionOf(root.noteAbove(index)) !== sec)
                            width: listView.width
                            height: (firstOfSec ? secHead.height + 10 : 0) + noteRow.height
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                id: secHead
                                visible: wrap.firstOfSec
                                height: visible ? 18 : 0
                                x: 4
                                text: wrap.sec
                                color: wrap.sec === "Pinned" ? root.pal.accent : root.pal.mutedHi
                                font.family: root.pal.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                font.letterSpacing: root.pal.calm ? 0.2 : 1.0
                            }
                            Rectangle {          // a hairline after the section's name
                                visible: wrap.firstOfSec
                                x: secHead.implicitWidth + 14
                                y: secHead.height / 2
                                width: Math.max(0, wrap.width - x - 4); height: 1
                                color: root.pal.lineSoft
                            }
                        SwipeHint { pal: root.pal; swipe: sw; anchors.fill: noteRow }
                        Rectangle {
                            id: noteRow
                            activeFocusOnTab: !editing && open === 1
                            onActiveFocusChanged: if (activeFocus) listView.currentIndex = wrap.index
                            Keys.onPressed: e => {
                                if (editing || e.isAutoRepeat || open < 1) return
                                if (e.key === Qt.Key_Delete && (e.modifiers & Qt.ShiftModifier)) { e.accepted = true; root.delNote(wrap.nid) }
                                else if (e.key === Qt.Key_P && (e.modifiers & Qt.ControlModifier)) { e.accepted = true; root.pinNote(wrap.nid) }
                                else if (e.key === Qt.Key_Escape) { e.accepted = true; sin.forceActiveFocus() }
                            }
                            property real open: root.leavingNote === wrap.nid ? 0 : 1
                            Behavior on open { enabled: root.pal.motion > 0.05; NumberAnimation { duration: 160; easing.type: Easing.InOutCubic } }
                            opacity: open
                            transform: Translate { x: sw.offset }
                            SwipeDrag { id: sw; pal: root.pal; canPin: true; enabled: !noteRow.editing; onRemove: root.delNote(wrap.nid); onPin: root.pinNote(wrap.nid) }
                            y: wrap.firstOfSec ? secHead.height + 10 : 0
                            readonly property var modelData: wrap.modelData
                            readonly property bool hot: rowHover.hovered || aiOpen || picking
                            readonly property bool editing: root.editId === wrap.nid     // this row is being edited in place
                            property bool expanded: false              // a long note shows its first lines until "Show more"
                            property bool aiOpen: false                // the AI / picture actions (Overview, Summarise, Describe ...) are shown
                            property bool copied: false
                            property bool picking: false               // the Remind choices are open
                            property bool copiedOcr: false
                            Timer { id: ocrCopyT; interval: 1400; onTriggered: noteRow.copiedOcr = false }
                            function markCopied() { copied = true; copiedT.restart() }
                            width: listView.width
                            height: Math.max(58, noteCol.implicitHeight + 28) * open
                            radius: root.pal.rMd
                            color: modelData.pinned ? Qt.alpha(root.pal.accent, hot ? 0.15 : 0.10)
                                   : (hot ? Qt.alpha(root.pal.surfaceHi, 0.60) : Qt.alpha(root.pal.bg, 0.42))
                            border.width: activeFocus ? root.pal.focusRing : 1
                            border.color: activeFocus ? root.pal.lineFocus : modelData.pinned ? Qt.alpha(root.pal.accent, 0.38) : (hot ? Qt.alpha(root.pal.accent, 0.22) : root.pal.zen ? "transparent" : root.pal.lineSoft)
                            clip: true
                            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                            Behavior on border.color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                            HoverHandler { id: rowHover }
                            Timer { id: copiedT; interval: 1300; onTriggered: noteRow.copied = false }

                            Rectangle {      // pinned notes carry an accent bar on the left
                                visible: noteRow.modelData.pinned
                                x: 0; y: 12
                                width: 3; height: parent.height - 24
                                radius: 1.5
                                color: root.pal.accent
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                // done box
                                MouseArea {
                                    id: doneMa
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    Layout.alignment: Qt.AlignTop
                                    Layout.topMargin: 14
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleDone(noteRow.modelData.id)
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 20; height: 20; radius: 10
                                        color: noteRow.modelData.done ? root.pal.accent : (doneMa.pressed ? root.pal.wash2 : "transparent")
                                        border.width: 1.5
                                        border.color: noteRow.modelData.done || doneMa.containsMouse ? root.pal.accent : root.pal.muted
                                        transform: PressShrink { pal: root.pal; area: doneMa }
                                        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                        Behavior on border.color { ColorAnimation { duration: root.pal.dFast } }
                                        Loader {
                                            anchors.fill: parent
                                            active: !!noteRow.modelData.done
                                            sourceComponent: Canvas {
                                                onPaint: {
                                                    var c = getContext("2d")
                                                    c.clearRect(0, 0, width, height)
                                                    c.strokeStyle = String(root.pal.bg)
                                                    c.lineWidth = 2
                                                    c.lineCap = "round"
                                                    c.lineJoin = "round"
                                                    c.beginPath()
                                                    c.moveTo(width * 0.24, height * 0.52)
                                                    c.lineTo(width * 0.43, height * 0.70)
                                                    c.lineTo(width * 0.76, height * 0.30)
                                                    c.stroke()
                                                }
                                            }
                                        }
                                    }
                                }

                                // text and time
                                ColumnLayout {
                                    id: noteCol
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    Layout.minimumWidth: 0
                                    Layout.alignment: Qt.AlignTop
                                    Layout.topMargin: 14
                                    Layout.bottomMargin: 14
                                    spacing: 10
                                    // ---- the note itself: the voice player, then what you wrote or said, then when ----
                                    // audio player
                                    Rectangle {
                                        visible: !!noteRow.modelData.audio
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        Layout.preferredHeight: 34
                                        clip: true
                                        radius: 17
                                        color: root.pal.box(Qt.alpha(root.pal.surface, 0.75))
                                        border.width: root.pal.zen && !((root.playingAudioId === noteRow.modelData.id)) ? 0 : 1
                                        border.color: (root.playingAudioId === noteRow.modelData.id) ? root.pal.accent : root.pal.lineSoft
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 12
                                            spacing: 8
                                            RoundBtn {
                                                pal: root.pal
                                                size: 24
                                                glyph: (root.playingAudioId === noteRow.modelData.id) ? String.fromCodePoint(0xF04DB) : String.fromCodePoint(0xF040A)
                                                onClicked: root.togglePlayAudio(noteRow.modelData.id, noteRow.modelData.audio)
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: (root.playingAudioId === noteRow.modelData.id) ? "Playing voice note..." : "Voice note"
                                                color: (root.playingAudioId === noteRow.modelData.id) ? root.pal.accent : root.pal.text
                                                font.family: root.pal.uiFont
                                                font.pixelSize: root.pal.tCap
                                                font.weight: (root.playingAudioId === noteRow.modelData.id) ? Font.Medium : Font.Normal
                                            }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                text: String.fromCodePoint(0xF036D)
                                                color: (root.playingAudioId === noteRow.modelData.id) ? root.pal.accent : root.pal.muted
                                                font.family: root.pal.font
                                                font.pixelSize: 13
                                            }
                                        }
                                    }

                                    // speech to text: while it writes, or why it could not
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        visible: !!noteRow.modelData.audio && root.sttLine(noteRow.modelData) !== ""
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        text: root.sttLine(noteRow.modelData)
                                        color: root.sttBusy(noteRow.modelData) ? root.pal.mutedHi : root.pal.bad
                                        font.family: root.pal.uiFont
                                        font.pixelSize: root.pal.tCap
                                        font.italic: true
                                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 4
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            visible: !!noteRow.modelData.audio && !!noteRow.modelData.transcript
                                            text: root.pal.cap("TRANSCRIPT")
                                            color: root.pal.mutedSoft
                                            font.family: root.pal.uiFont
                                            font.pixelSize: 12
                                            font.letterSpacing: 0
                                            font.weight: Font.Medium
                                        }
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            id: noteTitle; leftPadding: -opening.advanceWidth; TextMetrics { id: opening; font: noteTitle.font; text: /^["\u201c\u2018\u00ab]/.test(noteTitle.text) ? noteTitle.text.charAt(0) : "" }
                                            visible: !noteRow.editing
                                            Layout.fillWidth: true
                                            text: root.titleOf(noteRow.modelData)
                                            color: noteRow.modelData.done ? root.pal.muted : root.pal.text
                                            font.family: root.pal.uiFont
                                            font.pixelSize: root.pal.tBody
                                            font.strikeout: !!noteRow.modelData.done
                                            lineHeight: 1.1
                                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                            maximumLineCount: noteRow.expanded ? 100000 : 5
                                            elide: noteRow.expanded ? Text.ElideNone : Text.ElideRight
                                        }
                                        // Edit in place: the note's words become a writing box right here
                                        Rectangle {
                                            id: inlineEdit
                                            visible: noteRow.editing
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            Layout.preferredHeight: visible ? Math.max(64, Math.min(260, ied.contentHeight + 24)) + 30 : 0
                                            radius: root.pal.rMd
                                            color: root.pal.zen ? root.pal.field : Qt.alpha(root.pal.bg, 0.55)
                                            border.width: 1
                                            border.color: ied.activeFocus ? root.pal.accent : root.pal.lineSoft
                                            onVisibleChanged: if (visible) Qt.callLater(function () { ied.text = root.editText; ied.forceActiveFocus(); ied.cursorPosition = ied.text.length })
                                            Flickable {
                                                id: iedFlick
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                                height: parent.height - 12 - 36
                                                contentWidth: width
                                                contentHeight: ied.contentHeight
                                                clip: true
                                                RubberBand { pal: root.pal }
                                                function ensure() {
                                                    var r = ied.cursorRectangle
                                                    if (r.y < contentY) contentY = r.y
                                                    else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height
                                                }
                                                TextEdit {
                                                    id: ied
                                                    width: iedFlick.width
                                                    color: root.pal.text
                                                    selectionColor: Qt.alpha(root.pal.accent, 0.4)
                                                    font.family: root.pal.uiFont
                                                    font.pixelSize: root.pal.tBody
                                                    font.hintingPreference: Font.PreferNoHinting
                                                    wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                                    selectByMouse: true
                                                    onCursorRectangleChanged: iedFlick.ensure()
                                                    Keys.onPressed: e => {
                                                        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) { root.saveEdit(text); sin.forceActiveFocus(); e.accepted = true }
                                                        else if (e.key === Qt.Key_Escape) { root.cancelEdit(); sin.forceActiveFocus(); e.accepted = true }
                                                    }
                                                }
                                            }
                                            Row {
                                                anchors { right: parent.right; bottom: parent.bottom; rightMargin: 10; bottomMargin: 6 }
                                                spacing: 6
                                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    rightPadding: 6
                                                    text: "Enter saves   \u00b7   Shift+Enter new line   \u00b7   Esc cancels"
                                                    color: root.pal.mutedHi
                                                    font.family: root.pal.uiFont
                                                    font.pixelSize: 12
                                                }
                                                Repeater {
                                                    model: [ { k: "cancel", t: "Cancel" }, { k: "save", t: "Save" } ]
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: bt.implicitWidth + 20; height: 24; radius: 12
                                                        color: modelData.k === "save" ? Qt.alpha(root.pal.accent, bma.pressed ? 0.42 : (bma.containsMouse ? 0.30 : 0.20)) : (bma.pressed ? Qt.alpha(root.pal.accent, 0.22) : (bma.containsMouse ? Qt.alpha(root.pal.accent, 0.12) : "transparent"))
                                                        transform: PressShrink { pal: root.pal; area: bma }
                                                        Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                            id: bt
                                                            anchors.centerIn: parent
                                                            text: modelData.t
                                                            color: modelData.k === "save" ? root.pal.accent : root.pal.muted
                                                            font.family: root.pal.uiFont
                                                            font.pixelSize: 12
                                                            font.weight: Font.Medium
                                                        }
                                                        MouseArea {
                                                            id: bma
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: { if (modelData.k === "save") root.saveEdit(ied.text); else root.cancelEdit(); sin.forceActiveFocus() }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            visible: !noteRow.editing && (noteTitle.truncated || noteRow.expanded)
                                            text: noteRow.expanded ? "Show less" : "Show more"
                                            color: moreMa2.containsMouse ? root.pal.accent : root.pal.muted
                                            font.family: root.pal.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            transform: PressShrink { pal: root.pal; area: moreMa2 }
                                            Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                                            MouseArea {
                                                id: moreMa2
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: noteRow.expanded = !noteRow.expanded
                                            }
                                        }
                                        // when it was saved, and the task tags
                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                                height: 18
                                                verticalAlignment: Text.AlignVCenter
                                                text: root.whenOf(noteRow.modelData)
                                                color: root.pal.mutedHi
                                                font.family: root.pal.uiFont
                                                font.pixelSize: 12
                                            }
                                            NotePill { visible: !!noteRow.modelData.task; pal: root.pal; text: "Task" }
                                            Repeater {
                                                model: noteRow.modelData.tags || []
                                                delegate: NotePill {
                                                    required property string modelData
                                                    pal: root.pal
                                                    tone: root.pal.accent2
                                                    text: "#" + modelData
                                                }
                                            }
                                            NotePill {
                                                visible: !!noteRow.modelData.due
                                                pal: root.pal
                                                text: (root.isOverdue(noteRow.modelData) ? "Overdue  " : "Due  ") + root.dueText(noteRow.modelData.due)
                                                tone: noteRow.modelData.done ? root.pal.muted : root.isOverdue(noteRow.modelData) ? root.pal.bad : root.pal.accent
                                            }
                                            NotePill {
                                                visible: !!noteRow.modelData.later && !noteRow.modelData.done
                                                pal: root.pal
                                                text: "Later today" + (noteRow.modelData.nudges ? "  \u00b7  nudged " + noteRow.modelData.nudges + (noteRow.modelData.nudges === 1 ? " time" : " times") : "")
                                            }
                                        }
                                    }

                                    // image preview
                                    Rectangle {
                                        visible: !!noteRow.modelData.image
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        Layout.maximumWidth: 360
                                        Layout.preferredHeight: 140
                                        radius: root.pal.rSm
                                        clip: true
                                        color: Qt.alpha(root.pal.bg, 0.45)
                                        border.width: 1
                                        border.color: imgMa.containsMouse ? root.pal.accent : root.pal.zen ? "transparent" : root.pal.lineSoft
                                        transform: PressShrink { pal: root.pal; area: imgMa }
                                        Behavior on border.color { ColorAnimation { duration: root.pal.dFast } }
                                        Skeleton {
                                            anchors.fill: parent
                                            pal: root.pal
                                            loading: noteImg.status === Image.Loading
                                            radius: parent.radius
                                        }
                                        Image {
                                            id: noteImg
                                            anchors.fill: parent
                                            source: noteRow.modelData.image ? (noteRow.modelData.image.indexOf("://") >= 0 ? noteRow.modelData.image : "file://" + noteRow.modelData.image) : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            sourceSize.width: 500
                                        }
                                        MouseArea {
                                            id: imgMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (noteRow.modelData.image) Quickshell.execDetached(["xdg-open", noteRow.modelData.image])
                                            }
                                        }
                                    }

                                    // the model thinks this is a task (Settings > Notes > ask first)
                                    Flow {
                                        visible: !!noteRow.modelData.suggest
                                        Layout.fillWidth: true
                                        spacing: 8
                                        topPadding: 4
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            height: 26
                                            verticalAlignment: Text.AlignVCenter
                                            text: "Looks like a task" + (noteRow.modelData.suggest && noteRow.modelData.suggest.due ? ", due " + root.dueText(noteRow.modelData.suggest.due) : "")
                                            color: root.pal.muted
                                            font.family: root.pal.uiFont
                                            font.pixelSize: root.pal.tCap
                                        }
                                        ActionChip { pal: root.pal; label: "Make task"; implicitHeight: 26; on: true; onClicked: root.answerTask(noteRow.modelData.id, true) }
                                        ActionChip { pal: root.pal; label: "Keep as note"; implicitHeight: 26; onClicked: root.answerTask(noteRow.modelData.id, false) }
                                    }

                                    // ---- what the computer made of it, in one quiet panel under your own words ----
                                    Rectangle {
                                        visible: root.panelShown(noteRow.modelData)
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        implicitHeight: aiCol.implicitHeight + 22
                                        radius: root.pal.rSm
                                        color: root.pal.fill
                                        ColumnLayout {
                                            id: aiCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 12
                                            spacing: 12
                                            NoteSection {
                                                pal: root.pal
                                                label: root.aiThinking(noteRow.modelData) ? "AI" : root.aiLabel(noteRow.modelData)
                                                body: root.overviewText(noteRow.modelData)
                                                pulse: root.aiThinking(noteRow.modelData) && root.open
                                                italic: root.aiThinking(noteRow.modelData)
                                            }
                                            NoteSection {
                                                pal: root.pal
                                                label: "Summary"
                                                body: root.summaryText(noteRow.modelData) !== "" ? root.summaryText(noteRow.modelData) : root.summaryStatus(noteRow.modelData)
                                                italic: root.summaryText(noteRow.modelData) === ""
                                                pulse: root.summaryBusy(noteRow.modelData) && root.open
                                            }
                                            NoteSection {
                                                pal: root.pal
                                                label: "Picture description"
                                                body: root.descText(noteRow.modelData) !== "" ? root.descText(noteRow.modelData) : root.descLine(noteRow.modelData)
                                                italic: root.descText(noteRow.modelData) === ""
                                                pulse: root.descBusy(noteRow.modelData) && root.open
                                            }
                                            NoteSection {
                                                pal: root.pal
                                                label: "Text in picture"
                                                body: root.ocrText(noteRow.modelData) !== "" ? root.ocrText(noteRow.modelData) : (noteRow.modelData.image ? root.ocrLine(noteRow.modelData) : "")
                                                italic: root.ocrText(noteRow.modelData) === ""
                                                pulse: root.ocrBusy(noteRow.modelData) && root.open
                                                collapsedLines: root.ocrText(noteRow.modelData) !== "" ? 6 : 0
                                            }
                                        }
                                    }
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        visible: root.foundIn(noteRow.modelData) !== ""
                                        text: root.foundIn(noteRow.modelData)
                                        color: root.pal.accent
                                        font.family: root.pal.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }

                                    // Remind: when to send the notification
                                    ActionRow {
                                        visible: noteRow.picking
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        actions: noteRow.picking ? root.remindChoices().map(c => ({ text: c.t, s: c.s })) : []
                                        button: Component { ActionChip { pal: root.pal; label: parent.action.text; implicitHeight: 26 } }
                                        onPicked: i => { root.setDue(noteRow.modelData.id, actions[i].s); noteRow.picking = false }
                                    }

                                    // the AI and picture actions: only while "AI" is open (the main actions float at the top right of the note)
                                    ActionRow {
                                        pal: root.pal
                                        visible: noteRow.aiOpen
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        gap: 2
                                        button: actDel
                                        actions: [
                                                { k: "stt", t: root.sttBusy(noteRow.modelData) ? "Writing" : "To text", hide: !noteRow.modelData.audio },
                                                { k: "think", t: root.aiThinking(noteRow.modelData) ? "Thinking" : "Overview", hide: false },
                                                { k: "summary", t: root.summaryBusy(noteRow.modelData) ? "Writing" : (noteRow.modelData.summary && noteRow.modelData.summary.state === "done" ? "Summarise again" : "Summarise"), hide: false },
                                                { k: "describe", t: root.descBusy(noteRow.modelData) ? "Looking" : (noteRow.modelData.describe && noteRow.modelData.describe.state === "done" ? "Describe again" : "Describe"), hide: !noteRow.modelData.image || !root.vlmOn },
                                                { k: "ocr", t: root.ocrBusy(noteRow.modelData) ? "Reading" : "Read text", hide: !noteRow.modelData.image || root.ocrText(noteRow.modelData) !== "" },
                                                { k: "copyocr", t: noteRow.copiedOcr ? "Copied" : "Copy text", hide: root.ocrText(noteRow.modelData) === "" }
                                        ].filter(a => !a.hide)
                                    }
                                }

                            }

                            // the main actions: a small floating bar at the top right, only while the pointer is over the note (or AI / Remind is open)
                            Rectangle {
                                id: tools
                                z: 5
                                anchors { top: parent.top; right: parent.right; topMargin: 8; rightMargin: 10 }
                                height: 28
                                width: toolRow.implicitWidth + 8
                                radius: 14
                                color: Qt.alpha(root.pal.surfaceHi, 0.97)
                                border.width: 1
                                border.color: root.pal.lineSoft
                                opacity: noteRow.hot && !noteRow.editing ? 1 : 0
                                visible: opacity > 0.01
                                Behavior on opacity { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                Row {
                                    id: toolRow
                                    anchors.centerIn: parent
                                    Repeater {
                                        model: [
                                            { k: "edit", t: "Edit", hide: false },
                                            { k: "pin", t: noteRow.modelData.pinned ? "Unpin" : "Pin", hide: false },
                                            { k: "task", t: noteRow.modelData.task ? "Note" : "Task", hide: false },
                                            { k: "remind", t: noteRow.picking ? "Close" : "Remind", hide: !noteRow.modelData.task },
                                            { k: "copy", t: noteRow.copied ? "Copied" : "Copy", hide: false },
                                            { k: "del", t: "Delete", hide: false },
                                            { k: "ai", t: noteRow.aiOpen ? "AI  \u25B4" : "AI  \u25BE", hide: false }
                                        ]
                                        delegate: Loader {
                                            required property var modelData
                                            property var action: modelData
                                            visible: !action.hide
                                            sourceComponent: actDel
                                        }
                                    }
                                }
                            }

                            // one action button (used by the floating bar and by the AI row)
                            Component {
                                id: actDel
                                Item {
                                    id: actIt
                                    property var modelData: parent.action
                                    signal clicked()
                                    readonly property bool isBusy: (modelData.k === "stt" && root.sttBusy(noteRow.modelData))
                                        || (modelData.k === "think" && root.aiThinking(noteRow.modelData))
                                        || (modelData.k === "summary" && root.summaryBusy(noteRow.modelData))
                                        || (modelData.k === "describe" && root.descBusy(noteRow.modelData))
                                        || (modelData.k === "ocr" && root.ocrBusy(noteRow.modelData))
                                    visible: !modelData.hide
                                    implicitWidth: at.implicitWidth + 16
                                    implicitHeight: 26
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: 0
                                        radius: 13
                                        color: ama.pressed && !actIt.isBusy ? Qt.alpha(modelData.k === "del" ? root.pal.bad : root.pal.accent, 0.28) : (ama.containsMouse ? Qt.alpha(modelData.k === "del" ? root.pal.bad : root.pal.accent, 0.16) : "transparent")
                                        transform: PressShrink { pal: root.pal; area: ama; on: !actIt.isBusy }
                                        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                        BusySweep { pal: root.pal; active: actIt.isBusy; outerRadius: 13 }
                                        CheckDraw { anchors.centerIn: parent; pal: root.pal; color: root.pal.good; visible: actIt.modelData.t === "Copied" }
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                            id: at
                                            visible: actIt.modelData.t !== "Copied"
                                            anchors.centerIn: parent
                                            text: modelData.t || modelData.text || ""
                                            color: ama.containsMouse || actIt.isBusy || (modelData.k === "ai" && noteRow.aiOpen) ? (modelData.k === "del" ? root.pal.bad : root.pal.accent) : root.pal.muted
                                            font.family: root.pal.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                        MouseArea {
                                            id: ama
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: actIt.isBusy ? Qt.BusyCursor : Qt.PointingHandCursor
                                            onClicked: {
                                                var n = noteRow.modelData
                                                if (!modelData.k) actIt.clicked()
                                                else if (modelData.k === "edit") root.startEdit(n)
                                                else if (modelData.k === "pin") root.pinNote(n.id)
                                                else if (modelData.k === "del") root.delNote(n.id)
                                                else if (modelData.k === "task") root.toggleTask(n.id)
                                                else if (modelData.k === "stt") { if (!root.sttBusy(n)) root.transcribeNote(n.id) }
                                                else if (modelData.k === "think") { if (!root.aiThinking(n)) root.thinkNote(n.id) }
                                                else if (modelData.k === "summary") { if (!root.summaryBusy(n)) root.summaryNote(n.id) }
                                                else if (modelData.k === "describe") { if (!root.descBusy(n)) root.describeNote(n.id) }
                                                else if (modelData.k === "ocr") { if (!root.ocrBusy(n)) root.ocrNote(n.id) }
                                                else if (modelData.k === "copyocr") { Quickshell.execDetached(["wl-copy", root.ocrText(n)]); noteRow.copiedOcr = true; ocrCopyT.restart() }
                                                else if (modelData.k === "remind") noteRow.picking = !noteRow.picking
                                                else if (modelData.k === "ai") noteRow.aiOpen = !noteRow.aiOpen
                                                else {
                                                    Quickshell.execDetached(["wl-copy", n.text || ""])
                                                    noteRow.markCopied()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        }

                    }

                        SkeletonRows {
                            anchors.fill: parent
                            pal: root.pal
                            loading: !root.notesLoaded && fetchProc.running && root.notes.length === 0
                            count: 5
                            rowHeight: 62
                            spacing: 8
                        }

                        // empty state
                        Item {
                            anchors.fill: parent
                            visible: root.filteredNotes.length === 0 && (root.notesLoaded || !fetchProc.running)
                            Column {
                                anchors.centerIn: parent
                                spacing: 10
                                GlyphFade { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    glyph: String.fromCodePoint(root.search || root.filter !== "all" ? 0xF0349 : 0xF09A8)
                                    color: root.pal.mutedFaint
                                    font.family: root.pal.font
                                    font.pixelSize: 34
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.search || root.filter !== "all" ? "Nothing matches" : "No notes yet"
                                    color: root.pal.text
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tTitle
                                    font.weight: Font.Medium
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.search ? "Try a different search" : (root.filter !== "all" ? "Pick another filter above" : "Press Super + N to write the first one")
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap
                                }
                            }
                        }
                    }

                    // footer: one quiet line (Organise, Clear completed and New note are icons in the header now)
                    Hint {
                        pal: root.pal
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "Hover a note for its actions   \u00b7   From a terminal:  notes <text>"
                        color: root.pal.mutedHi
                        fontFamily: root.pal.uiFont
                        pixelSize: 12
                    }
                }
            }

            // the + of the list: write a note here, right under the list (Enter saves it and the box goes back in, Esc closes it)
            Glass {
                id: composer
                pal: root.pal
                visible: opacity > 0.01
                width: card.width
                height: 64
                anchors.horizontalCenter: card.horizontalCenter
                anchors.top: card.bottom
                anchors.topMargin: 12
                radius: root.pal.rXl
                opacityBody: root.pal.solid ? 1 : 0.92
                opacity: root.composing ? an.reveal : 0
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }
                onVisibleChanged: if (visible && root.composing) Qt.callLater(function () { cin.forceActiveFocus() })
                Rectangle {
                    anchors { fill: parent; margins: 12 }
                    radius: height / 2
                    color: root.pal.zen ? root.pal.field : Qt.alpha(root.pal.bg, 0.55)
                    border.width: root.pal.zen && !cin.activeFocus ? 0 : 1
                    border.color: cin.activeFocus ? root.pal.accent : root.pal.lineSoft
                    TextInput { font.hintingPreference: Font.PreferNoHinting;
                        id: cin
                        anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: root.pal.text
                        selectionColor: Qt.alpha(root.pal.accent, 0.4)
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tBody + 1
                        // saved: the box goes back in and the list has the keyboard again
                        Keys.onReturnPressed: { if (root.submitCompose(text)) { text = ""; root.composing = false; sin.forceActiveFocus() } }
                        Keys.onEnterPressed: { if (root.submitCompose(text)) { text = ""; root.composing = false; sin.forceActiveFocus() } }
                        Keys.onEscapePressed: { text = ""; root.editId = ""; root.composing = false; sin.forceActiveFocus() }
                        // Edit (or the + button) puts the note's words in the box
                        Connections {
                            target: root
                            function onEditSeedNChanged() { cin.text = root.editText; cin.forceActiveFocus(); cin.cursorPosition = cin.text.length }
                        }
                        Text { 
                            anchors.verticalCenter: parent.verticalCenter
                            visible: cin.text === ""
                            text: root.editId !== "" ? "Change the note, then Enter" : "A new note, then Enter"
                            color: root.pal.muted
                            font: cin.font
                        }
                    }
                }
            }
        }
    }
}
