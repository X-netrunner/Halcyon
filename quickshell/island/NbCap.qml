import QtQuick

// A small spaced-out caption in the notification box builder.
Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
    property var pal
    color: pal.muted
    font.family: pal.uiFont
    font.pixelSize: 12
    font.weight: pal.calm ? Font.Medium : Font.Normal
    font.letterSpacing: pal.calm ? 0.1 : 0.8
}
