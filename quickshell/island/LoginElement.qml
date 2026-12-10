import QtQuick

// One piece of the Custom login layout: it sits where host.custom says (a centre point as a fraction of the screen), shows only while its switch is on
// and what it shows exists, and while the builder edits it can be dragged (the position is sent back as host.elementMoved on release).
Item {
    id: el
    property var host
    property string eid: ""
    property bool avail: true
    default property alias body: holder.data
    readonly property var c: host.ce(eid)
    readonly property bool picked: host.editing && host.selected === eid
    visible: c.on && avail
    width: Math.max(10, holder.childrenRect.width)
    height: Math.max(10, holder.childrenRect.height)
    opacity: c.o
    x: Math.round(c.x * (parent ? parent.width : 0) - width / 2)
    y: Math.round(c.y * (parent ? parent.height : 0) - height / 2)
    Item { id: holder }

    Rectangle {
        visible: host.editing
        anchors.fill: parent; anchors.margins: -7
        radius: 6; color: el.picked ? Qt.alpha(host.pal.accent, 0.12) : "transparent"
        border.width: el.picked ? 2 : 1
        border.color: el.picked ? host.pal.accent : Qt.alpha(host.pal.muted, 0.55)
    }
    MouseArea {
        z: 50
        enabled: host.editing
        visible: host.editing
        anchors.fill: parent; anchors.margins: -7
        drag.target: el
        drag.threshold: 3
        cursorShape: Qt.SizeAllCursor
        onPressed: host.elementPicked(el.eid)
        onReleased: {
            var pw = Math.max(1, el.parent.width), ph = Math.max(1, el.parent.height)
            host.elementMoved(el.eid, (el.x + el.width / 2) / pw, (el.y + el.height / 2) / ph)
            // a drag takes the position away from its binding: give it back, so a later change of the settings moves the piece again
            el.x = Qt.binding(function () { return Math.round(el.c.x * (el.parent ? el.parent.width : 0) - el.width / 2) })
            el.y = Qt.binding(function () { return Math.round(el.c.y * (el.parent ? el.parent.height : 0) - el.height / 2) })
        }
    }
}
