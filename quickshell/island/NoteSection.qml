import QtQuick
import QtQuick.Layouts

// One labelled block under a note (Overview, Summary, Picture description, Text in picture ...). The small capital label says what
// it is and who wrote it, so the note's own words stay visually apart from what the computer made of them. The body wraps and is
// never cut off, unless `collapsedLines` is set: then the first lines show and "Show all" opens the rest.
ColumnLayout {
    id: sec
    property var pal
    property string label: ""
    property string body: ""
    property bool italic: false
    property bool pulse: false               // breathes while the AI is still working on it
    property int collapsedLines: 0           // 0 = always the whole text
    property bool expanded: false

    visible: body !== ""
    Layout.fillWidth: true
    Layout.preferredWidth: 0
    spacing: 4

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        text: (sec.pal.calm ? sec.label : sec.label.toUpperCase())
        color: sec.pal.mutedSoft
        font.family: sec.pal.uiFont
        font.pixelSize: 12
        font.letterSpacing: sec.pal.calm ? 0.2 : (1.3)
        font.weight: Font.Medium
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        id: bodyText
        Layout.fillWidth: true
        text: sec.body
        color: sec.pal.textSoft
        font.family: sec.pal.uiFont
        font.pixelSize: sec.pal.tCap
        font.italic: sec.italic
        lineHeight: 1.15
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: (sec.collapsedLines > 0 && !sec.expanded) ? sec.collapsedLines : 100000
        elide: (sec.collapsedLines > 0 && !sec.expanded) ? Text.ElideRight : Text.ElideNone
        SequentialAnimation on opacity {
            running: sec.visible && sec.pulse && sec.pal.motion > 0.3
            loops: Animation.Infinite
            NumberAnimation { to: 0.45; duration: 700; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
            onStopped: bodyText.opacity = 1
        }
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        visible: sec.collapsedLines > 0 && (bodyText.truncated || sec.expanded)
        text: sec.expanded ? "Show less" : "Show all"
        color: moreMa.containsMouse ? sec.pal.accent : sec.pal.muted
        font.family: sec.pal.uiFont
        font.pixelSize: 12
        font.weight: Font.Medium
        transform: PressShrink { pal: sec.pal; area: moreMa }
        Behavior on color { ColorAnimation { duration: sec.pal.dFast } }
        MouseArea {
            id: moreMa
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sec.expanded = !sec.expanded
        }
    }
}
