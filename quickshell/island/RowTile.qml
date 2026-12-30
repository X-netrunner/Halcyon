import QtQuick

// The round-cornered tile in front of a list row: the first letter of the name, tinted by what kind of thing it is.
// `dot` adds a small status light in the corner.
Rectangle {
    id: tile
    property var pal
    property string label: ""
    property color tone: pal ? pal.accent : "#88aaff"
    property bool dot: false
    property color dotColor: pal ? pal.good : "#66cc88"
    width: 38; height: 38; radius: 11
    color: Qt.alpha(tile.tone, 0.15)
    Text {
        anchors.centerIn: parent
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.QtRendering
        text: (tile.label || "?").charAt(0).toUpperCase()
        color: tile.tone
        font.family: tile.pal ? tile.pal.uiFont : ""
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }
    Rectangle {
        visible: tile.dot
        width: 11; height: 11; radius: 5.5
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: -3; bottomMargin: -3 }
        color: tile.dotColor
        border.width: 2
        border.color: tile.pal ? tile.pal.bg : "transparent"
    }
}
