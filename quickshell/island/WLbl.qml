import QtQuick

// A text inside a desktop widget: the colour and the font come from the widget (b = the WBase body that uses it).
// With Readability on (look.contrast) every letter gets a thin outline so it stays legible on a bright or busy wallpaper.
Text { font.hintingPreference: Font.PreferNoHinting;
    property var b: null
    color: b ? b.fg : "#dcdde8"
    font.family: b ? b.face : "sans-serif"
    renderType: Text.QtRendering   // scalable glyphs at every size: smooth, never the hinted bitmap look
    style: (b && b.outlineColor.a > 0.04) ? Text.Outline : Text.Normal
    styleColor: b ? b.outlineColor : "transparent"
}
