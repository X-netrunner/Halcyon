import QtQuick

Scale {
    id: s
    property var pal
    property var area
    property bool on: true
    property bool still: false
    readonly property bool down: on && !!area && area.enabled && area.pressed
    origin.x: area && area.parent ? area.parent.width / 2 : 0
    origin.y: area && area.parent ? area.parent.height / 2 : 0
    xScale: down ? 0.97 : 1
    yScale: xScale
    Behavior on xScale {
        enabled: !s.still && !!s.pal && s.pal.motion > 0.05
        NumberAnimation { duration: s.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: s.pal.curve || [0.34, 0.8, 0.34, 1, 1, 1] }
    }
}
