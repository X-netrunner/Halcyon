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
    visible: preview.bb.rail && preview.bb.cur.rstyle === "split"
    enabled: visible
    preventStealing: true
    hoverEnabled: true
    cursorShape: vertical ? Qt.SizeVerCursor : Qt.SizeHorCursor
    function along(m) { var p = mapToItem(preview, m.x, m.y); return vertical ? p.y : p.x }
    onPressed: m => {
        start = along(m)
        var now = vertical ? row.y : row.x
        var home = places.home[zone]
        from = now - home
        preview.bb.offVal = from; preview.bb.offZone = zone
    }
    onPositionChanged: m => { if (pressed) preview.bb.offVal = Math.round(from + (along(m) - start) / scaleK) }
    onReleased: {
        preview.bb.offVal = Math.round((vertical ? row.y : row.x) - places.home[zone])
        preview.bb.endSlide(true)
    }
    onCanceled: preview.bb.endSlide(false)
    onDoubleClicked: preview.bb.edited(BL.setOff(preview.bb.cur, zone, 0))
}
