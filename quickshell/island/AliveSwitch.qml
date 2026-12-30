// One labelled switch row of the Alive wallpaper card (AliveCard.qml), with an optional note under the label.
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: r
    property var pal
    property string label
    property string note: ""
    property bool set: false
    signal flip()
    Layout.fillWidth: true
    spacing: 12

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: r.label
            color: r.pal.text
            font.family: r.pal.uiFont
            font.pixelSize: r.pal.tBody
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            visible: r.note !== ""
            text: r.note
            color: r.pal.muted
            font.family: r.pal.uiFont
            font.pixelSize: r.pal.tCap
        }
    }
    Toggle { pal: r.pal; on: r.set; onToggled: r.flip() }
}
