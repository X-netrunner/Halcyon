import QtQuick

// A label whose digits roll to their new value. Other characters are drawn as they are. Still when nothing changes.
Item {
    id: od
    property var pal
    property string text: ""
    property color color: "white"
    property font font
    property int style: Text.Normal          // same meaning as Text.style (desktop widgets keep their lifted edge)
    property color styleColor: "transparent"
    property bool ready: false
    readonly property bool moves: ready && visible && !!pal && pal.motion > 0.05

    implicitWidth: row.implicitWidth
    implicitHeight: fm.height
    baselineOffset: fm.ascent
    FontMetrics { id: fm; font: od.font }
    Component.onCompleted: Qt.callLater(function () { od.ready = true })

    Row {
        id: row
        anchors.right: parent.right
        Repeater {
            model: od.text.length
            delegate: Item {
                id: cell
                required property int index
                readonly property string ch: od.text.charAt(index)
                readonly property bool digit: ch >= "0" && ch <= "9"
                width: digit ? Math.ceil(fm.advanceWidth("0")) : still.implicitWidth
                height: od.implicitHeight
                clip: digit
                Text {
                    id: still
                    visible: !cell.digit
                    text: cell.digit ? "" : cell.ch
                    color: od.color; font: od.font; style: od.style; styleColor: od.styleColor; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality
                }
                Column {
                    visible: cell.digit
                    y: cell.digit ? -Number(cell.ch) * cell.height : 0
                    Behavior on y { enabled: od.moves && cell.digit; NumberAnimation { duration: od.pal.dMed; easing.type: Easing.OutCubic } }
                    Repeater {
                        model: 10
                        delegate: Text {
                            required property int index
                            width: cell.width; height: cell.height
                            horizontalAlignment: Text.AlignHCenter
                            text: index
                            color: od.color; font: od.font; style: od.style; styleColor: od.styleColor; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality
                        }
                    }
                }
            }
        }
    }
}
