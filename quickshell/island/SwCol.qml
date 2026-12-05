import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwCol is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
ColorAnimation {
    property var pal
    duration: pal.dFast
    easing.type: Easing.BezierSpline
    easing.bezierCurve: pal.curveFx
}
