import QtQuick

// On / off switch. The knob slides, the track fills with the accent, and a ring flashes the moment you click it, so there
// is never any doubt that the click went through. `busy` = a script is working on it (the ring keeps pulsing until the real
// state is known).
Item {
    id: root
    property var pal
    property bool on: false
    property bool busy: false
    signal toggled()

    implicitWidth: 46
    implicitHeight: 26

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.on ? Qt.alpha(root.pal.accent, ma.containsMouse ? 1 : root.pal.calm ? 0.95 : 0.88)
             : root.pal.calm ? (ma.containsMouse ? root.pal.wash4 : root.pal.wash3)
             : (ma.containsMouse ? root.pal.surfaceHi : Qt.alpha(root.pal.surfaceHi, 0.75))
        border.width: root.pal.calm ? 0 : 1
        border.color: root.on ? root.pal.accent : root.pal.line
        scale: ma.pressed ? 0.95 : 1
        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Behavior on border.color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }

        Rectangle {
            id: knob
            anchors.verticalCenter: parent.verticalCenter
            width: ma.pressed ? 24 : 20
            height: ma.pressed ? 17 : 20          // squash: wider and flatter while held
            radius: height / 2
            Behavior on height { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.OutCubic } }
            x: root.on ? track.width - width - 3 : 3
            color: root.on ? root.pal.bg : root.pal.text
            opacity: root.on ? 1 : 0.85
            Behavior on x { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
            Behavior on width { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        }
    }

    // flash on click
    Rectangle {
        id: ring
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        radius: height / 2
        color: "transparent"
        border.width: 2
        border.color: root.pal.accent
        opacity: 0
        function flash() { flashAnim.restart() }
        ParallelAnimation {
            id: flashAnim
            NumberAnimation { target: ring; property: "opacity"; from: 0.95; to: 0; duration: 520; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] }
            NumberAnimation { target: ring; property: "scale"; from: 1; to: 1.45; duration: 520; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve }
        }
    }
    // working on it
    property real tp: 0
    NumberAnimation on tp { from: 0; to: 1; duration: 800; loops: Animation.Infinite; running: root.busy && root.visible && root.pal.motion > 0.3 }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        radius: height / 2
        color: "transparent"
        border.width: 2
        border.color: root.pal.accent
        opacity: !root.busy ? 0 : root.pal.motion <= 0.3 ? 0.85 : 0.25 + 0.75 * Math.abs(Math.sin(root.tp * Math.PI))
    }

    MouseArea {
        id: ma
        enabled: !root.busy
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { if (root.pal.motion > 0.3) ring.flash(); root.toggled() }
    }
}
