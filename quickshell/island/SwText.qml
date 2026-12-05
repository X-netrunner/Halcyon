import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwText is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// one size for body text
Text {
    property var pal
    renderType: Text.QtRendering
    font.hintingPreference: Font.PreferNoHinting
    font.family: pal.uiFont
    font.pixelSize: pal.tBody
    color: pal.text
}
