import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwNum is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
NumberAnimation {
    property var pal
    property bool fast: false
    duration: fast ? pal.dFast : pal.dMed
    easing.type: Easing.BezierSpline
    easing.bezierCurve: pal.curveFx
}
