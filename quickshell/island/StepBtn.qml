import QtQuick

// The small up / down button of a stepper bar. Hold it to keep stepping.
Rectangle {
    id: b
    property var pal
    property bool up: true
    signal step()
    implicitWidth: 24
    implicitHeight: 28
    radius: Math.min(8, height / 2)
    color: ma.pressed ? Qt.alpha(pal.accent, 0.25) : (ma.containsMouse ? pal.fillHover : "transparent")
    Behavior on color { ColorAnimation { duration: pal.dFast } }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors.centerIn: parent
        text: b.up ? "\u25B2" : "\u25BC"
        color: ma.containsMouse ? b.pal.accent : b.pal.muted
        font.family: b.pal.uiFont
        font.pixelSize: 12
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: { b.step(); hold.interval = 380; hold.restart() }
        onReleased: hold.stop()
        onCanceled: hold.stop()
    }
    Timer { id: hold; repeat: true; onTriggered: { b.step(); interval = 60 } }
}
