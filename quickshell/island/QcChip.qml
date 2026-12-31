import QtQuick

// Part of QuickChat.qml (the AI chatbox).
Rectangle {
    id: ch
    required property var pal
    property string label: ""
    property bool current: false
    property bool dim: false
    property int dot: 0                // 0 none, 1 ready, 2 not ready
    signal clicked()
    implicitHeight: 24
    implicitWidth: cr.implicitWidth + 22
    radius: 8
    color: current ? pal.chosenFill : (hov.hovered ? pal.fillHover : pal.fill)
    border.width: 1
    border.color: current ? pal.lineFocus : pal.lineSoft
    Row {
        id: cr
        anchors.centerIn: parent
        spacing: 6
        Rectangle {
            visible: ch.dot > 0
            width: 6; height: 6; radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: ch.dot === 1 ? ch.pal.good : ch.pal.mutedFaint
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            text: ch.label
            color: ch.current ? ch.pal.chosenText : (ch.dim ? ch.pal.mutedHi : ch.pal.text)
            font.family: ch.pal.mono
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }
    HoverHandler { id: hov }
    transform: PressShrink { pal: ch.pal; area: expandTap }
    TapHandler { id: expandTap; onTapped: ch.clicked() }
}
