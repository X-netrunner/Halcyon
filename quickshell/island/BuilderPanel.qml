import QtQuick
import QtQuick.Layouts

// The side panel every builder opens when you click one of its sections: a glass card that slides in from the right edge of the
// preview with a fade, the same way the utilities box opens its Focus / Wi-Fi card. The options of ONE section go inside it
// (they land in a ColumnLayout, so Layout.fillWidth works on them). `key` changes when another section is picked: the content fades over.
//   BuilderPanel { pal: root.pal; shown: root.sec !== ""; key: root.sec; title: ...; onClosed: root.sec = ""  ...rows... }
Item {
    id: p
    property var pal
    property bool shown: false
    property string key: ""
    property string title: ""
    property string sub: ""
    property real panelW: 392
    readonly property real prog: shownP
    property real shownP: shown ? 1 : 0
    Behavior on shownP { NumberAnimation { duration: p.shown ? p.pal.dSlow : p.pal.dClose; easing.type: Easing.BezierSpline; easing.bezierCurve: p.shown ? p.pal.curve : p.pal.curveClose } }
    default property alias rows: body.data
    signal closed()

    width: panelW
    visible: shownP > 0.002
    clip: false

    Glass {
        id: card
        pal: p.pal
        width: p.panelW
        height: parent.height
        radius: p.pal.rXl
        opacityBody: p.pal.solid ? 1 : p.pal.glassSolid - 0.04
        opacity: p.shownP
        transform: Translate { x: (1 - p.shownP) * (p.panelW * 0.55) }
        MouseArea { anchors.fill: parent }       // swallow clicks

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; elide: Text.ElideRight; text: p.title; color: p.pal.text; font.family: p.pal.uiFont; font.pixelSize: p.pal.tBody + 3; font.weight: Font.Medium }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: p.sub !== "" && !(p.pal.zen && p.pal.hideHints); width: parent.width; elide: Text.ElideRight; text: p.sub; color: p.pal.muted; font.family: p.pal.uiFont; font.pixelSize: 12 }
                }
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28
                    radius: 14
                    color: xma.containsMouse ? p.pal.fillHover : "transparent"
                    transform: PressShrink { pal: p.pal; area: xma }
                    Behavior on color { ColorAnimation { duration: p.pal.dFast } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "\u2715"; color: xma.containsMouse ? p.pal.text : p.pal.muted; font.family: p.pal.uiFont; font.pixelSize: 13 }
                    MouseArea { id: xma; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: p.closed() }
                }
            }
            Flickable {
                id: fl
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: body.implicitHeight + 8
                clip: true
                RubberBand { pal: root.pal }
                ColumnLayout {
                    id: body
                    width: fl.width - 8
                    spacing: 12
                    NumberAnimation on opacity { id: swap; running: false; from: 0; to: 1; duration: p.pal.dMed; easing.type: Easing.OutCubic }
                }
            }
        }
    }
    onKeyChanged: { swap.restart(); fl.contentY = 0 }
}
