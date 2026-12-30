import QtQuick
import Quickshell
import Quickshell.Io

// "GitHub activity": your public contribution graph, the year's total, your streaks and the repository / star / follower counts
// (scripts/github-stats.py: public data only, no sign-in, cached for 30 minutes, so it also shows with no network).
//   card (total, graph and numbers one under the other) | grid (graph beside the numbers) | graph (graph only) | numbers
//
// Layout: every size is planned from the options (square size, weeks, text size), never from what has been loaded, so the box keeps
// its size while the numbers arrive. Each part has a fixed place and an exact width, so the edges line up and nothing leaks out.
WBase {
    id: root

    readonly property string user: String(opt("user", "")).trim()
    readonly property int weeks: Math.max(8, Math.min(53, Math.round(opt("weeks", 20))))
    readonly property bool counts: opt("counts", true) === true
    readonly property bool showMonths: opt("months", true) === true
    readonly property real cell: opt("cell", 10)
    // (called `gh`, not `data`: every Item already has a default property named `data` that holds its children, and a property of the same
    // name here took the place of it, so the widget's own Row / Item bodies were never put inside it)
    property var gh: null
    property string err: ""

    function refresh() { if (user !== "" && !proc.running) proc.running = true }
    onUserChanged: { gh = null; err = ""; if (live) { proc.running = false; refresh() } }
    Timer { interval: 600000; repeat: true; running: root.live && root.user !== ""; triggeredOnStart: true; onTriggered: root.refresh() }
    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/github-stats.py", root.user]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    if (d.error) { if (!root.gh) root.err = d.error; return }
                    root.err = ""; root.gh = d
                } catch (e) { /* keep what is shown */ }
            }
        }
    }

    // ---- the data
    readonly property var cols: {
        if (!gh || !gh.weeks) return []
        var w = gh.weeks
        return w.slice(Math.max(0, w.length - weeks))
    }
    // the date of the last square (names the months): the script says it; an older cache does not, then the day it was fetched
    readonly property var lastDay: {
        if (gh && gh.last) {
            var p = String(gh.last).split("-")
            if (p.length === 3) return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]))
        }
        return gh && gh.fetched ? new Date(gh.fetched * 1000) : new Date()
    }
    function has(v) { return v !== null && v !== undefined }
    function fmtN(n) {
        if (!has(n)) return ""
        n = Number(n)
        return n >= 10000 ? (Math.round(n / 100) / 10) + "k" : n.toLocaleString(Qt.locale(), "f", 0)
    }
    readonly property string totalText: gh ? fmtN(gh.total) : ""
    // the numbers, as lines: s = the short name (under a number), l = the long name (in a list), u = a number of days
    readonly property var stats: {
        var t = []
        if (!gh) return t
        t.push({ s: "Streak", l: "Current streak", v: String(gh.current || 0), u: true, hot: (gh.current || 0) > 0 })
        t.push({ s: "Best", l: "Best streak", v: String(gh.longest || 0), u: true, hot: false })
        if (counts) {
            if (has(gh.repos)) t.push({ s: "Repos", l: "Repositories", v: fmtN(gh.repos), u: false, hot: false })
            if (has(gh.stars)) t.push({ s: "Stars", l: "Stars earned", v: fmtN(gh.stars), u: false, hot: false })
            if (has(gh.followers)) t.push({ s: "Followers", l: "Followers", v: fmtN(gh.followers), u: false, hot: false })
        }
        return t
    }

    // ---- the planned size
    readonly property bool isCard: style === "card"
    readonly property bool isSide: style === "grid"
    readonly property bool isGraph: style === "graph"
    readonly property bool isNums: style === "numbers"
    readonly property real cs: Math.max(5, Math.round(cell * fs))               // a square
    readonly property real gp: Math.max(2, Math.round(cs / 4))                  // the gap between squares
    readonly property real labW: sz(24)                                         // the Mon / Wed / Fri column
    readonly property real monthH: showMonths ? sz(16) : 0
    readonly property real graphW: labW + weeks * (cs + gp) - gp
    readonly property real graphH: monthH + 7 * (cs + gp) - gp
    readonly property real hdrH: sz(18)
    readonly property real sec: sz(12)                                          // between the header and the body, and between the parts of it
    readonly property real gapA: sz(8)                                          // between the total and what is under it
    readonly property real heroH: sz(36)
    readonly property real tileH: sz(34)
    readonly property real rowH: sz(16)
    readonly property real sideW: sz(128)
    readonly property int planRows: counts ? 5 : 2
    readonly property real sideStatsH: sz(46) + gapA + Math.min(4, planRows) * rowH
    readonly property real numsH: heroH + gapA + planRows * rowH
    readonly property real contentW: isCard ? Math.max(graphW, planRows * sz(54))
                                     : (isSide ? graphW + sz(22) + sideW : (isGraph ? Math.max(graphW, sz(170)) : sz(236)))
    readonly property real bodyH: isCard ? heroH + gapA + graphH + sec + tileH
                                  : (isSide ? Math.max(graphH, sideStatsH) : (isGraph ? graphH : numsH))
    implicitWidth: contentW
    implicitHeight: hdrH + sec + bodyH

    // ---- the header: the mark and the name on the left, "offline" on the right when the numbers are the last ones it could get
    Item {
        id: hdr
        width: root.contentW; height: root.hdrH
        WIco { id: mark; b: root; text: root.glyph(0xF02A4); font.pixelSize: root.fz(15); anchors.verticalCenter: parent.verticalCenter }
        WLbl {
            b: root
            anchors.left: mark.right; anchors.leftMargin: root.sz(7); anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, hdr.width - mark.width - root.sz(7) - (stale.visible ? stale.implicitWidth + root.sz(8) : 0))
            elide: Text.ElideRight
            text: root.user !== "" ? "@" + root.user : "GitHub"
            font.pixelSize: root.fz(12); font.weight: Font.Medium
        }
        WLbl {
            id: stale
            b: root
            visible: !!(root.gh && root.gh.stale)
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            text: "offline"; color: root.dim; font.pixelSize: root.fz(10); font.italic: true
        }
    }

    // ---- nothing to show yet
    Loader {
        y: root.hdrH + root.sec + root.sz(20)
        active: !!root.pal && root.gh === null && root.user !== "" && root.err === ""
        sourceComponent: SkeletonRows { pal: root.pal; width: root.contentW; rowHeight: root.sz(12); rowRadius: root.sz(6) }
    }
    WLbl {
        visible: root.gh === null
        y: root.hdrH + root.sec
        width: root.contentW
        wrapMode: Text.WordWrap
        lineHeight: 1.25
        text: root.user === "" ? "Open this widget in the Widget builder and type your GitHub name."
                              : (root.err !== "" ? "Could not reach GitHub: " + root.err : "Loading ...")
        color: root.dim; font.pixelSize: root.fz(11)
    }

    // ---- the body
    Loader {
        y: root.hdrH + root.sec
        width: root.contentW; height: root.bodyH
        visible: root.gh !== null
        sourceComponent: root.isCard ? cardC : (root.isSide ? sideC : (root.isGraph ? graphC : numsC))
    }

    // total, graph, then the numbers in equal columns
    Component {
        id: cardC
        Item {
            Item {
                id: hero
                width: parent.width; height: root.heroH
                WLbl { id: heroN; b: root; text: root.totalText; font.pixelSize: root.fz(30); font.weight: Font.DemiBold }
                WLbl {
                    b: root
                    x: heroN.implicitWidth + root.sz(8)
                    anchors.baseline: heroN.baseline
                    width: Math.max(0, hero.width - x)
                    elide: Text.ElideRight
                    text: "contributions in the last year"; color: root.dim; font.pixelSize: root.fz(11)
                }
            }
            WGhGraph {
                b: root; cols: root.cols; last: root.lastDay; cs: root.cs; gap: root.gp; months: root.showMonths; fillW: root.contentW
                y: root.heroH + root.gapA
            }
            Row {
                id: tiles
                y: root.heroH + root.gapA + root.graphH + root.sec
                width: parent.width; height: root.tileH
                Repeater {
                    model: root.stats
                    delegate: Item {
                        required property var modelData
                        width: tiles.width / Math.max(1, root.stats.length); height: root.tileH
                        WLbl {
                            id: tv
                            b: root
                            width: parent.width - root.sz(4); elide: Text.ElideRight
                            text: modelData.v + (modelData.u ? "d" : "")
                            color: modelData.hot ? root.accent : root.fg
                            font.pixelSize: root.fz(15); font.weight: Font.DemiBold
                        }
                        WLbl {
                            b: root
                            y: tv.implicitHeight + root.sz(1)
                            width: parent.width - root.sz(4); elide: Text.ElideRight
                            text: modelData.s; color: root.dim; font.pixelSize: root.fz(9); font.letterSpacing: 0.4
                        }
                    }
                }
            }
        }
    }

    // the graph on the left, the total and the numbers in a column on the right, both centred on the same height
    Component {
        id: sideC
        Item {
            WGhGraph {
                b: root; cols: root.cols; last: root.lastDay; cs: root.cs; gap: root.gp; months: root.showMonths; fillW: root.graphW
                y: Math.round((parent.height - height) / 2)
            }
            Item {
                x: root.graphW + root.sz(22); width: root.sideW; height: root.sideStatsH
                y: Math.round((parent.height - height) / 2)
                WLbl { id: sTotal; b: root; text: root.totalText; font.pixelSize: root.fz(26); font.weight: Font.DemiBold }
                WLbl {
                    b: root
                    y: sTotal.implicitHeight; width: parent.width; elide: Text.ElideRight
                    text: "contributions in the last year"; color: root.dim; font.pixelSize: root.fz(12)
                }
                WGhRows {
                    b: root; rows: root.stats.slice(0, 4); rowH: root.rowH
                    y: root.sz(46) + root.gapA; width: parent.width
                }
            }
        }
    }

    Component {
        id: graphC
        Item {
            WGhGraph {
                b: root; cols: root.cols; last: root.lastDay; cs: root.cs; gap: root.gp; months: root.showMonths; fillW: root.contentW
            }
        }
    }

    Component {
        id: numsC
        Item {
            Item {
                id: nHero
                width: parent.width; height: root.heroH
                WLbl { id: nTotal; b: root; text: root.totalText; font.pixelSize: root.fz(30); font.weight: Font.DemiBold }
                WLbl {
                    b: root
                    x: nTotal.implicitWidth + root.sz(8)
                    anchors.baseline: nTotal.baseline
                    width: Math.max(0, nHero.width - x)
                    elide: Text.ElideRight
                    text: "contributions in the last year"; color: root.dim; font.pixelSize: root.fz(11)
                }
            }
            WGhRows { b: root; rows: root.stats; rowH: root.rowH; y: root.heroH + root.gapA; width: parent.width }
        }
    }
}
