import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Settings custom leaf "growth" (moved out of Settings.qml). `root` is the Settings scope.
ColumnLayout {
    property var root                  // the Settings scope (it hands itself in)
    width: parent ? parent.width : 0
    spacing: 12
    Pending { id: pend }
    UndoBar { Layout.fillWidth: true; pal: root.pal; pending: pend }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        Layout.fillWidth: true
        text: "They grow the longer the island runs: the dragon unfolds two wings, the shield gains a second rim, a crest and a crown, and the profile picture gets more and more stars until it looks like the picture. Fully grown after 72 hours of use."
        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap
    }
    Slider {
        Layout.fillWidth: true; pal: root.pal
        glyph: String.fromCodePoint(0xF04CE)
        value: root.growth
        readout: Math.round(root.growth * 100) + " %"
        onMoved: v => root.setting("growthMin", Math.round(v * root.growthFullMin))
    }
    Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        Layout.fillWidth: true
        text: "Grown for " + (root.growthMin >= 60 ? Math.floor(root.growthMin / 60) + " h " + Math.round(root.growthMin % 60) + " min" : Math.round(root.growthMin) + " min") + ".  Drag the bar to preview any stage."
        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap
    }
    ActionRow {
        Layout.fillWidth: true
        gap: 12
        pal: root.pal
        controls: [
            SChip { pal: root.pal; label: root.growthOn ? "Growing: on" : "Growing: off"; on: root.growthOn; onClicked: root.setting("growthOn", !root.growthOn) },
            ActionChip { pal: root.pal; label: "Start over"; doneLabel: "Reset"; onClicked: { var old = root.growthMin; root.setting("growthReset", true); pend.ask("growth", "Growth reset", function () {}, function () { root.setting("growthMin", old) }) } },
            ActionChip { pal: root.pal; label: "Fully grown"; doneLabel: "Grown"; onClicked: root.setting("growthMin", root.growthFullMin) }
        ]
    }
    component SChip: Chip { maxLabel: 1000 }
}
