import QtQuick
import QtQuick.Layouts

// A part of a Settings page that folds open and shut: the height glides and the content fades.
// Put the content inside it (a column is made for it); `open` is the only thing to flip.
Item {
    id: fold
    property var pal
    property bool open: false
    default property alias content: inner.data
    property real h: open ? inner.implicitHeight + 4 : 0
    Behavior on h { NumberAnimation { duration: fold.pal ? fold.pal.dMed : 220; easing.type: Easing.BezierSpline; easing.bezierCurve: fold.pal ? fold.pal.curve : [0.34, 0.8, 0.34, 1, 1, 1] } }
    Layout.fillWidth: true
    Layout.preferredHeight: h
    visible: h > 0.5
    clip: true
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: fold.pal ? fold.pal.dMed : 220 } }
    ColumnLayout { id: inner; width: parent.width; spacing: 8 }
}
