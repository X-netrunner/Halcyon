import QtQuick

// Placeholder rows for a list that has not arrived yet. Gone (and idle) once `loading` is false.
Column {
    id: rows
    property var pal
    property bool loading: true
    property int count: 3
    property int rowHeight: 42
    property int rowRadius: 12
    spacing: 4
    visible: loading
    Repeater {
        model: rows.count
        Skeleton { pal: rows.pal; loading: rows.loading && rows.visible; width: rows.width; height: rows.rowHeight; radius: rows.rowRadius }
    }
}
