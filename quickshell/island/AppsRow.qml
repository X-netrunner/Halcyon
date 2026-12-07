import QtQuick

// One row of AppsView: a section title ("Pinned", "Recent", a letter), or one row of tiles (a grid row; the list view has one tile per row).
// AppsView only creates the rows that are on screen. The row's numbers are read from the layout by key, so a row that stays
// while the layout changes underneath it (a pin added above) is always right.
Item {
    id: r
    required property var modelData            // { key } of the row in AppsView's layout
    property var view
    readonly property var row: view ? view.rowFor(modelData.key) : null
    width: view ? view.listWidth : 0
    y: row ? row.y : 0
    height: row ? row.h : 0

    LText {
        visible: r.row !== null && r.row.kind === "head"
        pal: r.view.pal
        x: Math.round(r.view.padLeft + r.view.pal.s3 + r.view.pal.s1)
        y: Math.round(r.height - height - r.view.pal.s1)
        text: r.row ? r.row.title : ""
        font.pixelSize: r.view.pal.tSmall
        font.weight: Font.Medium
        color: r.view.pal.muted
    }

    Repeater {
        model: r.row !== null && r.row.kind === "tiles" ? r.row.count : 0
        delegate: AppTile {
            id: tile
            required property int index
            readonly property int fi: r.row ? r.row.start + index : -1
            readonly property var f: r.view.flatAt(fi)
            pal: r.view.pal
            e: f ? f.e : null
            src: f ? r.view.iconUrl(f.e.ref) : ""
            iconPx: r.view.tile.icon
            rowMode: r.view.rowMode
            flatIndex: fi
            selected: r.view.current === fi
            pinNo: r.view.pinNoOf(fi)
            dragEnabled: r.view.dragOn && r.view.isPinTile(fi)
            space: r.view
            x: Math.round(r.view.padLeft + index * r.view.cellW)
            width: r.view.cellW
            height: r.height
            onActivated: r.view.activated(fi)
            onMenuRequested: r.view.menuAt(fi)
            onPointerMoved: (gx, gy) => r.view.hover(fi, gx, gy)
            onDragStarted: r.view.beginDrag(fi)
            onDragMoved: (gx, gy) => r.view.dragTo(gx, gy)
            onDragEnded: r.view.endDrag()
        }
    }
}
