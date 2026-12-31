import QtQuick

// The edges of the cards piled behind the front one (at most two show). `above`: they peek out over it, not under it.
Item {
    id: pk
    property var pal
    property int count: 0
    property bool above: false
    property bool floating: false
    width: parent ? parent.width : 0
    height: Math.min(2, count) * 7
    clip: true
    Behavior on height { enabled: !!pk.pal && pk.pal.motion > 0.05; NumberAnimation { duration: pk.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: pk.pal.curve } }
    Repeater {
        model: 2
        delegate: Rectangle {
            required property int index
            x: 24 + index * 12
            width: pk.width - x * 2
            height: 24
            y: pk.above ? pk.height - (index + 1) * 7 : (index + 1) * 7 - height      // only the far edge shows
            z: -index
            radius: pk.pal.rMd
            color: pk.floating ? Qt.alpha(Qt.tint(pk.pal.bg, Qt.alpha(pk.pal.text, 0.14 - 0.06 * index)), 0.92 - 0.22 * index)
                               : Qt.alpha(pk.pal.text, 0.14 - 0.06 * index)
        }
    }
}
