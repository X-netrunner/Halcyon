import QtQuick
import QtQuick.Shapes

// A workspace mark in Halcyon's star language: an empty workspace is a dot, one with windows is a faded star,
// the active one is a bright star that spins into life (and spins out when it is left), with cartoon speed lines trailing it.
Item {
    id: root
    property bool active: false
    property bool occupied: false
    property color ink: "white"
    property real size: 14
    property int duration: 720

    readonly property bool star: active || occupied
    readonly property real restScale: active ? 1 : 0.72
    property real t: 1                       // 0..1 progress of the last change of `active`
    property bool ready: false

    width: size
    height: size

    onActiveChanged: { if (ready) { spin.restart() } }
    Component.onCompleted: ready = true

    NumberAnimation { id: spin; target: root; property: "t"; from: 0; to: 1; duration: root.duration; easing.type: Easing.OutBack; easing.overshoot: 1.15 }

    // empty workspace: a small round dot
    Rectangle {
        anchors.centerIn: parent
        width: root.size * 0.3
        height: width
        radius: width / 2
        color: root.ink
        opacity: root.star ? 0 : 0.55
        scale: root.star ? 0.2 : 1
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }

    // speed lines: they trail behind the spin and fade as it settles
    Repeater {
        model: 4
        Item {
            readonly property real dir: root.active ? -1 : 1
            anchors.centerIn: parent
            rotation: index * 90 + 45 - dir * 75 * (1 - Math.min(1, root.t))
            opacity: 0.85 * Math.sin(Math.PI * Math.min(1, root.t))
            visible: opacity > 0.02
            Rectangle {
                x: root.size * 0.55
                y: -height / 2
                width: root.size * 0.4 * (0.4 + Math.sin(Math.PI * Math.min(1, root.t)))
                height: Math.max(1.2, root.size * 0.09)
                radius: height / 2
                color: root.ink
            }
        }
    }

    Shape {
        width: 16; height: 16
        anchors.centerIn: parent
        scale: (root.size / 16) * (root.active ? (0.35 + 0.65 * root.t) : (1 - (1 - root.restScale) * Math.min(1, root.t)))
        rotation: root.active ? -360 * (1 - root.t) : 360 * Math.min(1, root.t)
        opacity: root.star ? (root.active ? 1 : 0.5) : 0
        Behavior on opacity { NumberAnimation { duration: 240 } }
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: root.ink
            strokeColor: root.ink
            strokeWidth: 1.2
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M8,0.8 C8.8,5.6 10.4,7.2 15.2,8 C10.4,8.8 8.8,10.4 8,15.2 C7.2,10.4 5.6,8.8 0.8,8 C5.6,7.2 7.2,5.6 8,0.8 Z" }
        }
    }
}
