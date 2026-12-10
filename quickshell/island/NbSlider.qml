import QtQuick

// A labelled number setting for the builders: a small bar with a down and an up button and the number between them.
// Click the number to type your own (decimals allowed, up to 2). No slider.
Item {
    id: s
    property var pal
    property string label: ""
    property real from: 0
    property real to: 100
    property real value: 0
    property real step: 1
    property string unit: " px"
    property string zeroText: ""             // shown instead of "0 px" (e.g. "Auto", "Off")
    signal picked(real v)

    implicitHeight: 34
    function bump(d) { fld.nudge(d) }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        id: lab
        anchors.left: parent.left
        anchors.right: bar.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: s.label
        color: s.pal.text
        font.family: s.pal.uiFont
        font.pixelSize: s.pal.tBody
        elide: Text.ElideRight
    }
    Rectangle {
        id: bar
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 24 + fld.width + 24 + 8
        height: 30
        radius: 10
        color: s.pal.zen ? s.pal.fill : Qt.alpha(s.pal.surface, 0.7)
        border.width: s.pal.calm ? 0 : 1
        border.color: s.pal.lineSoft
        clip: true
        // where the value sits between the ends, as a thin line under the number
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            height: 2
            width: parent.width * Math.max(0, Math.min(1, (s.value - s.from) / Math.max(0.0001, s.to - s.from)))
            color: Qt.alpha(s.pal.accent, 0.75)
            Behavior on width { NumberAnimation { duration: s.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: s.pal.curve } }
        }
        Row {
            anchors.centerIn: parent
            StepBtn { pal: s.pal; up: false; onStep: s.bump(-1) }
            NumField {
                id: fld
                pal: s.pal
                width: 84
                from: s.from; to: s.to; step: s.step
                value: s.value; unit: s.unit; zeroText: s.zeroText
                onCommitted: v => s.picked(v)
            }
            StepBtn { pal: s.pal; up: true; onStep: s.bump(1) }
        }
    }
}
