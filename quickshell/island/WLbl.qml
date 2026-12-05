import QtQuick

// A text inside a desktop widget: the colour and the font come from the widget (b = the WBase body that uses it).
// With Readability on (look.contrast) every letter gets a thin outline so it stays legible on a bright or busy wallpaper.
//
// Sharpness: a widget is drawn at its own size and then scaled by the frame (WidgetHost `scale`), so the letters must be scalable
// (QtRendering = distance field) AND the distance field must be made from a big enough glyph. At the default quality a small
// letter is built from a coarse field and looks jagged / pixelated once the widget is scaled or the screen has a fractional
// scale; VeryHigh builds it from a large glyph so every size stays crisp. Kerning and shaping are on for even spacing.
Text { font.hintingPreference: Font.PreferNoHinting;
    property var b: null
    color: b ? b.fg : "#dcdde8"
    font.family: b ? b.face : "sans-serif"
    font.kerning: true
    font.preferShaping: true
    renderType: Text.QtRendering
    renderTypeQuality: Text.VeryHighRenderTypeQuality
    style: (b && !b.boxed && b.outlineColor.a > 0.04) ? Text.Outline : Text.Normal
    styleColor: b ? b.outlineColor : "transparent"
}
