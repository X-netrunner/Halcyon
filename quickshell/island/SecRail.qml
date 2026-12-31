import QtQuick

// The row of section buttons at the bottom of a builder's preview. Click one: its side panel slides open; click it again: it closes.
//   SecRail { pal: root.pal; items: [{ k: "look", t: "Look", g: 0xF0570 }, ...]; current: root.sec; onPicked: k => root.sec = (root.sec === k ? "" : k) }
Rectangle {
    id: r
    property var pal
    property var items: []
    property string current: ""
    property bool vertical: false       // a column down the side (the Desktop builder) instead of a row along the bottom
    signal picked(string k)

    width: vertical ? 184 : row.implicitWidth + 12
    height: vertical ? row.implicitHeight + 12 : 44
    radius: vertical ? 20 : 22
    color: Qt.alpha(pal.bg, 0.82)
    border.width: 1
    border.color: pal.lineSoft

    GlidePill {
        id: glide
        pal: r.pal
        radius: 17
        color: Qt.alpha(r.pal.accent, 0.2)
        visible: !!target && r.current !== ""
    }

    Grid {
        id: row
        anchors.centerIn: parent
        columns: r.vertical ? 1 : Math.max(1, r.items.length)
        spacing: 2
        Repeater {
            model: r.items
            delegate: Rectangle {
                id: b
                required property var modelData
                readonly property bool on: r.current === modelData.k
                function claim() { if (on) glide.target = b }
                onOnChanged: claim()
                Component.onCompleted: claim()
                width: r.vertical ? r.width - 12 : lab.implicitWidth + (modelData.g ? 44 : 28)
                height: 34
                radius: 17
                color: !on && ma.containsMouse ? r.pal.fillHover : "transparent"
                Behavior on color { ColorAnimation { duration: r.pal.dFast } }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenter: r.vertical ? undefined : parent.horizontalCenter
                    anchors.left: r.vertical ? parent.left : undefined
                    anchors.leftMargin: 16
                    spacing: 9
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: !!b.modelData.g
                        anchors.verticalCenter: parent.verticalCenter
                        text: b.modelData.g ? String.fromCodePoint(b.modelData.g) : ""
                        color: b.on ? r.pal.accent : r.pal.muted
                        font.family: r.pal.font; font.pixelSize: 15
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: lab
                        anchors.verticalCenter: parent.verticalCenter
                        text: b.modelData.t
                        color: b.on ? r.pal.accent : r.pal.text
                        font.family: r.pal.uiFont; font.pixelSize: r.pal.tBody; font.weight: Font.Medium
                    }
                }
                transform: PressShrink { pal: r.pal; area: ma }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: r.picked(b.modelData.k) }
            }
        }
    }
}
