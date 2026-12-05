import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwChip is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// a quiet chip; `on` = the chosen one of a group, `primary` = the one main action (the only other place the accent is used)
Rectangle {
    id: chip
    property var pal
    property bool still: false
    property string label: ""
    property bool on: false
    property bool primary: false
    signal clicked()
    implicitHeight: 28
    implicitWidth: chipTxt.implicitWidth + 24
    radius: 9
    color: chip.primary ? Qt.alpha(chip.pal.accent, chipMa.containsMouse ? 0.24 : 0.16)
         : chip.on ? Qt.alpha(chip.pal.text, 0.11)
         : Qt.alpha(chip.pal.text, chipMa.containsMouse ? 0.07 : 0)
    Behavior on color { enabled: !chip.still; SwCol { pal: chip.pal } }
    SwText {
        id: chipTxt
        pal: chip.pal
        anchors.centerIn: parent
        text: chip.label
        font.pixelSize: chip.pal.tCap
        font.weight: Font.Medium
        color: chip.primary ? chip.pal.accent : (chip.on || chipMa.containsMouse ? chip.pal.text : chip.pal.muted)
        Behavior on color { enabled: !chip.still; SwCol { pal: chip.pal } }
    }
    MouseArea { id: chipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
}
