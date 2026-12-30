import QtQuick
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// The row of smart actions between the grid and the ready row. Undo / redo on the left, what can be done for you after them.
Flow {
    id: tb
    required property var bb
    signal search()
    signal check()
    spacing: 8
    property bool more: false

    Chip { pal: tb.bb.pal; implicitHeight: 30; glyph: String.fromCodePoint(0xF054C); tip: "Undo  ·  Ctrl+Z"; tipAlign: "left"; opacity: tb.bb.undoStack.length ? 1 : 0.4; onClicked: tb.bb.rewind(true) }
    Chip { pal: tb.bb.pal; implicitHeight: 30; glyph: String.fromCodePoint(0xF044E); tip: "Redo  ·  Ctrl+Shift+Z"; opacity: tb.bb.redoStack.length ? 1 : 0.4; onClicked: tb.bb.rewind(false) }
    Chip { pal: tb.bb.pal; implicitHeight: 30; label: "Auto fit"; on: true; tip: "Clock dead centre, visualizer sized to even the sides"; onClicked: tb.bb.autoFit() }
    Chip { pal: tb.bb.pal; implicitHeight: 30; label: BL.isSplit(tb.bb.cur) ? "Join" : "Split"; tip: BL.isSplit(tb.bb.cur) ? "One bar again" : "Separate capsules you can slide"; onClicked: tb.bb.toggleSplit() }
    Chip { pal: tb.bb.pal; implicitHeight: 30; visible: tb.more; label: "Tidy"; tip: "Sort into the usual order"; onClicked: tb.bb.tidyUp() }
    Chip { pal: tb.bb.pal; implicitHeight: 30; visible: tb.more; label: "Balance"; tip: "Even out the two sides"; onClicked: tb.bb.balanceUp() }
    Chip { pal: tb.bb.pal; implicitHeight: 30; label: "Search"; tip: "Every action by name  ·  press /"; onClicked: tb.search() }
    Chip { pal: tb.bb.pal; implicitHeight: 30; label: tb.more ? "Less" : "More"; tip: "Tidy and Balance"; onClicked: tb.more = !tb.more }
    Chip {
        visible: tb.bb.problems > 0
        pal: tb.bb.pal; implicitHeight: 30; on: true
        label: tb.bb.problems === 1 ? "1 problem" : tb.bb.problems + " problems"
        onClicked: tb.check()
    }
}
