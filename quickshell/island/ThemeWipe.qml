import QtQuick
import QtQuick.Effects

// Light / dark switch: a picture of `source` as it looked stays on top while the theme changes underneath, then a circle
// growing from (ox, oy) opens onto the new one. Nothing is held or drawn at rest. Plain switch with reduced motion.
Item {
    id: w
    property var pal
    property Item source
    property real ox: width / 2              // where the pointer is: copied when the switch is clicked
    property real oy: height / 2
    property real cx: 0
    property real cy: 0
    property real t: 0
    property var pending: null
    property var shot: null                  // keeps the grabbed picture alive while it shows
    anchors.fill: parent
    visible: old.source.toString() !== ""

    function run(apply) {
        if (pending || anim.running) { finish() }
        if (!source || !pal || pal.motion <= 0.05 || width <= 0 || height <= 0) { apply(); return }
        pending = apply
        cx = ox
        cy = oy
        var ok = source.grabToImage(function (res) {
            if (!w.pending) return
            w.shot = res
            w.t = 0
            old.source = res.url
            w.swap()
            anim.restart()
        })
        if (!ok) swap()
        else giveUp.restart()
    }
    function swap() {
        var f = pending
        pending = null
        giveUp.stop()
        if (f) f()
    }
    function finish() { swap(); anim.stop(); old.source = ""; shot = null }
    Timer { id: giveUp; interval: 250; onTriggered: w.swap() }      // no picture in time: switch anyway
    NumberAnimation {
        id: anim
        target: w; property: "t"; from: 0; to: 1
        duration: w.pal ? Math.round(w.pal.dSlow * 1.2) : 0
        easing.type: Easing.InOutCubic
        onFinished: w.finish()
    }
    Component.onDestruction: swap()

    Image {
        id: old
        anchors.fill: parent
        cache: false
        layer.enabled: w.visible
        layer.effect: MultiEffect { maskEnabled: true; maskInverted: true; maskSource: hole; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    }
    Item {
        id: hole
        anchors.fill: parent
        visible: false
        layer.enabled: w.visible
        Rectangle {
            readonly property real far: Math.hypot(Math.max(w.cx, w.width - w.cx), Math.max(w.cy, w.height - w.cy))
            width: 2 * far * w.t
            height: width
            radius: width / 2
            x: w.cx - width / 2
            y: w.cy - height / 2
            color: "black"
        }
    }
}
