import QtQuick

// Which network a row is pinned to, shown only when it is not the default: NO NETWORK / WI-FI ONLY / ETHERNET ONLY / MIXED.
// `net` is the raw value ("", "off", "if:wlan0", "mixed"); `tagText` is the words to show (the window works them out).
Rectangle {
    id: tag
    property var pal
    property string net: ""
    property string tagText: ""
    readonly property bool off: net === "off"
    visible: net !== ""
    height: 17; width: lbl.implicitWidth + 14; radius: 8.5
    color: tag.pal ? Qt.alpha(off ? tag.pal.bad : tag.pal.accent, 0.16) : "transparent"
    Text {
        id: lbl
        anchors.centerIn: parent
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.QtRendering
        text: tag.tagText
        color: tag.pal ? (tag.off ? tag.pal.bad : tag.pal.accent) : "white"
        font.family: tag.pal ? tag.pal.uiFont : ""
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }
}
