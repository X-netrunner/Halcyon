import QtQuick

// A text for the launcher with the sharp settings of the desktop widgets' WLbl.qml: QtRendering (scalable glyphs), VeryHigh quality
// (the glyph the field is built from is big, so a small size stays crisp on a fractional screen scale), no hinting, kerning and
// shaping on. Unlike WLbl it never draws Text.Outline (an outline on text that sits on a box smears it); the colour is the palette's.
// Give it whole-pixel sizes and positions (Math.round) where it is placed.
Text {
    property var pal
    color: pal.text
    font.family: pal.uiFont
    font.pixelSize: pal.tBody
    font.hintingPreference: Font.PreferNoHinting
    font.kerning: true
    font.preferShaping: true
    renderType: Text.QtRendering
    renderTypeQuality: Text.VeryHighRenderTypeQuality
    textFormat: Text.PlainText
}
