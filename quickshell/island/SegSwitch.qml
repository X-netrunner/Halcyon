import QtQuick

// The little segmented switch of the wallpaper gallery's view mode: the picked option is filled with the accent.
// options: [{ k, t }]   current: the picked k   picked(k): the click
Rectangle {
    id: seg
    property var pal
    property var options: []
    property string current: ""
    signal picked(string k)

    // concentric corners: the inner radius is the outer one minus the gap, and the gap is the same on all sides
    readonly property int gap: 4
    property bool moved: false           // glide only after a click, not while first laying out
    readonly property Item chosen: {
        for (var i = 0; i < segRep.count; i++) if (options[i] && options[i].k === current) return segRep.itemAt(i)
        return null
    }

    implicitHeight: 34
    implicitWidth: segRow.implicitWidth + 2 * gap
    radius: 12
    color: Qt.alpha(pal.bg, 0.6)
    border.width: pal.calm ? 0 : 1
    border.color: pal.line

    // one pill that glides to the picked option
    Rectangle {
        visible: seg.chosen !== null
        x: segRow.x + (seg.chosen ? seg.chosen.x : 0)
        y: seg.gap
        width: seg.chosen ? seg.chosen.width : 0
        height: seg.height - 2 * seg.gap
        radius: seg.radius - seg.gap
        color: seg.pal.zen ? seg.pal.chosenFill : seg.pal.accent
        Behavior on x { enabled: seg.moved; NumberAnimation { duration: seg.pal.dMed; easing.type: Easing.OutCubic } }
        Behavior on width { enabled: seg.moved; NumberAnimation { duration: seg.pal.dMed; easing.type: Easing.OutCubic } }
    }

    Row {
        id: segRow
        anchors.centerIn: parent
        spacing: 4
        Repeater {
            id: segRep
            model: seg.options
            delegate: Rectangle {
                id: opt
                required property var modelData
                readonly property bool sel: seg.current === modelData.k
                width: lbl.implicitWidth + 24
                height: 26
                radius: seg.radius - seg.gap
                color: !sel && ma.containsMouse ? Qt.alpha(seg.pal.surfaceHi, 0.9) : "transparent"
                Behavior on color { ColorAnimation { duration: seg.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: lbl
                    anchors.centerIn: parent
                    text: opt.modelData.t
                    color: opt.sel ? (seg.pal.zen ? seg.pal.chosenText : seg.pal.bg) : seg.pal.muted
                    font.family: seg.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium
                }
                transform: PressShrink { pal: seg.pal; area: ma }
                MouseArea {
                    id: ma
                    anchors.fill: parent
                    anchors.topMargin: -3; anchors.bottomMargin: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { seg.moved = true; seg.picked(opt.modelData.k) }
                }
            }
        }
    }
}
