import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwSmall is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// the smaller size, for secondary text
Text {
    property var pal
    renderType: Text.QtRendering
    font.hintingPreference: Font.PreferNoHinting
    font.family: pal.uiFont
    font.pixelSize: pal.tCap
    color: pal.muted
}
