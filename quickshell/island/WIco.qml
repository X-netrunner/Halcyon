import QtQuick

// An icon (a Nerd Font glyph) inside a desktop widget: lit in the widget's accent unless a colour is given.
Text { font.hintingPreference: Font.PreferNoHinting;
    property var b: null
    color: b ? b.accent : "#9aa9d4"
    font.family: b ? b.icons : "JetBrainsMono Nerd Font"
    renderType: Text.QtRendering   // scalable glyphs at every size: smooth, never the hinted bitmap look
    renderTypeQuality: Text.VeryHighRenderTypeQuality     // built from a large glyph, so it stays crisp when the widget is scaled (see WLbl.qml)
    style: (b && !b.boxed && b.outlineColor.a > 0.04) ? Text.Outline : Text.Normal
    styleColor: b ? b.outlineColor : "transparent"
}
