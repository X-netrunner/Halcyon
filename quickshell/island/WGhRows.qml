import QtQuick

// The label / value lines of the GitHub widget ("Streak ........ 12 days"): the labels line up on the left, the values on the
// right edge, and a hairline sits between the lines, so the column reads as one even list.
//   rows   [{ l: "Current streak", v: "12", u: true (a number of days), hot: true (lit in the accent) }]
Item {
    id: r
    property var b: null
    property var rows: []
    property real rowH: 16
    implicitHeight: rows.length * rowH

    Repeater {
        model: r.rows
        delegate: Item {
            id: line
            required property int index
            required property var modelData
            y: index * r.rowH
            width: r.width; height: r.rowH
            WLbl {
                id: val
                b: r.b
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                font.features: ({ "zero": 1 }); text: line.modelData.v + (line.modelData.u ? (line.modelData.v === "1" ? " day" : " days") : "")
                color: line.modelData.hot ? (r.b ? r.b.accent : "#9aa9d4") : (r.b ? r.b.fg : "#dcdde8")
                font.pixelSize: r.b ? r.b.fz(12) : 12
                font.weight: Font.DemiBold
            }
            WLbl {
                b: r.b
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - val.implicitWidth - (r.b ? r.b.sz(8) : 8))
                elide: Text.ElideRight
                text: line.modelData.l
                color: r.b ? r.b.dim : "#9496a8"
                font.pixelSize: r.b ? r.b.fz(12) : 12
            }
            Rectangle {
                visible: line.index < r.rows.length - 1
                anchors.bottom: parent.bottom
                width: parent.width; height: 1
                color: Qt.alpha(r.b ? r.b.fg : "transparent", 0.07)
            }
        }
    }
}
