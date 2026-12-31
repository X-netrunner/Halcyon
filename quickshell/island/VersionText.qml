import QtQuick

// Small texts of the Version Center: kind "label" (muted, medium), "small" (muted, elides), "mono" (the commit ids).
Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
    property var pal
    property string kind: "small"
    color: kind === "mono" ? pal.text : pal.muted
    font.features: ({ "zero": 1 }); font.family: kind === "mono" ? pal.mono : pal.uiFont
    font.pixelSize: kind === "label" ? pal.tCap : pal.tCap + 1
    font.weight: kind === "label" ? Font.Medium : Font.Normal
    elide: kind === "small" ? Text.ElideRight : Text.ElideNone
}
