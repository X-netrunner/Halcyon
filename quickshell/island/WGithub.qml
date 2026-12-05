import QtQuick
import Quickshell
import Quickshell.Io

// "GitHub activity": your public contribution graph, the year's total, your longest streak and the repository / star / follower
// counts (scripts/github-stats.py: public data only, no sign-in, cached for 30 minutes, so it also shows with no network).
//   grid (graph + numbers) | graph (graph only) | numbers
WBase {
    id: root

    readonly property string user: String(opt("user", "")).trim()
    readonly property int weeks: Math.round(opt("weeks", 16))
    readonly property bool counts: opt("counts", true) === true
    readonly property real cell: opt("cell", 10)
    property var data: null
    property string err: ""

    function refresh() { if (user !== "" && !proc.running) proc.running = true }
    onUserChanged: { data = null; err = ""; if (live) { proc.running = false; refresh() } }
    Timer { interval: 600000; repeat: true; running: root.live && root.user !== ""; triggeredOnStart: true; onTriggered: root.refresh() }
    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/github-stats.py", root.user]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    if (d.error) { if (!root.data) root.err = d.error; return }
                    root.err = ""; root.data = d
                } catch (e) { /* keep what is shown */ }
            }
        }
    }

    readonly property var cols: {
        if (!data || !data.weeks) return []
        var w = data.weeks
        return w.slice(Math.max(0, w.length - weeks))
    }
    function shade(lv) {
        if (lv < 0) return "transparent"
        if (lv === 0) return Qt.alpha(root.fg, 0.10)
        return Qt.alpha(root.accent, 0.28 + 0.18 * lv)
    }
    function fmt(n) { return n === null || n === undefined ? "" : String(n) }

    readonly property real gap: Math.max(2, Math.round(cell / 4))
    readonly property real gridW: cols.length * (cell + gap) - gap
    readonly property real gridH: 7 * (cell + gap) - gap
    readonly property bool showGraph: style !== "numbers"
    readonly property bool showNumbers: style !== "graph"
    implicitWidth: showGraph ? gridW + (showNumbers ? sz(120) : 0) : sz(150)
    implicitHeight: Math.max(showGraph ? gridH : 0, showNumbers ? nums.implicitHeight : 0) + hdr.height + sz(10)

    Row {
        id: hdr
        spacing: root.sz(8)
        WLbl { b: root; text: "GITHUB"; color: root.dim; font.pixelSize: root.sz(10); font.letterSpacing: 1.6 }
        WLbl { b: root; text: root.user !== "" ? "@" + root.user : ""; color: root.dim; font.pixelSize: root.sz(10) }
        WLbl { b: root; visible: !!(root.data && root.data.stale); text: "offline"; color: root.dim; font.pixelSize: root.sz(10); font.italic: true }
    }
    Item {
        y: hdr.height + root.sz(10)
        width: parent.width; height: parent.height - y
        Row {
            spacing: root.sz(14)
            visible: root.data !== null
            Grid {
                visible: root.showGraph
                rows: 7; flow: Grid.TopToBottom
                rowSpacing: root.gap; columnSpacing: root.gap
                Repeater {
                    model: root.cols.length * 7
                    delegate: Rectangle {
                        required property int index
                        readonly property int lv: { var c = root.cols[Math.floor(index / 7)]; return c ? c[index % 7] : -1 }
                        width: root.cell; height: root.cell; radius: Math.max(2, root.cell / 4)
                        color: root.shade(lv)
                    }
                }
            }
            Column {
                id: nums
                visible: root.showNumbers
                spacing: root.sz(4)
                Row {
                    spacing: root.sz(6)
                    WLbl { b: root; text: root.data ? Number(root.data.total).toLocaleString(Qt.locale(), "f", 0) : ""; font.pixelSize: root.sz(26); font.weight: Font.Bold }
                    WLbl { b: root; topPadding: root.sz(14); text: "contrib. / yr"; color: root.dim; font.pixelSize: root.sz(10) }
                }
                WLbl { b: root; visible: !!(root.data && root.data.longest > 0); text: "Record: " + (root.data ? root.data.longest : 0) + " days"; color: root.dim; font.pixelSize: root.sz(11) }
                WLbl { b: root; visible: !!(root.data && root.data.current > 0); text: "Streak: " + (root.data ? root.data.current : 0) + " days"; color: root.accent; font.pixelSize: root.sz(11) }
                Repeater {
                    model: root.counts && root.data ? [[root.data.repos, "repos"], [root.data.stars, "stars"], [root.data.followers, "followers"]] : []
                    delegate: Row {
                        required property var modelData
                        visible: modelData[0] !== null && modelData[0] !== undefined
                        spacing: root.sz(6)
                        WLbl { b: root; text: root.fmt(modelData[0]); font.pixelSize: root.sz(13); font.weight: Font.DemiBold }
                        WLbl { b: root; text: modelData[1]; color: root.dim; font.pixelSize: root.sz(11) }
                    }
                }
            }
        }
        WLbl {
            b: root; visible: root.data === null; width: parent.width; wrapMode: Text.WordWrap
            text: root.user === "" ? "Open this widget in the Widget builder and type your GitHub name." : (root.err !== "" ? "Could not reach GitHub: " + root.err : "Loading ...")
            color: root.dim; font.pixelSize: root.sz(11)
        }
    }
}
