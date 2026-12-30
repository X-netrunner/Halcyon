import QtQuick

// A menu grows out of the point it was opened from. ox / oy are in the menu's own coordinates.
Scale {
    id: g
    property var pal
    property bool shown: false
    property real ox: 0
    property real oy: 0
    property real t: 0
    origin.x: ox
    origin.y: oy
    xScale: 0.9 + 0.1 * t
    yScale: xScale
    Behavior on t { NumberAnimation { duration: g.pal ? g.pal.dMed : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: g.pal.curve } }
    onShownChanged: t = shown ? 1 : 0
    Component.onCompleted: t = shown ? 1 : 0
}
