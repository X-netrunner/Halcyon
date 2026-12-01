import QtQuick

// One icon button of the screenshot pill (ShotMenu.qml). Icon only: the name and the key are in the tooltip.
//   armed  = the capture / action that is on right now (accent fill and ring)      star = this is what the menu starts with
//   hold   = pressed and held (a capture button: "start with this")
Item {
    id: b
    property var pal
    property string icon: "region"
    property string tip: ""
    property bool armed: false
    property bool star: false
    property bool ok: true
    property real iconSize: 22
    signal clicked()
    signal held()

    width: 48; height: 48
    opacity: ok ? 1 : 0.4

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: b.armed ? Qt.alpha(b.pal.accent, 0.16) : (ma.containsMouse && b.ok ? Qt.alpha(b.pal.text, 0.07) : "transparent")
        border.width: b.armed ? 1 : 0
        border.color: Qt.alpha(b.pal.accent, 0.55)
        scale: ma.pressed && b.ok ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: b.pal.dFast } }
        Behavior on scale { NumberAnimation { duration: b.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        ShotIcon {
            anchors.centerIn: parent
            name: b.icon
            size: b.iconSize
            color: b.armed ? b.pal.accent : (ma.containsMouse && b.ok ? b.pal.text : b.pal.muted)
        }
        ShotIcon {
            visible: b.star
            x: parent.width - width - 4; y: 4
            name: "pin"
            size: 12
            lineW: 1.8
            color: b.pal.accent
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.ok
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
        onPressAndHold: b.held()
    }
    Tip { pal: b.pal; target: b; text: b.tip; shown: ma.containsMouse }
}
