import QtQuick

// One row of the desktop editor's gear menu: the name on the left, an on / off switch on the right.
//   name   the label      on   the switch state      flipped()   the switch was clicked (the owner saves the setting)
Item {
    id: vr
    property var pal
    property string name: ""
    property bool on: false
    signal flipped()
    width: parent ? parent.width : 0
    height: 34
    PressTint { pal: vr.pal; area: pressMa }
    MouseArea { id: pressMa; hoverEnabled: true; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vr.flipped() }      // the whole row flips it
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; text: vr.name; color: vr.pal.text; font.family: vr.pal.uiFont; font.pixelSize: vr.pal.tBody }
    Toggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; pal: vr.pal; on: vr.on; onToggled: vr.flipped() }
}
