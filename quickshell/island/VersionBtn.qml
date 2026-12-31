import QtQuick

// A button of the Version Center.
Rectangle {
    id: b
    property var pal
    property string label: ""
    property bool primary: false
    property bool disabled: false
    property bool busy: false
    signal clicked()
    implicitWidth: bTxt.implicitWidth + 26
    implicitHeight: 32
    radius: 10
    opacity: disabled && !busy ? 0.4 : 1
    color: primary ? (bMa.containsMouse && !disabled ? Qt.lighter(pal.accent, 1.08) : pal.accent)
                   : (bMa.containsMouse && !disabled ? pal.fillHover : pal.fill)
    scale: bMa.pressed && !disabled ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: b.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on opacity { NumberAnimation { duration: b.pal.dFast } }
    Behavior on scale { NumberAnimation { duration: b.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    BusySweep { pal: b.pal; active: b.busy; outerRadius: b.radius }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        id: bTxt
        anchors.centerIn: parent
        transform: Magnet { pal: b.pal; area: bMa; on: b.primary && !b.disabled && !b.busy }
        text: b.label
        color: b.primary ? b.pal.bg : b.pal.text
        font.family: b.pal.uiFont
        font.pixelSize: b.pal.tBody - 1
        font.weight: Font.Normal
    }
    MouseArea { id: bMa; enabled: !b.busy; anchors.fill: parent; hoverEnabled: true; cursorShape: b.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: if (!b.disabled) b.clicked() }
}
