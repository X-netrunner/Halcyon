import QtQuick
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// An empty place on the grid: a faint outline so there is something to aim at. Its name shows only while an element is carried or picked.
Rectangle {
    required property var bb
    property string title: ""
    anchors.fill: parent
    anchors.topMargin: 4
    anchors.bottomMargin: 4
    radius: 8
    readonly property bool aiming: bb.dragId !== "" || bb.armed !== ""
    color: Qt.alpha(bb.pal.accent, aiming ? 0.07 : 0.03)
    border.width: 1
    border.color: Qt.alpha(bb.pal.accent, aiming ? 0.45 : 0.2)
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors.centerIn: parent
        visible: parent.aiming
        text: parent.title
        color: bb.pal.muted
        font.family: bb.pal.uiFont
        font.pixelSize: 10
    }
}
