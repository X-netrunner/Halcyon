import QtQuick

// "Sleep  Restart  Shut down" as quiet words (the new layouts' power buttons). Restart and Shut down ask once more: "Restart? Click again".
// The words are only names; the host turns a name into its own fixed command.
Row {
    id: w
    property var host
    property int pixelSize: 13
    property string family: ""
    property bool upper: false
    property bool onlyKeys: false          // true: nothing to click (the key hints say it)
    spacing: 24
    readonly property var pal: host.pal
    Repeater {
        model: ["Sleep", "Restart", "Shut down"]
        delegate: Text {
            required property string modelData
            text: host.powerAsk === modelData ? (modelData + "? Click again") : modelData
            color: host.powerAsk === modelData ? w.pal.bad : (ma.containsMouse ? w.pal.text : w.pal.muted)
            font.family: w.family !== "" ? w.family : w.pal.uiFont
            font.pixelSize: w.pixelSize
            font.capitalization: w.upper ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: w.upper ? 1.5 : 0
            Behavior on color { ColorAnimation { duration: w.pal.dFast } }
            MouseArea { id: ma; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; onClicked: host.powerPress(modelData) }
        }
    }
}
