import QtQuick
import QtQuick.Shapes

// A small four-point star made of curves (soft tips, no straight edges), with an optional soft halo.
// It is the "dot" of the constellation look's rail.
Item {
    id: node
    property color tone: "white"
    property real size: 16
    property real glow: 0              // 0..1, the halo
    property real shine: 1             // opacity of the star itself
    width: size
    height: size

    Rectangle {
        anchors.centerIn: parent
        width: node.size * 2.1
        height: width
        radius: width / 2
        color: Qt.alpha(node.tone, 0.22 * node.glow)
        visible: node.glow > 0.01
    }
    Shape {
        width: 16; height: 16
        anchors.centerIn: parent
        scale: node.size / 16
        opacity: node.shine
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: node.tone
            strokeColor: node.tone
            strokeWidth: 1.2
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M8,0.8 C8.8,5.6 10.4,7.2 15.2,8 C10.4,8.8 8.8,10.4 8,15.2 C7.2,10.4 5.6,8.8 0.8,8 C5.6,7.2 7.2,5.6 8,0.8 Z" }
        }
    }
}
