import QtQuick
import QtQuick.Shapes

// Wi-Fi as a filled fan: a wedge and two bands around it, lit from the inside out with the signal. Drawn, so it needs no icon font.
Item {
    id: w
    property color tint: "white"
    property bool on: true
    property real signal: 100          // 0..100 (0 while connected = no reading: all lit)
    property real size: 14
    readonly property int lit: !on ? 0 : (signal <= 0 || signal > 66) ? 3 : (signal > 33 ? 2 : 1)
    readonly property real rad: size                                  // the outer radius
    width: Math.ceil(rad * 1.42)
    height: Math.ceil(rad * 1.0)
    implicitWidth: width
    implicitHeight: height

    component Band: Shape {
        id: band
        property real r0: 0
        property real r1: 1
        property bool glow: true
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true
        // 45 degrees each side of straight up, around the bottom middle
        readonly property real cx: width / 2
        readonly property real cy: height
        readonly property real k: 0.7071
        ShapePath {
            fillColor: band.glow ? w.tint : Qt.alpha(w.tint, 0.28)
            strokeColor: "transparent"
            strokeWidth: 0
            startX: band.cx - band.r1 * band.k; startY: band.cy - band.r1 * band.k
            PathArc { x: band.cx + band.r1 * band.k; y: band.cy - band.r1 * band.k; radiusX: band.r1; radiusY: band.r1 }
            PathLine { x: band.cx + band.r0 * band.k; y: band.cy - band.r0 * band.k }
            PathArc { x: band.cx - band.r0 * band.k; y: band.cy - band.r0 * band.k; radiusX: Math.max(0.1, band.r0); radiusY: Math.max(0.1, band.r0); direction: PathArc.Counterclockwise }
            PathLine { x: band.cx - band.r1 * band.k; y: band.cy - band.r1 * band.k }
        }
    }
    Band { r0: 0; r1: w.rad * 0.34; glow: w.lit >= 1 }
    Band { r0: w.rad * 0.47; r1: w.rad * 0.67; glow: w.lit >= 2 }
    Band { r0: w.rad * 0.80; r1: w.rad; glow: w.lit >= 3 }
}
