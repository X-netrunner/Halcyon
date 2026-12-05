import QtQuick
import Quickshell
import Quickshell.Io

// "Agenda": what is coming up in your calendar (scripts/gcal.py, the calendar you connected in Settings), the next few days, each
// event with its time and the day under it:   19:30  Maths class / Today.
//   list | compact
WBase {
    id: root

    readonly property int most: Math.round(opt("max", 4))
    readonly property int days: Math.round(opt("days", 2))
    readonly property real wide: opt("width", 280)
    readonly property bool dayLine: opt("dayLine", true) === true
    property var events: []
    property string last: ""
    property real nowSec: Date.now() / 1000

    function dayName(ts) {
        var d = new Date(ts * 1000), t0 = new Date(); t0.setHours(0, 0, 0, 0)
        var n = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() - t0.getTime()) / 86400000)
        return n === 0 ? "Today" : n === 1 ? "Tomorrow" : Qt.formatDate(d, "dddd d MMM")
    }
    function when(e) { return e.allDay ? "All day" : Qt.formatTime(new Date(e.start * 1000), "hh:mm") }

    function refresh() { nowSec = Date.now() / 1000; if (!calProc.running) calProc.running = true }
    Timer { interval: 60000; repeat: true; running: root.live; triggeredOnStart: true; onTriggered: root.refresh() }
    Process {
        id: calProc
        command: ["python3", Quickshell.env("HOME") + "/.config/Halcyon/quickshell/island/scripts/gcal.py", "events"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text)
                    var now = Date.now() / 1000
                    var lim = new Date(); lim.setHours(23, 59, 59, 0)
                    var endSec = lim.getTime() / 1000 + (root.days - 1) * 86400
                    var done = data.done || []
                    var list = (data.events || []).filter(function (e) { return e.end > now && e.start <= endSec && done.indexOf(e.id) < 0 })
                                                  .sort(function (a, b) { return a.start - b.start })
                    var key = JSON.stringify(list)
                    if (key !== root.last) { root.last = key; root.events = list }
                } catch (e) { /* keep what is shown */ }
            }
        }
    }
    onDaysChanged: if (live) refresh()

    readonly property var shown: events.slice(0, most)
    implicitWidth: wide - 28
    implicitHeight: col.implicitHeight
    Column {
        id: col
        width: parent.width
        spacing: root.sz(root.style === "compact" ? 6 : 12)
        WLbl { b: root; text: "AGENDA"; color: root.dim; font.pixelSize: root.sz(10); font.letterSpacing: 1.6 }
        Rectangle { width: parent.width; height: 1; color: root.track }
        Repeater {
            model: root.shown
            delegate: Row {
                required property var modelData
                spacing: root.sz(14)
                WLbl {
                    b: root; width: root.sz(root.style === "compact" ? 52 : 56)
                    text: root.when(modelData); color: root.fg
                    font.pixelSize: root.sz(root.style === "compact" ? 12 : 13); font.weight: Font.DemiBold
                }
                Column {
                    width: col.width - root.sz(root.style === "compact" ? 66 : 70)
                    spacing: root.sz(1)
                    WLbl { b: root; width: parent.width; text: modelData.title || "(no title)"; font.pixelSize: root.sz(root.style === "compact" ? 12 : 13); elide: Text.ElideRight }
                    WLbl { b: root; visible: root.dayLine && root.style !== "compact"; text: root.dayName(modelData.start); color: root.dim; font.pixelSize: root.sz(10) }
                }
            }
        }
        WLbl {
            b: root; visible: root.events.length > root.most
            text: "+" + (root.events.length - root.most) + " more"; color: root.dim; font.pixelSize: root.sz(10)
        }
        WLbl {
            b: root; visible: root.events.length === 0; width: parent.width; wrapMode: Text.WordWrap
            text: (pal && pal.hideHints) ? "Nothing coming up" : "Nothing coming up. Connect a calendar in Settings > Calendar."
            color: root.dim; font.pixelSize: root.sz(11)
        }
    }
}
