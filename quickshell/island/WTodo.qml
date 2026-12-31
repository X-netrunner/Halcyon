import QtQuick
import Quickshell
import Quickshell.Io

// "To-do list": your open tasks from the notes (scripts/halcyon-notes.py; a note with a job / a reminder is a task). The ring in front
// of a line is the tick box: a click marks it done (done ones stay a moment, crossed out, if you ask for them; a click on the
// filled ring takes the tick back). Super + N adds more.
//   list | cards
WBase {
    id: root

    readonly property int most: Math.round(opt("max", 5))
    readonly property real wide: opt("width", 280)
    readonly property string source: opt("source", "tasks")
    readonly property bool finished: opt("finished", true) === true
    readonly property string heading: String(opt("title", "To do"))
    property var notes: []
    property string last: ""
    property real nowMs: Date.now()

    function takeNotes(text) {
        if (text === root.last) return
        try {
            var all = text.trim() === "" ? [] : JSON.parse(text)
            if (!Array.isArray(all)) return
            root.notes = all
            root.last = text
        } catch (e) { /* a save half written: keep the list */ }
    }
    function refresh() { nowMs = Date.now(); file.reload() }
    Timer { interval: 15000; repeat: true; running: root.live; triggeredOnStart: true; onTriggered: root.refresh() }
    FileView {
        id: file
        path: root.live ? Quickshell.env("HOME") + "/.local/state/island/notes.json" : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.takeNotes(text())
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) root.takeNotes("[]") }
    }
    function line(n) {
        var t = String(n.text || "").replace(/\s+/g, " ").trim()
        return t.length > 90 ? t.substring(0, 89).replace(/[\s,;:.\-]+$/, "") + "\u2026" : t
    }
    readonly property var lines: {
        var open = [], done = []
        for (var i = 0; i < notes.length; i++) {
            var n = notes[i]
            if (root.source === "tasks" && !n.task) continue
            if (n.done) done.push(n)
            else open.push(n)
        }
        open.sort(function (a, b) {
            var ao = a.task && a.due && !a.reminded && a.due * 1000 < nowMs, bo = b.task && b.due && !b.reminded && b.due * 1000 < nowMs
            if (ao !== bo) return ao ? -1 : 1
            return (a.due || 9e12) - (b.due || 9e12)
        })
        var out = open.concat(root.finished ? done.slice(-2) : []).slice(0, root.most)
        return out.map(function (n) { return { id: n.id || "", t: root.line(n), done: !!n.done, overdue: !!(n.task && n.due && !n.done && !n.reminded && n.due * 1000 < root.nowMs) } })
    }
    readonly property int openCount: { var c = 0; for (var i = 0; i < notes.length; i++) if (!notes[i].done && (root.source !== "tasks" || notes[i].task)) c++; return c }

    implicitWidth: wide - 28
    implicitHeight: col.implicitHeight
    Column {
        id: col
        width: parent.width
        spacing: root.sz(root.style === "cards" ? 8 : 10)
        Row {
            width: parent.width
            WLbl { b: root; width: parent.width - cnt.implicitWidth; text: root.heading.toUpperCase(); color: root.dim; font.pixelSize: root.fz(12); font.letterSpacing: 1.6; elide: Text.ElideRight }
            WLbl { id: cnt; b: root; text: root.openCount > 0 ? String(root.openCount) : ""; color: root.accent; font.pixelSize: root.fz(12) }
        }
        Rectangle { width: parent.width; height: 1; color: root.track }
        Repeater {
            model: root.lines
            delegate: Rectangle {
                required property var modelData
                width: col.width
                height: ln.implicitHeight + (root.style === "cards" ? root.sz(14) : root.sz(2))
                radius: root.sz(10)
                color: root.style === "cards" ? Qt.alpha(root.fg, 0.07) : "transparent"
                Item {
                    id: ring
                    x: root.style === "cards" ? root.sz(10) : 0
                    width: root.sz(14); height: parent.height
                    Rectangle {
                        anchors.centerIn: parent
                        width: root.sz(10); height: width; radius: width / 2
                        color: modelData.done ? root.accent : (ma.containsMouse ? Qt.alpha(root.accent, 0.5) : "transparent")
                        border.width: 1.5
                        border.color: modelData.overdue ? "#ff6b6b" : root.accent
                    }
                    transform: PressShrink { pal: root.pal; area: ma }
                    MouseArea {
                        id: ma
                        anchors.fill: parent; anchors.margins: -root.sz(3)
                        hoverEnabled: true
                        enabled: modelData.id !== "" && !root.editing && !!root.env
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: { Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-notes.py", "done", modelData.id]); root.last = ""; doneT.restart() }
                    }
                }
                WLbl {
                    id: ln; b: root
                    x: ring.x + ring.width + root.sz(8)
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - (root.style === "cards" ? root.sz(10) : 0)
                    text: modelData.t
                    color: modelData.done ? root.dim : (modelData.overdue ? Qt.tint(root.fg, Qt.alpha("#ff6b6b", 0.35)) : root.fg)
                    font.pixelSize: root.fz(13); font.strikeout: modelData.done
                    elide: Text.ElideRight
                }
            }
        }
        WLbl {
            b: root; visible: root.lines.length === 0; width: parent.width; wrapMode: Text.WordWrap
            text: (pal && pal.hideHints) ? "All done" : "All done. Super + N adds a task."
            color: root.dim; font.pixelSize: root.fz(12)
        }
    }
    Timer { id: doneT; interval: 350; onTriggered: root.refresh() }       // the script needs a moment to save
}
