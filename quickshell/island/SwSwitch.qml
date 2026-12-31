import QtQuick

// The on / off switch of a startup item in StartupWindow.qml (accent only while it is on).
// Its own file, not an inline component: inline components that are only used inside delegates fail to resolve on some Qt builds
// ("SwSwitch is not a type"), the same way SwMeter did. Palette and the "still" flag come from the window.
Item {
    id: sw
    property var pal
    property bool still: false
    property bool on: false
    property bool busy: false           // a script is working on it: the track dims until the real state is known
    signal toggled()
    implicitWidth: 36
    implicitHeight: 20
    Rectangle {
        anchors.fill: parent
        radius: 10
        color: sw.on ? (swMa.containsMouse ? Qt.lighter(sw.pal.accent, 1.08) : sw.pal.accent) : (swMa.containsMouse ? sw.pal.wash4 : sw.pal.wash3)
        opacity: sw.busy ? 0.55 : 1
        Behavior on color { enabled: !sw.still; ColorAnimation { duration: sw.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: sw.pal.curveFx } }
        Behavior on opacity { enabled: !sw.still; NumberAnimation { duration: sw.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: sw.pal.curveFx } }
        BusySweep { pal: sw.pal; active: sw.busy; outerRadius: 10 }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: swMa.pressed ? 17 : 14        // squash while held
            height: swMa.pressed ? 12 : 14
            radius: height / 2
            Behavior on width { enabled: !sw.still; NumberAnimation { duration: sw.pal.dFast } }
            Behavior on height { enabled: !sw.still; NumberAnimation { duration: sw.pal.dFast } }
            x: sw.on ? parent.width - width - 3 : 3
            color: sw.on ? sw.pal.bg : sw.pal.text
            opacity: sw.on ? 1 : 0.85
            Behavior on x { enabled: !sw.still; NumberAnimation { duration: sw.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: sw.pal.curveFx } }
            Behavior on color { enabled: !sw.still; ColorAnimation { duration: sw.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: sw.pal.curveFx } }
        }
    }
    MouseArea { id: swMa; enabled: !sw.busy; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled() }
}
