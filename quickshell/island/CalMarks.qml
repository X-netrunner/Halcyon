import QtQuick

// The two small controls on an event row: "Task" flags the event as a task (it is then nagged and can start Focus mode, when
// those are switched on in Settings > Calendar) and the round check marks a task as done. Done is stored on this computer only.
Row {
    id: m
    property var pal
    property var cal                 // the Calendar scope
    property var ev                  // the event
    readonly property bool task: cal.isTask(ev)
    readonly property bool done: cal.isDone(ev)
    spacing: 6
    layoutDirection: Qt.RightToLeft

    Rectangle {
        id: chk
        visible: m.task
        width: 26; height: 26; radius: 13
        color: m.done ? m.pal.accent : (ca.containsMouse ? Qt.alpha(m.pal.surfaceHi, 0.95) : "transparent")
        transform: PressShrink { pal: m.pal; area: ca }
        border.width: 1.5; border.color: m.done ? m.pal.accent : m.pal.textFaint
        Behavior on color { ColorAnimation { duration: m.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            anchors.centerIn: parent; text: "✓"; visible: m.done || ca.containsMouse
            color: m.done ? m.pal.bg : m.pal.textDim
            font.family: m.pal.uiFont; font.pixelSize: 14; font.weight: Font.DemiBold
        }
        MouseArea { id: ca; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: m.cal.setDone(m.ev, !m.done) }
    }
    Rectangle {
        visible: !m.cal.tasksAll
        height: 26; width: tl.implicitWidth + 18; radius: 13
        color: m.task ? Qt.alpha(m.pal.accent, 0.20) : (ta.containsMouse ? Qt.alpha(m.pal.surfaceHi, 0.95) : "transparent")
        transform: PressShrink { pal: m.pal; area: ta }
        border.width: 1; border.color: m.task ? m.pal.accent : m.pal.line
        Behavior on color { ColorAnimation { duration: m.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: tl; anchors.centerIn: parent; text: "Task"
            color: m.task ? m.pal.accent : m.pal.muted
            font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap
        }
        MouseArea { id: ta; anchors.fill: parent; anchors.topMargin: -3; anchors.bottomMargin: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: m.cal.setTask(m.ev, !m.task) }
    }
}
