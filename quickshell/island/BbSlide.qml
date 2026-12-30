import QtQuick
import "BarLayout.js" as BL

// Part of the bar builder preview (BbPreview.qml).
// a split bar: hold a capsule and slide it. The number saved is where it really got to, so it never winds up past an end.
MouseArea {
    id: sl
    required property var preview      // the BbPreview this capsule is drawn in
    property string zone
    property var row
    property real scaleK: 1
    property var places
    property real start: 0
    property real from: 0
    readonly property bool vertical: preview.bb.vert
    anchors.fill: parent
    // held past an end: the capsule stretches that way and springs back
    property Scale band: RubberStretch { pal: sl.preview.bb.pal; vertical: sl.vertical; length: sl.vertical ? sl.row.height : sl.row.width; breadth: sl.vertical ? sl.row.width : sl.row.height }
    visible: preview.bb.rail && preview.bb.cur.rstyle === "split"
    enabled: visible
    preventStealing: true
    hoverEnabled: true
    cursorShape: vertical ? Qt.SizeVerCursor : Qt.SizeHorCursor
    function along(m) { var p = mapToItem(preview, m.x, m.y); return vertical ? p.y : p.x }
    onPressed: m => {
        start = along(m)
        row.transform = [band]
        var now = vertical ? row.y : row.x
        var home = places.home[zone]
        from = now - home
        preview.bb.offVal = from; preview.bb.offZone = zone
    }
    onPositionChanged: m => {
        if (!pressed) return
        var wanted = Math.round(from + (along(m) - start) / scaleK)
        preview.bb.offVal = wanted
        band.over = (wanted - ((vertical ? row.y : row.x) - places.home[zone])) * scaleK
    }
    onReleased: {
        band.over = 0
        preview.bb.offVal = Math.round((vertical ? row.y : row.x) - places.home[zone])
        preview.bb.endSlide(true)
    }
    onCanceled: { band.over = 0; preview.bb.endSlide(false) }
    onDoubleClicked: preview.bb.edited(BL.setOff(preview.bb.cur, zone, 0))
}
