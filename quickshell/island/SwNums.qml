import QtQuick

// Right-aligned tabular numbers (memory columns) in StartupWindow.qml. Its own file for the same reason as SwSwitch.qml.
Text {
    property var pal
    renderType: Text.QtRendering
    font.hintingPreference: Font.PreferNoHinting
    font.family: pal.uiFont
    font.pixelSize: pal.tBody
    font.features: ({ "tnum": 1 })
    horizontalAlignment: Text.AlignRight
    color: pal.text
}
