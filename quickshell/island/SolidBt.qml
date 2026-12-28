import QtQuick
import QtQuick.Shapes

// The Bluetooth rune as one thick round-ended stroke, the same weight as the other solid icons. Dim while off; two dots while linked.
Item {
    id: b
    property color tint: "white"
    property bool on: true
    property bool linked: false
    property real size: 14
    readonly property real h: size
    width: Math.ceil(size * 0.9)
    height: Math.ceil(size)
    implicitWidth: width
    implicitHeight: height
    opacity: on ? 1 : 0.35

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true
        ShapePath {
            strokeColor: b.tint
            strokeWidth: Math.max(1.5, b.size * 0.13)
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: b.width / 2 - b.h * 0.25; startY: b.h * 0.29
            PathLine { x: b.width / 2 + b.h * 0.25; y: b.h * 0.71 }
            PathLine { x: b.width / 2; y: b.h * 0.93 }
            PathLine { x: b.width / 2; y: b.h * 0.07 }
            PathLine { x: b.width / 2 + b.h * 0.25; y: b.h * 0.29 }
            PathLine { x: b.width / 2 - b.h * 0.25; y: b.h * 0.71 }
        }
    }
    Repeater {
        model: b.linked ? [0.06, 0.94] : []
        delegate: Rectangle {
            required property real modelData
            width: Math.max(2, b.size * 0.14); height: width; radius: width / 2
            x: b.width * modelData - width / 2
            y: (b.h - height) / 2
            color: b.tint
        }
    }
}
