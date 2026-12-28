import QtQuick
import QtQuick.Shapes

// The battery as a small horizontal drawing: a softly rounded outline, a rounded fill that shows the level, a tiny nub on the right and,
// while it charges, a thin bolt over the middle. No icon font: it stays sharp at every size and the level moves smoothly.
//   level     0..100        charging   draws the bolt
//   tint      the outline (and the fill, unless fillColor is set)      fillColor  the fill's colour (green charging, red low)
//   boltColor the bolt          size  the icon size of the bar (the body is a little under 1.7x as wide as that)
Item {
    id: b
    property real level: 0
    property bool charging: false
    property color tint: "white"
    property color fillColor: tint
    property color boltColor: "white"
    property real size: 14
    property bool solid: false            // a filled capsule (no outline): the empty part is a faint version of the same shape

    readonly property real bh: Math.max(10, Math.round(size * 0.78 / 2) * 2)    // body height (even: both edges land on whole pixels)
    readonly property real bw: Math.round(bh * 1.95)                          // body width
    readonly property real ring: 1.4                                          // outline thickness
    readonly property real gap: 1.6                                           // air between the outline and the fill
    readonly property real nubW: 2
    readonly property real nubGap: 1.5
    readonly property real pct: Math.max(0, Math.min(100, Number(level))) / 100

    implicitWidth: bw + nubGap + nubW
    implicitHeight: bh
    width: implicitWidth
    height: implicitHeight

    // outline
    Rectangle {
        id: body
        width: b.bw
        height: b.bh
        radius: b.bh * 0.34
        antialiasing: true
        color: b.solid ? Qt.alpha(b.tint, 0.3) : "transparent"
        border.width: b.solid ? 0 : b.ring
        border.color: Qt.alpha(b.tint, 0.62)
    }
    // nub
    Rectangle {
        x: b.bw + b.nubGap
        y: Math.round((b.bh - height) / 2)
        width: b.nubW
        height: Math.round(b.bh * 0.38)
        radius: width / 2
        antialiasing: true
        color: Qt.alpha(b.tint, 0.62)
    }
    // fill
    Rectangle {
        readonly property real inset: b.solid ? 0 : b.ring + b.gap
        x: inset
        y: inset
        height: b.bh - inset * 2
        width: b.pct > 0 ? Math.max(height, (b.bw - inset * 2) * b.pct) : 0
        radius: Math.max(1, body.radius - inset + 0.6)
        antialiasing: true
        color: b.fillColor
        visible: width > 0
        Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Behavior on color { ColorAnimation { duration: 300 } }
    }
    // bolt (a 10 x 14 shape, scaled to about 60 % of the body's height)
    Shape {
        id: bolt
        readonly property real k: (b.bh * 0.62) / 14
        width: 10 * k
        height: 14 * k
        x: Math.round((b.bw - width) / 2)
        y: Math.round((b.bh - height) / 2)
        visible: b.charging
        opacity: b.charging ? 1 : 0
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: b.boltColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 6.2 * bolt.k; startY: 0
            PathLine { x: 0; y: 8.2 * bolt.k }
            PathLine { x: 4.4 * bolt.k; y: 8.2 * bolt.k }
            PathLine { x: 3.6 * bolt.k; y: 14 * bolt.k }
            PathLine { x: 10 * bolt.k; y: 5.6 * bolt.k }
            PathLine { x: 5.6 * bolt.k; y: 5.6 * bolt.k }
            PathLine { x: 6.2 * bolt.k; y: 0 }
        }
    }
}
