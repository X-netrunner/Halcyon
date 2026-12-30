import QtQuick
import QtQuick.Effects

// Reveals its content through a circle growing from (ox, oy). Call play() when the content changes.
// The mask and its layers exist only while the circle grows, so nothing is spent at rest.
Item {
    id: r
    property var pal
    property bool still: false
    property real ox: width / 2
    property real oy: height / 2
    property real t: 1
    default property alias content: holder.data
    signal finished()

    function play() {
        if (still || !pal || pal.motion <= 0.05 || !visible || width <= 0 || height <= 0) {
            anim.stop(); t = 1; r.finished()
            return
        }
        anim.restart()
    }
    NumberAnimation {
        id: anim
        target: r; property: "t"; from: 0; to: 1
        duration: r.pal ? r.pal.dSlow : 0
        easing.type: Easing.InOutCubic
        onFinished: r.finished()
    }

    Item {
        id: holder
        anchors.fill: parent
        layer.enabled: anim.running
        layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    }
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: anim.running
        Rectangle {
            // far enough to cover the corner furthest from the origin
            readonly property real far: Math.hypot(Math.max(r.ox, r.width - r.ox), Math.max(r.oy, r.height - r.oy))
            width: 2 * far * r.t
            height: width
            radius: width / 2
            x: r.ox - width / 2
            y: r.oy - height / 2
            color: "black"
        }
    }
}
