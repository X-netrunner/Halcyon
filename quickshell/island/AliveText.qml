// Body text line of the Alive wallpaper card (AliveCard.qml).
import QtQuick
import QtQuick.Layouts

Text {
    property var pal
    Layout.fillWidth: true
    wrapMode: Text.Wrap
    color: pal.text
    font.family: pal.uiFont
    font.pixelSize: pal.tBody
}
