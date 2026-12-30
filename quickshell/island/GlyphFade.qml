import QtQuick
import QtQuick.Effects

// An icon that blurs out, swaps and sharpens again when `glyph` changes. The layer exists only while it moves.
Text {
    id: g
    property string glyph: ""
    property real soft: 0            // 0 sharp, 1 gone
    text: ""
    opacity: 1 - soft
    layer.enabled: soft > 0
    layer.effect: MultiEffect { blurEnabled: true; blur: g.soft; blurMax: 12 }
    Component.onCompleted: text = glyph
    onGlyphChanged: if (text !== "") swap.restart(); else text = glyph
    SequentialAnimation {
        id: swap
        NumberAnimation { target: g; property: "soft"; to: 1; duration: 90; easing.type: Easing.InCubic }
        ScriptAction { script: g.text = g.glyph }
        NumberAnimation { target: g; property: "soft"; to: 0; duration: 150; easing.type: Easing.OutCubic }
    }
}
