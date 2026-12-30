import QtQuick

// A panel grows out of the element that was clicked (t 0) into its own box (t 1). Set `source` on the click.
// With no source (keyboard jump) or with t at 1 it does nothing.
Scale {
    id: e
    property Item target
    property real t: 1
    property rect from: Qt.rect(0, 0, 0, 0)     // the clicked element, in the target's parent
    function take(item) {
        if (!item || !target) { from = Qt.rect(0, 0, 0, 0); return }
        var p = item.mapToItem(target.parent, 0, 0)
        from = Qt.rect(p.x, p.y, item.width, item.height)
    }
    function part(v, size) { return from.width > 0 && size > 0 ? Math.max(0.1, Math.min(0.95, v / size)) : 1 }
    readonly property real kx: part(from.width, target ? target.width : 0)
    readonly property real ky: part(from.height, target ? target.height : 0)
    origin.x: kx < 1 ? (from.x - target.x) / (1 - kx) : 0
    origin.y: ky < 1 ? (from.y - target.y) / (1 - ky) : 0
    xScale: kx + (1 - kx) * t
    yScale: ky + (1 - ky) * t
}
