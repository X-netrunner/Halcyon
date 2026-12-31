import QtQuick
import "BarSmart.js" as BS

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// The command list ("/" or Ctrl+K): type a few letters, Up / Down, Enter. Every element and every action of the builder is in it.
Item {
    id: pl
    required property var bb
    property bool shown: false
    property int pick: 0
    property bool more: false
    readonly property var matches: shown ? BS.search(bb.commands, field.text) : []
    readonly property var found: {
        if (!shown) return []
        if (more || field.text.trim() !== "" || matches.length <= 7) return matches
        return matches.slice(0, 6).concat([{ title: "More… (" + (matches.length - 6) + " more)", _more: true }])
    }
    visible: shown

    function open() { field.text = ""; pick = 0; more = false; shown = true; bb.menuOpen = ""; field.forceActiveFocus() }
    function close() { if (!shown) return; shown = false; bb.forceActiveFocus() }
    function run(i) {
        var c = found[i]
        if (!c) return
        if (c._more) { more = true; return }
        close()
        c.run()
    }

    MouseArea { anchors.fill: parent; onClicked: pl.close(); onWheel: w => w.accepted = true }

    Rectangle {
        id: card
        transform: GrowFrom { pal: pl.bb.pal; shown: pl.shown; ox: card.width / 2; oy: 0 }
        width: Math.min(460, parent.width - 40)
        height: 56 + Math.max(36, list.height) + 8
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.18)
        radius: pl.bb.pal.rLg
        color: pl.bb.pal.bg
        border.width: 1
        border.color: Qt.alpha(pl.bb.pal.accent, 0.5)
        MouseArea { anchors.fill: parent }

        TextInput { font.hintingPreference: Font.PreferNoHinting
            id: field
            x: 18; y: 14
            width: parent.width - 36; height: 28
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: pl.bb.pal.text
            font.family: pl.bb.pal.uiFont
            font.pixelSize: pl.bb.pal.tBody + 2
            onTextChanged: pl.pick = 0
            Keys.onPressed: function (e) {
                var n = pl.found.length
                if (e.key === Qt.Key_Escape) pl.close()
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) pl.run(pl.pick)
                else if ((e.key === Qt.Key_Down || e.key === Qt.Key_Tab) && n) pl.pick = (pl.pick + 1) % n
                else if ((e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) && n) pl.pick = (pl.pick + n - 1) % n
                else return
                e.accepted = true
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; visible: field.text === ""; text: "Add clock, tidy, left edge…"; color: pl.bb.pal.muted; font.family: field.font.family; font.pixelSize: field.font.pixelSize }
        }
        Rectangle { x: 10; y: 50; width: parent.width - 20; height: 1; color: pl.bb.pal.lineSoft }

        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; x: 18; y: 66; visible: pl.found.length === 0; text: "Nothing by that name. Try an element or an edge."; color: pl.bb.pal.muted; font.family: pl.bb.pal.uiFont; font.pixelSize: pl.bb.pal.tCap }

        ListView {
            id: list
            x: 8; y: 56
            width: parent.width - 16
            height: Math.min(count, 7) * 34
            clip: true
            RubberBand { pal: pl.bb.pal }
            model: pl.found
            currentIndex: pl.pick
            highlightMoveDuration: 0
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width; height: 34
                radius: card.radius - list.x
                color: rma.pressed ? Qt.alpha(pl.bb.pal.accent, 0.26) : (index === pl.pick ? Qt.alpha(pl.bb.pal.accent, 0.18) : "transparent")
                Behavior on color { ColorAnimation { duration: pl.bb.pal.dFast } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; x: 10; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 20; elide: Text.ElideRight; text: modelData.title; color: pl.bb.pal.text; font.family: pl.bb.pal.uiFont; font.pixelSize: pl.bb.pal.tBody }
                MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: pl.pick = index; onClicked: pl.run(index) }
            }
        }
    }
}
