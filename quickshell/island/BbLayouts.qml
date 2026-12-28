import QtQuick
import "BarSmart.js" as BS

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// Ready-made layouts, three slots of your own, and the share code. Shape, edge and look stay as they are with a ready-made one.
Column {
    id: ly
    required property var bb
    spacing: 8

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "Ready-made"; color: ly.bb.pal.muted; font.family: ly.bb.pal.uiFont; font.pixelSize: ly.bb.pal.tCap }
    Repeater {
        model: BS.presets
        delegate: Item {
            id: pr
            required property var modelData
            width: ly.width
            height: 40
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - use.width - 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight; text: pr.modelData.name; color: ly.bb.pal.text; font.family: ly.bb.pal.uiFont; font.pixelSize: ly.bb.pal.tBody; font.weight: Font.Medium }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight; text: pr.modelData.hint; color: ly.bb.pal.muted; font.family: ly.bb.pal.uiFont; font.pixelSize: ly.bb.pal.tCap }
            }
            Chip { id: use; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; pal: ly.bb.pal; implicitHeight: 28; label: "Use"; onClicked: ly.bb.apply(BS.applyPreset(ly.bb.cur, pr.modelData.id), pr.modelData.name + " layout applied") }
        }
    }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; topPadding: 8; text: "Yours"; color: ly.bb.pal.muted; font.family: ly.bb.pal.uiFont; font.pixelSize: ly.bb.pal.tCap }
    Repeater {
        model: 3
        delegate: Row {
            id: sl
            required property int index
            readonly property bool full: !!(ly.bb.slots && ly.bb.slots[index])
            spacing: 8
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; width: 110; text: "Slot " + (sl.index + 1) + (sl.full ? "" : " (empty)"); color: sl.full ? ly.bb.pal.text : ly.bb.pal.muted; font.family: ly.bb.pal.uiFont; font.pixelSize: ly.bb.pal.tBody }
            Chip { pal: ly.bb.pal; implicitHeight: 28; label: "Save here"; onClicked: ly.bb.saveSlot(sl.index) }
            Chip { visible: sl.full; pal: ly.bb.pal; implicitHeight: 28; label: "Load"; onClicked: ly.bb.loadSlot(sl.index) }
        }
    }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; topPadding: 8; text: "Share"; color: ly.bb.pal.muted; font.family: ly.bb.pal.uiFont; font.pixelSize: ly.bb.pal.tCap }
    Row {
        spacing: 8
        Chip { pal: ly.bb.pal; implicitHeight: 28; label: "Copy code"; onClicked: ly.bb.copyCode() }
        Chip { pal: ly.bb.pal; implicitHeight: 28; label: "Paste code"; onClicked: ly.bb.pasteCode() }
    }
}
