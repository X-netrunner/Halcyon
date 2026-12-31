import QtQuick

// One tab of the rail dashboard's strip (Caelestia's Tabs.qml): the icon beside its name. The current tab is in the spotlight (full colour,
// the accent; Dashboard.qml glides one soft pill behind it); the other tabs are faded back.
//   `contentW` is how wide the icon / name really is.
Item {
    id: root
    property var pal
    property string glyph: ""
    property string label: ""
    property bool current: false
    signal clicked()
    readonly property real contentW: ico.implicitWidth + 8 + lbl.implicitWidth
    implicitHeight: 44

    Row {
        anchors.centerIn: parent
        spacing: 8
        opacity: root.current ? 1 : (ma.containsMouse ? 0.8 : 0.5)
        transform: PressShrink { pal: root.pal; area: ma }
        Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: ico
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            color: root.current ? root.pal.accent : root.pal.muted
            font.family: root.pal.font
            font.pixelSize: 16
            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: lbl
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.current ? root.pal.accent : root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: root.pal.tBody
            font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
