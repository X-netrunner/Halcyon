import QtQuick
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// One of the four menus in the row under the grid: a small pill that reads "Label  Choice  v" and drops a list DOWN OVER what is
// below it (nothing moves). Only one menu is open at a time (bb.menuOpen holds the name of the open one); a click elsewhere folds it.
//   name     which menu this is (bb.menuOpen === name while it is open)     label  the muted word in front of the choice
//   options  [{ k: saved value, t: text }]    current  the saved value    picked(k)  the chosen value
Item {
    id: m
    required property var bb
    property string name: ""
    property string label: ""
    property var options: []
    property string current: ""
    signal picked(string k)

    readonly property bool open: bb.menuOpen === name
    readonly property string shownText: {
        for (var i = 0; i < options.length; i++) if (options[i].k === current) return options[i].t
        return ""
    }
    readonly property int rowH: 32

    implicitWidth: Math.max(150, lbl.implicitWidth + val.implicitWidth + 62)
    implicitHeight: 36
    // the open list sits above everything that follows this menu in the card
    z: open ? 40 : 0

    Rectangle {
        id: head
        anchors.fill: parent
        radius: 10
        color: m.open ? Qt.alpha(bb.pal.accent, 0.17) : (hma.containsMouse ? Qt.alpha(bb.pal.surfaceHi, 0.9) : (bb.pal.zen ? bb.pal.fill : Qt.alpha(bb.pal.surface, 0.8)))
        transform: PressShrink { pal: bb.pal; area: hma }
        border.width: bb.pal.calm ? 0 : 1
        border.color: m.open ? Qt.alpha(bb.pal.accent, 0.4) : bb.pal.lineSoft
        Behavior on color { ColorAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: lbl
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: m.label
            color: bb.pal.muted
            font.family: bb.pal.uiFont
            font.pixelSize: bb.pal.tCap
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: val
            x: lbl.x + lbl.implicitWidth + 8
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 30
            elide: Text.ElideRight
            text: m.shownText
            color: m.open ? bb.pal.accent : bb.pal.text
            font.family: bb.pal.uiFont
            font.pixelSize: bb.pal.tBody
            font.weight: Font.Medium
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 12
            text: "\u25be"
            rotation: m.open ? 180 : 0
            color: m.open ? bb.pal.accent : bb.pal.muted
            font.family: bb.pal.uiFont
            font.pixelSize: 12
            Behavior on rotation { NumberAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: bb.pal.curve } }
        }
        MouseArea {
            id: hma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bb.menuOpen = m.open ? "" : m.name
        }
    }

    // the list
    Rectangle {
        id: list
        transform: GrowFrom { pal: m.bb.pal; shown: list.visible; ox: 24; oy: list.height }
        y: -height - 6                      // opens upward: the menus sit at the bottom of the card
        width: Math.max(parent.width, 170)
        height: m.open ? m.options.length * m.rowH + 12 : 0
        visible: height > 0.5
        clip: true
        radius: 12
        color: Qt.tint(bb.pal.bg, Qt.alpha(bb.pal.surface, 0.55))
        border.width: 1
        border.color: bb.pal.lineSoft
        Behavior on height { NumberAnimation { duration: bb.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: bb.pal.curve } }
        Column {
            id: col
            x: 6; y: 6
            width: parent.width - 12
            Repeater {
                model: m.options
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: parent.width
                    height: m.rowH
                    radius: list.radius - col.x
                    readonly property bool on: modelData.k === m.current
                    color: on ? (rma.pressed ? Qt.alpha(bb.pal.accent, 0.24) : Qt.alpha(bb.pal.accent, 0.16)) : (rma.pressed ? bb.pal.surfaceHi : (rma.containsMouse ? Qt.alpha(bb.pal.surfaceHi, 0.9) : "transparent"))
                    Behavior on color { ColorAnimation { duration: bb.pal.dFast } }
                    Rectangle {
                        x: 11
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14; radius: 7
                        color: row.on ? bb.pal.accent : "transparent"
                        border.width: 1.5
                        border.color: row.on ? bb.pal.accent : bb.pal.textFaint
                        Rectangle { visible: row.on; anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: bb.pal.bg }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        x: 34
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.t
                        color: row.on ? bb.pal.accent : bb.pal.text
                        font.family: bb.pal.uiFont
                        font.pixelSize: bb.pal.tBody
                        font.weight: row.on ? Font.Medium : Font.Normal
                    }
                    MouseArea {
                        id: rma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { bb.menuOpen = ""; m.picked(row.modelData.k) }
                    }
                }
            }
        }
    }
}
