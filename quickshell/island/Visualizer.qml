import QtQuick

// Symmetric visualizer: mirrored left/right (lows in the middle),
// every bar grows up and down from the centre line.
// It always takes the same room, playing or not: while nothing plays the bars rest as a row of small dots,
// so the bar never changes width (and nothing shifts) when the music starts or stops.
// `extra` makes it longer (the bar builder pulls its end): the extra length is filled with MORE bars, and what is left over
// (less than one more pair of bars) widens the spread between them, so the whole length is used and nothing is empty padding.
Item {
    id: root
    property var pal
    property color tint: pal.accent      // the colour of the bars (the bar passes its accent)
    property var values: []
    property bool active: false      // something is playing: the bars move, otherwise they rest as dots
    property real extra: 0           // px of extra length along the visualizer (0 = its natural size)

    readonly property int n0: 6                       // bars per half at the natural size
    readonly property int barW: 3
    readonly property int gap0: 2
    readonly property int maxH: 18
    readonly property int maxN: 48
    readonly property real pairW: 2 * (barW + gap0)   // what one more bar on each half adds
    readonly property real ext: Math.max(0, Number(extra) || 0)
    // more bars while a whole pair fits, never more than maxN per half
    readonly property int addBars: Math.min(maxN - n0, Math.floor(ext / pairW))
    readonly property int n: n0 + addBars
    readonly property real baseW: 2 * n0 * barW + (2 * n0 - 1) * gap0 + 12
    // the rest (and everything past maxN) goes into the spread
    readonly property real gap: gap0 + Math.max(0, ext - addBars * pairW) / (2 * n - 1)

    implicitWidth: baseW + ext
    implicitHeight: maxH
    clip: true

    // the level of bar `src` of one half (0 = the middle, n - 1 = the outer end). At the natural size it is the sample itself; longer,
    // the six samples are spread over all the bars and blended in between, so the shape stays the same, only smoother.
    function levelAt(src) {
        var v = root.values
        if (!v || v.length === 0) return 0
        var m = Math.min(v.length, root.n0)
        if (root.n <= root.n0 || m < 2) { var x0 = v[src]; return x0 === undefined ? 0 : x0 }
        var pos = src * (m - 1) / (root.n - 1)
        var i0 = Math.floor(pos), i1 = Math.min(m - 1, i0 + 1), f = pos - i0
        var a = v[i0] === undefined ? 0 : v[i0], b = v[i1] === undefined ? 0 : v[i1]
        return a + (b - a) * f
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter      // centred in its room, so "halfway between" really is halfway
        spacing: root.gap

        Repeater {
            model: root.n * 2
            delegate: Item {
                id: bar
                required property int index
                width: root.barW
                height: root.maxH
                readonly property int src: index < root.n ? root.n - 1 - index : index - root.n
                readonly property real v: {
                    if (!root.active) return 0
                    return Math.min(1, Math.max(0, root.levelAt(src) / 100))
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Math.max(3, bar.v * root.maxH)     // 3 x 3 = a dot
                    radius: width / 2
                    color: Qt.alpha(root.tint, root.active ? 0.5 + 0.5 * bar.v : 0.35)
                    Behavior on height { NumberAnimation { duration: 80; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                }
            }
        }
    }
}
