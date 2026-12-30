import QtQuick
import Quickshell

LazyLoader {
    id: tip
    property var pal
    property Item target
    property string text: ""
    property bool shown: false
    property string side: "below"     // below (default) | right: beside the target, centred on it (the Startup window's icon rail)
    active: shown && text !== "" && target !== null
    PopupWindow {
        anchor.item: tip.target
        anchor.rect.x: tip.side === "right" ? tip.target.width + 8 : Math.round((tip.target.width - implicitWidth) / 2)
        anchor.rect.y: tip.side === "right" ? Math.round((tip.target.height - implicitHeight) / 2) : tip.target.height + 6
        implicitWidth: tipTxt.implicitWidth + 20
        implicitHeight: tipTxt.implicitHeight + 12
        color: "transparent"
        visible: true
        Rectangle {
            id: bubble
            property bool on: false
            Component.onCompleted: Qt.callLater(function () { if (bubble) bubble.on = true })
            // grows out of the side that faces its target
            transform: GrowFrom { pal: tip.pal; shown: bubble.on; ox: tip.side === "right" ? 0 : bubble.width / 2; oy: tip.side === "right" ? bubble.height / 2 : 0 }
            anchors.fill: parent
            radius: 9
            color: Qt.alpha(tip.pal.surfaceHi, 0.97)
            border.width: 1
            border.color: tip.pal.lineSoft
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: tipTxt
                anchors.centerIn: parent
                text: tip.text
                color: tip.pal.text
                font.family: tip.pal.uiFont
                font.pixelSize: tip.pal.tCap
                font.weight: Font.Medium
            }
        }
    }
}
