import QtQuick

// The contribution graph of the GitHub widget: month names on top, Mon / Wed / Fri on the left, one rounded square per day.
// Everything sits on whole pixels (the square size and the gap are integers), so the squares are even and sharp.
//   cols    [[level x7], ...] oldest first, Sunday on top; -1 = a day that does not exist (after today)
//   last    the date of the last day the data covers (it names the months)
//   fillW   > 0: the whole graph is exactly this wide (the squares grow a little if the planned width is wider than their own)
Item {
    id: g
    property var b: null                 // the WBase body (WGithub) that gives the colours, the font and the text size
    property var cols: []
    property var last: new Date()
    property real cs: 10                 // square size
    property real gap: 3
    property bool months: true
    property real fillW: 0

    readonly property int n: Math.max(1, cols.length)
    readonly property real labW: b ? b.sz(24) : 24
    readonly property real cell: fillW > 0 ? Math.max(cs, Math.floor((fillW - labW + gap) / n - gap + 0.001)) : cs
    readonly property real pitch: cell + gap
    readonly property real monthH: months ? (b ? b.sz(16) : 16) : 0
    readonly property real gridW: n * pitch - gap
    readonly property real gridH: 7 * pitch - gap
    implicitWidth: labW + gridW
    implicitHeight: monthH + gridH

    function shade(lv) {
        if (!b) return "transparent"
        if (lv <= 0) return Qt.alpha(b.fg, 0.09)
        return Qt.alpha(b.accent, [0.30, 0.52, 0.76, 1.0][Math.min(4, lv) - 1])
    }

    // where a month name goes: the column where the month changes. A name that has the next one right behind it (under 3 columns) or
    // would run past the right edge of the graph is left out, so nothing touches or leaks.
    readonly property var marks: {
        var out = []
        if (!months || cols.length === 0 || !last) return out
        var nn = cols.length
        var sun = new Date(last.getFullYear(), last.getMonth(), last.getDate() - last.getDay())     // the Sunday that starts the last column
        var ch = [], prev = -1
        for (var i = 0; i < nn; i++) {
            var d = new Date(sun.getFullYear(), sun.getMonth(), sun.getDate() - (nn - 1 - i) * 7)
            if (d.getMonth() !== prev) { ch.push({ c: i, t: Qt.formatDate(d, "MMM") }); prev = d.getMonth() }
        }
        for (var k = 0; k < ch.length; k++) {
            if (k < ch.length - 1 && ch[k + 1].c - ch[k].c < 3) continue
            if (nn - ch[k].c < 3) continue
            out.push(ch[k])
        }
        return out
    }

    Repeater {
        model: g.marks
        delegate: WLbl {
            required property var modelData
            b: g.b
            x: g.labW + modelData.c * g.pitch
            y: 0
            text: modelData.t
            color: g.b ? g.b.dim : "#9496a8"
            font.pixelSize: g.b ? g.b.sz(9) : 9
            font.letterSpacing: 0.3
        }
    }
    Repeater {
        model: [[1, "Mon"], [3, "Wed"], [5, "Fri"]]
        delegate: WLbl {
            required property var modelData
            b: g.b
            x: 0
            y: g.monthH + modelData[0] * g.pitch + (g.cell - implicitHeight) / 2
            text: modelData[1]
            color: g.b ? g.b.dim : "#9496a8"
            font.pixelSize: g.b ? g.b.sz(9) : 9
            font.letterSpacing: 0.3
        }
    }
    Repeater {
        model: g.cols.length * 7
        delegate: Rectangle {
            required property int index
            readonly property int lv: { var c = g.cols[Math.floor(index / 7)]; return c ? c[index % 7] : -1 }
            visible: lv >= 0
            x: g.labW + Math.floor(index / 7) * g.pitch
            y: g.monthH + (index % 7) * g.pitch
            width: g.cell; height: g.cell
            radius: Math.max(1.5, g.cell * 0.24)
            color: g.shade(lv)
        }
    }
}
